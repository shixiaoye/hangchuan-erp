package handler

import (
	"math"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	"gorm.io/gorm"
)

// ========== 合同构件交付进度 ==========
//
// 业务口径（与厂方确认）：构件**支数**是主账，理论**吨**是派生值。
//
//   - 一份合同对应一份"生效构件清单"：该合同全部订单的 BOM 中，取最新的已审核（status='2'）一份；
//     没有已审核 BOM 时退化为 id 最大的一份，并在预警中说明。需求侧只按这一份统计，
//     避免同一合同重复导入清单导致支数与吨数被成倍放大（实测合同 115 下挂了 5 份各 112 行的 BOM）。
//   - 发货侧按合同下**全部生产订单**的发货单累计（历史发货可能打在废弃清单上），
//     以「构件编号 + 规格」为键与生效清单对撞：对得上的计入进度，对不上的单列为清单外构件。
//   - 完成判定 = 已发支数 ÷ 需求支数 ≥ 100%，吨只作校验量（厂方描述：构件全部装车完毕，
//     总重在清单基准吨上下浮动属正常现象，不能拿吨当完成阈值）。
//
// 本文件只做只读聚合，不写任何表；列表与构件明细共用同一套取数与算法，避免两处口径分叉。

// BOM 状态：0草稿 1待审核 2已审核 3已驳回（与前端 boms/page.tsx 文案一致）
const bomStatusApproved = "2"

// tonDriftTolerance 已发理论吨相对基准清单总重的允许偏差（±3%）。
// 构件理论单重与实际必有出入，合同全部发完时理论总重应落在基准值上下浮动（如 120 支/1000 吨）；
// 偏差超过此线意味着漏勾、重复勾选或清单单重被改过，必须人工复核。
const tonDriftTolerance = 0.03

// ContractProgressRow 合同交付进度（列表行）
type ContractProgressRow struct {
	ContractID         int64    `json:"contractId"`
	ContractNo         string   `json:"contractNo"`
	ContractName       string   `json:"contractName"`
	CustomerName       string   `json:"customerName"`
	CompanyName        string   `json:"companyName"`
	ProjectName        string   `json:"projectName"`
	DeliveryDate       string   `json:"deliveryDate"`
	EffectiveBomID     int64    `json:"effectiveBomId"`
	EffectiveBomNo     string   `json:"effectiveBomNo"`     // 基准清单号
	EffectiveBomStatus string   `json:"effectiveBomStatus"` // 生效清单自身状态（非 2 说明还没有已审核清单）
	BomCount           int      `json:"bomCount"`           // 该合同下清单份数，>1 即需清理
	RequiredQty        float64  `json:"requiredQty"`        // 需求支数（基准清单）
	ShippedQty         float64  `json:"shippedQty"`         // 已发支数
	RemainQty          float64  `json:"remainQty"`          // 剩余支数
	ProgressPct        float64  `json:"progressPct"`        // 支数完成度 %（上限截到 100）
	RawProgressPct     float64  `json:"rawProgressPct"`     // 原始完成度，超发时 >100
	BaseTon            float64  `json:"baseTon"`            // 基准理论总重（吨）
	ShippedTon         float64  `json:"shippedTon"`         // 已发理论吨（发货单累计值）
	InboundTon         float64  `json:"inboundTon"`         // 生产入库吨（参考，不参与判定）
	DriftTon           float64  `json:"driftTon"`           // 口径漂移：发货吨 − 按生效清单单重应得吨
	OrphanQty          float64  `json:"orphanQty"`          // 不在生效清单内的已发支数
	Status             string   `json:"status"`             // 0未发货 1装车中 2已发完 3超发 4未导入清单
	Warnings           []string `json:"warnings"`
}

