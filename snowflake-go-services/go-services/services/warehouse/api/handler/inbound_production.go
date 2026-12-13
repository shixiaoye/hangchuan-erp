package handler

import (
	"fmt"
	"strings"
	"sync/atomic"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/bom"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

// ========== 生产入库 ==========
// 业务模式（2026-11 改造）：生产人员按合同的构件清单勾「支数」入库，理论吨由服务端按
// Σ(构件单重 × 勾选支数) 派生，前端不填吨；手填吨的旧口径只保留给 PC 代录入。
//
// 流程：生产端勾构件 → 入库单(inbound_type=6, status=0 待审核) → 仓库审核(1) → 确认(2)：
//   - 提交入库即视为开工：生产端已移除「开始生产」手点，已审核(3) 订单由首张入库单置生产中(4)
//   - 成品库存按主表吨数加一次（明细是构件支数，绝不能逐行 addInventory，否则支数会当吨进库存）
//   - 构件行按「已确认入库支数」判定，累计达到需求支数才置 WAREHOUSED（支持分批入库）
//   - 订单进度 completion_rate = Σ已入库支数 ÷ Σ需求支数；满 100% 自动置已完成(5)
//
// 支数账「明细即账」：不在 t_bom_detail 落冗余列，而是从 t_inbound_order_detail 实时聚合，
// 与发货侧 shippedQtyForComponent 同范式；入库单被驳回(9)后占用额度自动释放。
// 历史吨单（订单 108 等）的明细 bom_detail_id=0，不参与支数账，改造后其支数进度从 0% 起算属预期。

// qtyEps 支数比较容差：required_quantity 是 decimal(10,2)，浮点累加会有尾差
const qtyEps = 0.001

// productionComponentStats 订单 BOM 构件汇总：理论总重（total_weight 单位 kg → 吨）与需求总支数
// 只统计生效份：多份 BOM 不去重会让入库上限与生产进度分母翻倍（入库永远达不到 100%）
func productionComponentStats(db *gorm.DB, orderID int64) (weightTon, qty float64) {
	db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id").
		Where("b.production_order_id = ? AND d.detail_type = '1'", orderID).
		Where("b.id = "+bom.EffectiveIDSQL("?"), orderID).
		Select("COALESCE(SUM(d.total_weight), 0) / 1000, COALESCE(SUM(d.required_quantity), 0)").Row().Scan(&weightTon, &qty)
	return
}

// componentInboundQty 批量取构件行的入库支数账，返回两个口径：
//
//	reserved：已占用支数（status!=9，含待审核/待确认）—— 提交时防重复超入
//	confirmed：已确认支数（status=2）—— 驱动构件置位与订单进度
//
// 只统计 bom_detail_id>0 的按构件明细：PC 代录入的旧吨单（bom_detail_id=0）不在此账内。
// db 传入以支持事务内复用（确认入库时本单仍是 status=1，聚合结果不含本单，由调用方显式并入）。
func (h *WarehouseHandler) componentInboundQty(db *gorm.DB, ids []int64) (reserved, confirmed map[int64]float64) {
	reserved = make(map[int64]float64, len(ids))
	confirmed = make(map[int64]float64, len(ids))
	if len(ids) == 0 {
		return
	}
	var rows []struct {
		BomDetailID int64   `gorm:"column:bom_detail_id"`
		Total       float64 `gorm:"column:total"`
		Done        float64 `gorm:"column:done"`
	}
	if err := db.Table("t_inbound_order_detail d").
		Joins("JOIN t_inbound_order o ON o.id = d.inbound_order_id").
		Where("d.bom_detail_id IN ? AND o.inbound_type = '6' AND o.status != '9' AND o.del_flag = '0'", ids).
		Select("d.bom_detail_id, COALESCE(SUM(d.inbound_quantity), 0) AS total, " +
			"COALESCE(SUM(CASE WHEN o.status = '2' THEN d.inbound_quantity ELSE 0 END), 0) AS done").
		Group("d.bom_detail_id").Scan(&rows).Error; err != nil {
		return reserved, confirmed
	}
	for _, r := range rows {
		reserved[r.BomDetailID] = r.Total
		confirmed[r.BomDetailID] = r.Done
	}
	return
}

// productionComponent 构件行入库所需字段（限生效 BOM 内的构件行）
type productionComponent struct {
	ID     int64   `gorm:"column:id"`
	Code   string  `gorm:"column:material_code"`
	Name   string  `gorm:"column:product_name"`
	Spec   string  `gorm:"column:specification"`
	Unit   string  `gorm:"column:unit"`
	UnitW  float64 `gorm:"column:unit_weight"`
	ReqQty float64 `gorm:"column:required_quantity"`
}

// productionOrderState 入库联动所需的生产订单快照（只读，不写库）
type productionOrderState struct {
	ProductQuantity float64    `gorm:"column:product_quantity"`
	Status          string     `gorm:"column:status"`
	ActualStartDate *time.Time `gorm:"column:actual_start_date"`
}

// markOrderInProgress 提交生产入库即视为开工：把已审核(3) 的订单推进到生产中(4)。
//
// 生产端已删掉「开始生产」按钮，若此处不流转，订单会长期停在 3：工作台「生产中」统计、
// 构件管理入口（inProgress 只认 status=4）永远看不到正在生产的订单。
// WHERE 带上 status='3' 做并发保护（两张单同时提交只写一次流转日志）。
func (h *WarehouseHandler) markOrderInProgress(tx *gorm.DB, orderID int64, orderNo string, startAt *time.Time, now time.Time, operator string) error {
	updates := map[string]interface{}{"status": "4", "update_time": now}
	if startAt == nil {
		updates["actual_start_date"] = now
	}
	res := tx.Table("t_production_order").Where("id = ? AND status = '3'", orderID).Updates(updates)
	if res.Error != nil || res.RowsAffected == 0 {
		return res.Error
	}
	return tx.Table("t_production_order_status_log").Create(map[string]interface{}{
		"production_order_id": orderID,
		"order_no":            orderNo,
		"old_status":          "3",
		"new_status":          "4",
		"operator_name":       operator,
		"operation_time":      now,
		"operation_remark":    "提交生产入库单，自动进入生产中",
	}).Error
}

// componentQtyRow 生效 BOM 构件行的支数账基础数据
type componentQtyRow struct {
	ID     int64   `gorm:"column:id"`
	ReqQty float64 `gorm:"column:required_quantity"`
	Status string  `gorm:"column:construction_status"`
}

// CreateProductionInbound 生产入库提交
//
// 两种入参口径并存：
//   - 按构件（生产端 APP，新）：items=[{bomDetailId, quantity(支)}]，吨由服务端派生、不可手填
//   - 按吨（PC 代录入，旧）：quantity=吨，写单条成品明细（bom_detail_id=0）
func (h *WarehouseHandler) CreateProductionInbound(c *gin.Context) {
	var body struct {
		ProductionOrderID int64   `json:"productionOrderId"`
		WarehouseID       int64   `json:"warehouseId"`
		Quantity          float64 `json:"quantity"`
		Items             []struct {
			BomDetailID int64   `json:"bomDetailId"`
			Quantity    float64 `json:"quantity"` // 新口径：勾选支数
		} `json:"items"`
		Remark   string `json:"remark"`
		Operator string `json:"operator"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if body.ProductionOrderID <= 0 {
		response.BadRequest(c, "请选择生产订单")
		return
	}
	if body.WarehouseID <= 0 {
		response.BadRequest(c, "请选择入库仓库")
		return
	}
	if len(body.Items) == 0 && body.Quantity <= 0 {
		response.BadRequest(c, "请勾选入库构件")
		return
	}

	// 生产订单
	var order struct {
		ID              int64      `gorm:"column:id"`
		TenantID        int64      `gorm:"column:tenant_id"`
		OrderNo         string     `gorm:"column:order_no"`
		ProductName     string     `gorm:"column:product_name"`
		ProductSpec     string     `gorm:"column:product_spec"`
		ProductQuantity float64    `gorm:"column:product_quantity"`
		Status          string     `gorm:"column:status"`
		ActualStartDate *time.Time `gorm:"column:actual_start_date"`
	}
	if err := h.db.Table("t_production_order").Where("id = ? AND del_flag = 0", body.ProductionOrderID).Take(&order).Error; err != nil {
		response.Error(c, 500, "生产订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该生产订单")
		return
	}
	if order.Status != "3" && order.Status != "4" {
		response.BadRequest(c, "仅已审核/生产中的订单可提交生产入库")
		return
	}

	// 仓库
	var whRow struct {
		ID     int64  `gorm:"column:id"`
		Name   string `gorm:"column:warehouse_name"`
		Tenant int64  `gorm:"column:tenant_id"`
	}
	if err := h.db.Table("t_warehouse").Where("id = ? AND is_delete = '0'", body.WarehouseID).Take(&whRow).Error; err != nil {
		response.Error(c, 500, "仓库不存在")
		return
	}

	// 成品物料（库存科目，按产品名查找/创建）—— 两个口径共用，保证成品库存维度不变
	operator := c.GetHeader("X-User-Name")
	matID, matCode, err := h.findOrCreateProductMaterial(order.TenantID, order.ProductName, order.ProductSpec, operator)
	if err != nil {
		response.Error(c, 500, "成品物料处理失败: "+err.Error())
		return
	}

	now := time.Now()
	details := make([]wh.WhInboundDetail, 0, len(body.Items))
	selfItems := make(map[int64]float64, len(body.Items))
	totalTon := 0.0

	if len(body.Items) > 0 {
		// 合并同构件行的重复勾选（连点或同构件跨批次累加）
		ids := make([]int64, 0, len(body.Items))
		for _, it := range body.Items {
			if it.BomDetailID <= 0 {
				response.BadRequest(c, "存在无效的构件行，请刷新后重试")
				return
			}
			if it.Quantity <= 0 {
				response.BadRequest(c, "构件支数必须大于 0")
				return
			}
			if _, dup := selfItems[it.BomDetailID]; !dup {
				ids = append(ids, it.BomDetailID)
			}
			selfItems[it.BomDetailID] += it.Quantity
		}

		// 构件必须属于该订单的生效 BOM 且为构件行：防越单、防把原料行混进来领料
		var comps []productionComponent
		if err := h.db.Table("t_bom_detail d").
			Joins("JOIN t_bom_list b ON b.id = d.bom_id").
			Where("d.id IN ? AND b.production_order_id = ? AND d.detail_type = '1'", ids, body.ProductionOrderID).
			Where("b.id = "+bom.EffectiveIDSQL("?"), body.ProductionOrderID).
			Select("d.id, d.material_code, d.product_name, d.specification, d.unit, d.unit_weight, d.required_quantity").
			Find(&comps).Error; err != nil {
			response.Error(c, 500, "构件校验失败: "+err.Error())
			return
		}
		if len(comps) != len(ids) {
			response.BadRequest(c, "部分构件不属于该订单的生效BOM，请刷新构件清单后重试")
			return
		}

		reserved, _ := h.componentInboundQty(h.db, ids)
		for _, cp := range comps {
			q := selfItems[cp.ID]
			// 防超入：已占用 + 本次 <= 需求（与发货侧防超发同口径，含在途未审核单）
			if reserved[cp.ID]+q > cp.ReqQty+qtyEps {
				response.BadRequest(c, fmt.Sprintf("构件[%s]入库超限：已占用 %.0f + 本次 %.0f 支超过需求 %.0f 支",
					cp.Code, reserved[cp.ID], q, cp.ReqQty))
				return
			}
			unit := cp.Unit
			if unit == "" {
				unit = "支"
			}
			kg := cp.UnitW * q
			totalTon += kg / 1000
			// 库存科目统一成品物料，构件信息只作明细快照（PC 入库详情按 bom_detail_id 还原构件账）
			details = append(details, wh.WhInboundDetail{
				MaterialID:    matID,
				MaterialNo:    matCode,
				MaterialName:  order.ProductName,
				BomDetailID:   cp.ID,
				ComponentCode: cp.Code,
				Spec:          cp.Spec,
				Unit:          unit,
				UnitWeight:    cp.UnitW,
				Quantity:      q,
				TotalWeight:   kg,
			})
		}
		if totalTon <= 0 {
			response.BadRequest(c, "勾选构件的理论重量为 0，请核对 BOM 中的构件单重")
			return
		}
	} else {
		// 旧口径：PC 代录入按吨，保留「累计不得超过构件理论总重」的上限校验
		var doneQty float64
		h.db.Table("t_inbound_order").
			Where("production_order_id = ? AND inbound_type = '6' AND status = '2' AND del_flag = '0'", body.ProductionOrderID).
			Select("COALESCE(SUM(total_quantity), 0)").Scan(&doneQty)
		limitQty := order.ProductQuantity
		if ton, _ := productionComponentStats(h.db, body.ProductionOrderID); ton > 0 {
			limitQty = ton
		}
		if limitQty > 0 && doneQty+body.Quantity > limitQty {
			response.BadRequest(c, fmt.Sprintf("累计已入库 %.2f 吨，本次 %.2f 吨将超过构件总量 %.2f 吨", doneQty, body.Quantity, limitQty))
			return
		}
		totalTon = body.Quantity
		details = append(details, wh.WhInboundDetail{
			MaterialID:   matID,
			MaterialNo:   matCode,
			MaterialName: order.ProductName,
			Spec:         order.ProductSpec,
			Unit:         "吨",
			Quantity:     body.Quantity,
		})
	}

	inbound := wh.WhInboundOrder{
		TenantID:          order.TenantID,
		InboundNo:         h.generateInboundNo(),
		InboundType:       "6", // 生产入库
		WhID:              body.WarehouseID,
		WhName:            whRow.Name,
		ProductionOrderID: order.ID,
		ProductionOrderNo: order.OrderNo,
		InboundDate:       now,
		TotalQuantity:     totalTon, // 恒为吨：构件口径下由 Σ(单重×支数) 派生
		TotalVariety:      len(details),
		Status:            "0",
		Remark:            body.Remark,
		CreateTime:        now,
		DetailList:        details,
	}

	err = h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&inbound).Error; err != nil {
			return err
		}
		for i := range inbound.DetailList {
			inbound.DetailList[i].InboundID = inbound.ID
			inbound.DetailList[i].InboundNo = inbound.InboundNo
		}
		if err := tx.Create(&inbound.DetailList).Error; err != nil {
			return err
		}
		return h.markOrderInProgress(tx, order.ID, order.OrderNo, order.ActualStartDate, now, operator)
	})
	if err != nil {
		response.Error(c, 500, "创建生产入库单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "生产入库单已提交，等待仓库审核", gin.H{
		"id":        inbound.ID,
		"inboundNo": inbound.InboundNo,
		"totalTon":  totalTon,
		"count":     len(details),
	})
}

// productMaterialCodeSeq 同秒内成品建码序号（原子自增），避免撞物料编码唯一键
var productMaterialCodeSeq uint64

// genProductMaterialCode 成品自动建码 CP+yyyyMMddHHmmss+4位序号
func genProductMaterialCode() string {
	seq := atomic.AddUint64(&productMaterialCodeSeq, 1) % 10000
	return fmt.Sprintf("CP%s%04d", time.Now().Format("20060102150405"), seq)
}

// findOrCreateProductMaterial 查找/创建成品物料（category=成品，按产品名精确匹配）
//
// username 为操作人（由调用方从网关注入的 X-User-Name 取得），用于给自动新建的成品物料留痕；
// warehouse 未挂 AuthMiddleware，不能走那个恒空的 usernameFromContext（读 gin context，见 docs §3.11）。
// tenant_id 用传入的 tid（本行已按 order.TenantID 赋值，D6 后与租户化唯一键口径一致）。
func (h *WarehouseHandler) findOrCreateProductMaterial(tid int64, name, spec string, username string) (int64, string, error) {
	if name == "" {
		name = "生产成品"
	}
	var mat struct {
		ID   int64  `gorm:"column:id"`
		Code string `gorm:"column:material_code"`
	}
	err := h.db.Table("t_material").
		Where("material_name = ? AND (category_name = '成品' OR category_name LIKE '%成品%') AND status = '0' AND tenant_id = ?", name, tid).
		Order("id ASC").Take(&mat).Error
	if err == nil {
		return mat.ID, mat.Code, nil
	}

	// 自动创建成品物料
	now := time.Now()
	ins := map[string]interface{}{
		"tenant_id":     tid,
		"material_name": name,
		"category_name": "成品",
		"specification": spec,
		"unit":          "吨",
		"status":        "0",
		"create_by":     username,
		"create_time":   now,
		"update_time":   now,
	}
	var code string
	var createErr error
	// 唯一键冲突时重新取码重试
	for attempt := 0; attempt < 5; attempt++ {
		code = genProductMaterialCode()
		ins["material_code"] = code
		if createErr = h.db.Table("t_material").Create(ins).Error; createErr == nil {
			break
		}
		if !strings.Contains(createErr.Error(), "uk_material_code") {
			break
		}
	}
	if createErr != nil {
		return 0, "", createErr
	}
	var id int64
	if err := h.db.Table("t_material").Where("material_code = ?", code).Pluck("id", &id).Error; err != nil {
		return 0, "", err
	}
	return id, code, nil
}

// addProductionInventoryOnce 生产入库确认时按主表吨数将成品库存入账一次（只记一笔）。
//
// 库存科目取第一条明细：同一张生产入库单的所有构件行都指向同一成品物料（构建时统一写 matID），
// 构件编号只作明细快照。按构件口径下明细 quantity 是支数，因此必须用主表 total_quantity（吨）入账，
// 不能逐行累加。
func (h *WarehouseHandler) addProductionInventoryOnce(tx *gorm.DB, exist wh.WhInboundOrder, details []wh.WhInboundDetail, keeper string, now time.Time) error {
	if len(details) == 0 {
		return fmt.Errorf("生产入库单没有明细，无法入账")
	}
	if exist.TotalQuantity <= 0 {
		return fmt.Errorf("生产入库吨数异常（%v），无法入账", exist.TotalQuantity)
	}
	head := details[0]
	ton := exist.TotalQuantity
	if err := h.addInventory(tx, wh.WhInboundDetail{
		MaterialID:   head.MaterialID,
		MaterialNo:   head.MaterialNo,
		MaterialName: head.MaterialName,
		Spec:         head.Spec,
		Unit:         "吨",
		Quantity:     ton,
	}, exist.WhID, exist.WhName, now, exist.TenantID); err != nil {
		return err
	}
	return tx.Create(&wh.WhStockRecord{
		RecordNo:     "SR" + now.Format("20060102150405"),
		RecordType:   "1",
		MaterialID:   head.MaterialID,
		MaterialNo:   head.MaterialNo,
		MaterialName: head.MaterialName,
		Spec:         head.Spec,
		Unit:         "吨",
		WhID:         exist.WhID,
		WhName:       exist.WhName,
		Quantity:     ton,
		SourceType:   exist.InboundType,
		SourceNo:     exist.InboundNo,
		Operator:     keeper,
		Remark:       "生产入库确认入库",
		CreateTime:   now,
	}).Error
}

// syncProductionOrderOnInbound 生产入库确认后联动生产订单。按明细形态分流：
//
//   - 有构件明细（生产端按构件提交）：支数驱动 —— 逐行累计已入库支数，入满才置 WAREHOUSED，
//     进度与完成判定按支数；completed_quantity 仍写累计吨，保住 PC 侧吨口径的可读性
//   - 无构件明细（PC 代录入按吨旧单）：沿用旧行为 —— 累计吨 ÷ 理论吨算进度，整批未发货构件置 WAREHOUSED
//
// selfQty 为本单吨数（取主表 total_quantity，不能累加明细：构件明细的 quantity 是支数）；
// selfItems 为本单构件行支数（空表示按吨旧单）。
func (h *WarehouseHandler) syncProductionOrderOnInbound(tx *gorm.DB, orderID int64, selfQty float64, selfItems map[int64]float64, now time.Time, operator string) error {
	var order productionOrderState
	if err := tx.Table("t_production_order").Where("id = ?", orderID).Take(&order).Error; err != nil {
		return err
	}
	var doneTon float64
	if err := tx.Table("t_inbound_order").
		Where("production_order_id = ? AND inbound_type = '6' AND status = '2' AND del_flag = '0'", orderID).
		Select("COALESCE(SUM(total_quantity), 0)").Scan(&doneTon).Error; err != nil {
		return err
	}
	doneTon += selfQty // 事务内本单尚未置 status=2，累计需显式并入

	updates := map[string]interface{}{
		"completed_quantity": doneTon,
		"update_time":        now,
	}
	// 开始生产时间兜底：生产中/已完成但从未记录开始时间（含改造后不再手点「开始生产」的订单）时，
	// 取最早一条已确认生产入库的入库时间作为实际开始时间
	if order.ActualStartDate == nil {
		var firstIn *time.Time
		tx.Table("t_inbound_order").
			Where("production_order_id = ? AND inbound_type = '6' AND status = '2' AND del_flag = '0'", orderID).
			Select("MIN(inbound_time)").Scan(&firstIn)
		if firstIn != nil {
			updates["actual_start_date"] = *firstIn
		}
	}

	// 生效 BOM 的构件清单：支数口径的分母，也是逐行置位的依据
	var comps []componentQtyRow
	if err := tx.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON b.id = d.bom_id").
		Where("b.production_order_id = ? AND d.detail_type = '1'", orderID).
		Where("b.id = "+bom.EffectiveIDSQL("?"), orderID).
		Select("d.id, d.required_quantity, d.construction_status").
		Find(&comps).Error; err != nil {
		return err
	}

	if len(selfItems) > 0 && len(comps) > 0 {
		return h.syncOrderByComponentQty(tx, orderID, updates, order, comps, selfItems, now, operator)
	}
	return h.syncOrderByTon(tx, orderID, updates, order, doneTon, now, operator)
}

// syncOrderByComponentQty 支数口径：入满才置 WAREHOUSED，进度=Σ已入库支数÷Σ需求支数，满量自动已完成。
func (h *WarehouseHandler) syncOrderByComponentQty(tx *gorm.DB, orderID int64, updates map[string]interface{},
	order productionOrderState, comps []componentQtyRow, selfItems map[int64]float64, now time.Time, operator string) error {

	ids := make([]int64, 0, len(comps))
	for _, c := range comps {
		ids = append(ids, c.ID)
	}
	_, confirmed := h.componentInboundQty(tx, ids)

	totalReq, totalIn := 0.0, 0.0
	for _, c := range comps {
		// 事务内本单仍是 status=1，聚合结果不含本单，需显式并入
		in := confirmed[c.ID] + selfItems[c.ID]
		if c.ReqQty > 0 && in > c.ReqQty {
			in = c.ReqQty // 异常超量不让进度虚高
		}
		totalReq += c.ReqQty
		totalIn += in
		// 入满才置「已入库待发」；SHIPPED 不回收、REWORK 回下料重走，均已入库不再覆盖
		if c.ReqQty > 0 && in+qtyEps >= c.ReqQty &&
			c.Status != "WAREHOUSED" && c.Status != "SHIPPED" && c.Status != "REWORK" {
			if err := tx.Table("t_bom_detail").Where("id = ?", c.ID).Updates(map[string]interface{}{
				"construction_status":   "WAREHOUSED",
				"current_operator_id":   0,
				"current_operator_name": operator,
				"last_progress_time":    now,
			}).Error; err != nil {
				return err
			}
		}
	}

	rate := 0.0
	if totalReq > 0 {
		rate = totalIn * 100 / totalReq
		if rate > 100 {
			rate = 100
		}
	}
	updates["completion_rate"] = rate
	// 完成判定：支数账满 100%（构件全部入库）。已审核(3)/生产中(4) 均可直接完成，生产端不再手点「完成生产」
	if (order.Status == "3" || order.Status == "4") && totalReq > 0 && totalIn+qtyEps >= totalReq {
		updates["status"] = "5"
		updates["actual_end_date"] = now
	}
	return tx.Table("t_production_order").Where("id = ?", orderID).Updates(updates).Error
}

// syncOrderByTon 吨口径（PC 代录入旧单）：保持改造前行为，不改历史语义。
func (h *WarehouseHandler) syncOrderByTon(tx *gorm.DB, orderID int64, updates map[string]interface{},
	order productionOrderState, doneTon float64, now time.Time, operator string) error {
	// 满量/进度阈值 = BOM 构件理论总重（吨）；无构件数据时回退订单计划数量
	limitQty := order.ProductQuantity
	if ton, _ := productionComponentStats(tx, orderID); ton > 0 {
		limitQty = ton
	}
	rate := 0.0
	if limitQty > 0 {
		rate = doneTon * 100 / limitQty
		if rate > 100 {
			rate = 100
		}
	}
	updates["completion_rate"] = rate
	if (order.Status == "3" || order.Status == "4") && limitQty > 0 && doneTon >= limitQty {
		updates["status"] = "5"
		updates["actual_end_date"] = now
	}
	if err := tx.Table("t_production_order").Where("id = ?", orderID).Updates(updates).Error; err != nil {
		return err
	}

	// 构件批量置为已入库（仅 PENDING/中间态，SHIPPED/REWORK 不动）
	// 只动生效份：否则重复导入的历史 BOM 构件会被无源由置为已入库，与实际生产记录不一致
	componentStatuses := []string{"PENDING", "CUTTING", "ASSEMBLING", "WELDING", "PAINTING", ""}
	return tx.Table("t_bom_detail").
		Where("bom_id = "+bom.EffectiveIDSQL("?")+" AND detail_type = '1' AND construction_status IN ?", orderID, componentStatuses).
		Updates(map[string]interface{}{
			"construction_status":   "WAREHOUSED",
			"current_operator_id":   0,
			"current_operator_name": operator,
			"last_progress_time":    now,
		}).Error
}