// ContractProgressComponentRow 构件行级交付明细
type ContractProgressComponentRow struct {
	BomDetailID   int64   `json:"bomDetailId"`
	ComponentCode string  `json:"componentCode"`
	ProductName   string  `json:"productName"`
	Spec          string  `json:"spec"`
	Length        string  `json:"length"`
	MaterialType  string  `json:"materialType"`
	Unit          string  `json:"unit"`
	UnitWeight    float64 `json:"unitWeight"` // kg/支
	RequiredQty   float64 `json:"requiredQty"`
	ShippedQty    float64 `json:"shippedQty"`
	RemainQty     float64 `json:"remainQty"`
	BaseTon       float64 `json:"baseTon"`
	ShippedTon    float64 `json:"shippedTon"`
	Status        string  `json:"status"` // 0未发 1部分 2已发完 3超发 4清单外
}

// bomComponentRow 生效清单里的一行构件
type bomComponentRow struct {
	ID               int64   `gorm:"column:id"`
	BomID            int64   `gorm:"column:bom_id"`
	MaterialCode     string  `gorm:"column:material_code"`
	ProductName      string  `gorm:"column:product_name"`
	Specification    string  `gorm:"column:specification"`
	Length           string  `gorm:"column:length"`
	MaterialType     string  `gorm:"column:material_type"`
	Unit             string  `gorm:"column:unit"`
	UnitWeight       float64 `gorm:"column:unit_weight"`
	TotalWeight      float64 `gorm:"column:total_weight"`
	RequiredQuantity float64 `gorm:"column:required_quantity"`
}

// rowTon 该行理论总重（吨）：优先清单总重列，缺失时用 单重×支数 回算
func (r bomComponentRow) rowTon() float64 {
	if r.TotalWeight > 0 {
		return r.TotalWeight / 1000
	}
	return r.UnitWeight * r.RequiredQuantity / 1000
}

// shipRow 发货明细原始行
type shipRow struct {
	ProductionOrderID int64   `gorm:"column:production_order_id"`
	ComponentCode     string  `gorm:"column:component_code"`
	Spec              string  `gorm:"column:spec"`
	UnitWeight        float64 `gorm:"column:unit_weight"`
	ShipQty           float64 `gorm:"column:ship_qty"`
	WeightTon         float64 `gorm:"column:weight_ton"`
}

// ton 发货记录吨数：weight_ton 为 0 的历史数据按当时单重回算
func (s shipRow) ton() float64 {
	if s.WeightTon > 0 {
		return s.WeightTon
	}
	return s.UnitWeight * s.ShipQty / 1000
}

// shipAgg 某「编号+规格」在合同内的发货聚合
type shipAgg struct {
	code string // 原始构件编号（清单外构件要单独展示，不能从 key 里截）
	spec string
	qty  float64
	ton  float64
}

// componentKey 构件匹配键：编号 + 规格（同合同内编号唯一是业务前提，带规格可再防同名异料）
func componentKey(code, spec string) string { return code + "||" + spec }

// round3 保留三位小数（吨位精度到克），并抹掉浮点累加噪声
// 不处理会把 -1.7e-18 这种“等于零”的值原送到前端（JSON 里显示成 -0）
func round3(v float64) float64 {
	r := math.Round(v*1000) / 1000
	if r == 0 {
		return 0
	}
	return r
}

// contractBrief 合同与清单的静态信息（百分比四舍五入复用 stats.go 里的 round2）
type contractBrief struct {
	contractNo   string
	contractName string
	customerName string
	companyName  string
	projectName  string
	deliveryDate string
	bomCount     int
	effBomID     int64
	effBomNo     string
	effBomStatus string
}

// progressData 一次取数的全部结果，列表与明细共用
type progressData struct {
	briefs  map[int64]*contractBrief
	comps   map[int64][]bomComponentRow
	ships   map[int64]map[string]shipAgg
	inbound map[int64]float64
}

// ContractProgressList 合同构件交付进度列表
func (h *WarehouseHandler) ContractProgressList(c *gin.Context) {
	keyword := c.Query("keyword")
	statusFilter := c.Query("progress")

	q := h.db.Table("t_contract").
		Select("id").
		Where("is_delete = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("tenant_id = ?", tid)
	}
	if keyword != "" {
		q = q.Where("(contract_no LIKE ? OR contract_name LIKE ? OR customer_name LIKE ? OR company_name LIKE ?)",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	var ids []int64
	if err := q.Order("id DESC").Limit(300).Pluck("id", &ids).Error; err != nil {
		response.Error(c, 500, "合同查询失败: "+err.Error())
		return
	}
	if len(ids) == 0 {
		response.Success(c, []ContractProgressRow{})
		return
	}

	data, err := loadContractProgressData(h.db, ids)
	if err != nil {
		response.Error(c, 500, "交付进度统计失败: "+err.Error())
		return
	}
	rows := make([]ContractProgressRow, 0, len(ids))
	for _, id := range ids {
		if _, ok := data.briefs[id]; !ok {
			continue
		}
		row := computeContractProgress(id, data)
		if statusFilter != "" && row.Status != statusFilter {
			continue
		}
		rows = append(rows, row)
	}
	response.Success(c, rows)
}

// ContractProgressComponents 单份合同的构件级交付明细（含清单外异常构件）
func (h *WarehouseHandler) ContractProgressComponents(c *gin.Context) {
	contractID, _ := strconv.ParseInt(c.Query("contractId"), 10, 64)
	if contractID <= 0 {
		response.BadRequest(c, "缺少合同ID")
		return
	}
	data, err := loadContractProgressData(h.db, []int64{contractID})
	if err != nil {
		response.Error(c, 500, "交付明细查询失败: "+err.Error())
		return
	}
	if _, ok := data.briefs[contractID]; !ok {
		response.Success(c, gin.H{"summary": nil, "details": []ContractProgressComponentRow{}, "message": "合同不存在"})
		return
	}
	response.Success(c, gin.H{
		"summary": computeContractProgress(contractID, data),
		"details": computeContractDetails(contractID, data),
	})
}

// computeContractProgress 合同级汇总
func computeContractProgress(cid int64, data *progressData) ContractProgressRow {
	b := data.briefs[cid]
	row := ContractProgressRow{
		ContractID:         cid,
		ContractNo:         b.contractNo,
		ContractName:       b.contractName,
		CustomerName:       b.customerName,
		CompanyName:        b.companyName,
		ProjectName:        b.projectName,
		DeliveryDate:       b.deliveryDate,
		BomCount:           b.bomCount,
		EffectiveBomID:     b.effBomID,
		EffectiveBomNo:     b.effBomNo,
		EffectiveBomStatus: b.effBomStatus,
		InboundTon:         round3(data.inbound[cid]),
		Warnings:           []string{},
	}
	if row.CustomerName == "" {
		row.CustomerName = b.companyName
	}

	compByKey := make(map[string]bomComponentRow, len(data.comps[cid]))
	for _, cr := range data.comps[cid] {
		compByKey[componentKey(cr.MaterialCode, cr.Specification)] = cr
		row.RequiredQty += cr.RequiredQuantity
		row.BaseTon += cr.rowTon()
	}
	for key, agg := range data.ships[cid] {
		row.ShippedQty += agg.qty
		row.ShippedTon += agg.ton
		cr, matched := compByKey[key]
		if !matched {
			row.OrphanQty += agg.qty
			continue
		}
		// 漂移只统计"清单里有该构件"的部分：发货时的单重与生效清单单重不一致 → 清单在发货后被改过
		row.DriftTon += agg.ton - cr.UnitWeight*agg.qty/1000
	}

	row.BaseTon = round3(row.BaseTon)
	row.ShippedTon = round3(row.ShippedTon)
	row.DriftTon = round3(row.DriftTon)

	if row.RequiredQty > 0 {
		row.RawProgressPct = round2(row.ShippedQty * 100 / row.RequiredQty)
		row.ProgressPct = row.RawProgressPct
		if row.ProgressPct > 100 {
			row.ProgressPct = 100
		}
		row.RemainQty = row.RequiredQty - row.ShippedQty
		if row.RemainQty < 0 {
			row.RemainQty = 0
		}
	}

	switch {
	case row.BomCount == 0:
		row.Status = "4"
		row.Warnings = append(row.Warnings, "该合同尚未导入构件清单，无法计算交付进度")
	case row.RequiredQty > 0 && row.ShippedQty > row.RequiredQty:
		row.Status = "3"
		row.Warnings = append(row.Warnings, "已发支数超过清单需求支数，请核查是否存在重复清单或重复装车")
	case row.RequiredQty > 0 && row.ShippedQty >= row.RequiredQty:
		row.Status = "2"
	case row.ShippedQty > 0:
		row.Status = "1"
	default:
		row.Status = "0"
	}

	if row.BomCount > 1 {
		row.Warnings = append(row.Warnings,
			"该合同存在 "+strconv.Itoa(row.BomCount)+" 份构件清单，需求只按最新已审核清单统计，请尽快清理重复清单")
	}
	if row.EffectiveBomID > 0 && row.EffectiveBomStatus != bomStatusApproved {
		row.Warnings = append(row.Warnings, "基准清单《"+row.EffectiveBomNo+"》尚未审核通过，进度数据仅供参考")
	}
	if row.OrphanQty > 0 {
		row.Warnings = append(row.Warnings,
			"有 "+strconv.FormatFloat(row.OrphanQty, 'f', 0, 64)+" 支构件不在生效清单内（清单可能在发货后被重导或编号被改动）")
	}
	if row.DriftTon > 0.01 || row.DriftTon < -0.01 {
		row.Warnings = append(row.Warnings,
			"发货记录吨数与生效清单单重不一致，累计差 "+strconv.FormatFloat(row.DriftTon, 'f', 3, 64)+" 吨")
	}
	// 发完（或超发）时校验理论总重 vs 基准总重：支数齐了但吨数对不上，就是勾选或清单有问题
	if row.BaseTon > 0 && (row.Status == "2" || row.Status == "3") {
		dev := row.ShippedTon - row.BaseTon
		if dev < 0 {
			dev = -dev
		}
		if dev/row.BaseTon > tonDriftTolerance {
			row.Warnings = append(row.Warnings,
				"已发理论总重 "+strconv.FormatFloat(row.ShippedTon, 'f', 3, 64)+
					" 吨与基准 "+strconv.FormatFloat(row.BaseTon, 'f', 3, 64)+
					" 吨偏离超过 ±3%，请核查漏勾、重复勾选或构件单重被修改")
		}
	}
	return row
}

// computeContractDetails 构件级明细：生效清单逐行 + 清单外已发构件
func computeContractDetails(cid int64, data *progressData) []ContractProgressComponentRow {
	comps := data.comps[cid]
	ships := data.ships[cid]
	details := make([]ContractProgressComponentRow, 0, len(comps)+len(ships))
	matched := make(map[string]bool, len(comps))

	for _, cr := range comps {
		key := componentKey(cr.MaterialCode, cr.Specification)
		qty := ships[key].qty
		remain := cr.RequiredQuantity - qty
		if remain < 0 {
			remain = 0
		}
		st := "0"
		switch {
		case qty > cr.RequiredQuantity:
			st = "3"
		case qty > 0 && qty < cr.RequiredQuantity:
			st = "1"
		case qty >= cr.RequiredQuantity && cr.RequiredQuantity > 0:
			st = "2"
		}
		matched[key] = true
		details = append(details, ContractProgressComponentRow{
			BomDetailID:   cr.ID,
			ComponentCode: cr.MaterialCode,
			ProductName:   cr.ProductName,
			Spec:          cr.Specification,
			Length:        cr.Length,
			MaterialType:  cr.MaterialType,
			Unit:          cr.Unit,
			UnitWeight:    cr.UnitWeight,
			RequiredQty:   cr.RequiredQuantity,
			ShippedQty:    qty,
			RemainQty:     remain,
			BaseTon:       cr.rowTon(),
			ShippedTon:    cr.UnitWeight * qty / 1000,
			Status:        st,
		})
	}
	// 清单外构件（编号在生效清单里找不到）：单独列出，让"发货打在废弃清单上"可见
	for _, agg := range ships {
		if matched[componentKey(agg.code, agg.spec)] {
			continue
		}
		details = append(details, ContractProgressComponentRow{
			ComponentCode: agg.code,
			Spec:          agg.spec,
			ShippedQty:    agg.qty,
			ShippedTon:    agg.ton,
			Status:        "4",
		})
	}
	return details
}

// loadContractProgressData 取齐：合同信息、生效清单、清单构件、合同全部发货聚合、入库吨
func loadContractProgressData(db *gorm.DB, contractIDs []int64) (*progressData, error) {
	data := &progressData{
		briefs:  map[int64]*contractBrief{},
		comps:   map[int64][]bomComponentRow{},
		ships:   map[int64]map[string]shipAgg{},
		inbound: map[int64]float64{},
	}

	// 1) 合同基本信息
	var cs []struct {
		ID           int64  `gorm:"column:id"`
		ContractNo   string `gorm:"column:contract_no"`
		ContractName string `gorm:"column:contract_name"`
		CustomerName string `gorm:"column:customer_name"`
		CompanyName  string `gorm:"column:company_name"`
		DeliveryDate string `gorm:"column:delivery_date"`
	}
	if err := db.Table("t_contract").
		Select("id, contract_no, IFNULL(contract_name,'') AS contract_name, IFNULL(customer_name,'') AS customer_name, IFNULL(company_name,'') AS company_name, DATE_FORMAT(delivery_date,'%Y-%m-%d') AS delivery_date").
		Where("id IN ?", contractIDs).Scan(&cs).Error; err != nil {
		return nil, err
	}
	for _, x := range cs {
		data.briefs[x.ID] = &contractBrief{
			contractNo: x.ContractNo, contractName: x.ContractName,
			customerName: x.CustomerName, companyName: x.CompanyName,
			deliveryDate: x.DeliveryDate,
		}
	}

	// 2) 合同下的生产订单（发货与入库都挂在订单上）
	var orders []struct {
		ID         int64 `gorm:"column:id"`
		ContractID int64 `gorm:"column:contract_id"`
	}
	if err := db.Table("t_production_order").
		Select("id, contract_id").
		Where("contract_id IN ? AND del_flag = '0'", contractIDs).Scan(&orders).Error; err != nil {
		return nil, err
	}
	orderContract := map[int64]int64{}
	orderIDs := make([]int64, 0, len(orders))
	for _, o := range orders {
		orderIDs = append(orderIDs, o.ID)
		orderContract[o.ID] = o.ContractID
	}
	if len(orderIDs) == 0 {
		return data, nil
	}

	// 3) 合同全部 BOM：份数是脏数据信号，生效份 = 已审核中 id 最大者（无已审核则 id 最大者）
	var boms []struct {
		ID          int64  `gorm:"column:id"`
		ContractID  int64  `gorm:"column:contract_id"`
		BomNo       string `gorm:"column:bom_no"`
		Status      string `gorm:"column:status"`
		ProjectName string `gorm:"column:project_name"`
	}
	if err := db.Table("t_bom_list b").
		Select("b.id, o.contract_id, b.bom_no, b.status, IFNULL(b.project_name,'') AS project_name").
		Joins("JOIN t_production_order o ON o.id = b.production_order_id").
		Where("o.contract_id IN ? AND o.del_flag = '0' AND b.del_flag = '0' AND b.production_order_id IN ?", contractIDs, orderIDs).
		Order("b.id ASC").Scan(&boms).Error; err != nil {
		return nil, err
	}
	bestScore := map[int64]int{}
	bomContract := map[int64]int64{}
	for _, b := range boms {
		cid := b.ContractID
		brief, ok := data.briefs[cid]
		if !ok {
			continue
		}
		brief.bomCount++
		if brief.projectName == "" {
			brief.projectName = b.ProjectName
		}
		bomContract[b.ID] = cid
		score := 0
		if b.Status == bomStatusApproved {
			score = 1
		}
		prev, has := bestScore[cid]
		if !has || score > prev || (score == prev && b.ID > brief.effBomID) {
			bestScore[cid] = score
			brief.effBomID = b.ID
			brief.effBomNo = b.BomNo
			brief.effBomStatus = b.Status
		}
	}

	// 4) 生效清单的构件行（需求侧唯一来源）
	effIDs := make([]int64, 0, len(data.briefs))
	for _, b := range data.briefs {
		if b.effBomID > 0 {
			effIDs = append(effIDs, b.effBomID)
		}
	}
	if len(effIDs) > 0 {
		var comps []bomComponentRow
		if err := db.Table("t_bom_detail").
			Select("id, bom_id, material_code, product_name, IFNULL(specification,'') AS specification, IFNULL(length,'') AS length, IFNULL(material_type,'') AS material_type, IFNULL(unit,'') AS unit, unit_weight, total_weight, required_quantity").
			Where("bom_id IN ? AND detail_type = '1'", effIDs).
			Order("sort_order ASC, id ASC").Scan(&comps).Error; err != nil {
			return nil, err
		}
		for _, cr := range comps {
			if cid, ok := bomContract[cr.BomID]; ok {
				data.comps[cid] = append(data.comps[cid], cr)
			}
		}
	}

	// 5) 合同下全部发货构件（不限清单份数，按编号+规格聚合）
	var ships []shipRow
	if err := db.Table("t_shipping_order_detail sd").
		Select("so.production_order_id, IFNULL(sd.component_code,'') AS component_code, IFNULL(sd.spec,'') AS spec, sd.unit_weight, sd.ship_qty, sd.weight_ton").
		Joins("JOIN t_shipping_order so ON so.id = sd.shipping_order_id").
		Where("so.production_order_id IN ? AND so.status != '9' AND so.del_flag = '0'", orderIDs).
		Scan(&ships).Error; err != nil {
		return nil, err
	}
	for _, s := range ships {
		cid, ok := orderContract[s.ProductionOrderID]
		if !ok {
			continue
		}
		if data.ships[cid] == nil {
			data.ships[cid] = map[string]shipAgg{}
		}
		key := componentKey(s.ComponentCode, s.Spec)
		agg := data.ships[cid][key]
		if agg.code == "" && agg.qty == 0 {
			agg.code, agg.spec = s.ComponentCode, s.Spec
		}
		agg.qty += s.ShipQty
		agg.ton += s.ton()
		data.ships[cid][key] = agg
	}

	// 6) 生产入库吨（参考值，不参与完成判定）
	var ins []struct {
		ProductionID int64   `gorm:"column:production_order_id"`
		Ton          float64 `gorm:"column:ton"`
	}
	if err := db.Table("t_inbound_order").
		Select("production_order_id, COALESCE(SUM(total_quantity),0) AS ton").
		Where("production_order_id IN ? AND inbound_type = '6' AND status = '2' AND del_flag = '0'", orderIDs).
		Group("production_order_id").Scan(&ins).Error; err != nil {
		return nil, err
	}
	for _, x := range ins {
		if cid, ok := orderContract[x.ProductionID]; ok {
			data.inbound[cid] += x.Ton
		}
	}
	return data, nil
}
