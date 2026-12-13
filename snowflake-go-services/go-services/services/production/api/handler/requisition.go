package handler

import (
	"encoding/json"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	commonbom "github.com/snowflake/erp/common/bom"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	pm "github.com/snowflake/erp/services/production/model"
	"gorm.io/gorm"
)

// RequisitionHandler 提料单生成（生产端一键提料）
type RequisitionHandler struct {
	db *gorm.DB
}

func NewRequisitionHandler(db *gorm.DB) *RequisitionHandler {
	return &RequisitionHandler{db: db}
}

// RegisterRequisitionRoutes 提料单路由
func (h *RequisitionHandler) RegisterRequisitionRoutes(rg *gin.RouterGroup) {
	rg.POST("/orders/generateRequisition", h.GenerateRequisition)
	rg.GET("/orders/:id/materials", h.OrderMaterials)
	rg.POST("/orders/requisition/requalify/:id", h.RequalifyRequisition)
}

// ========== 提料单本地模型（t_material_requisition 系列，生产端只写不读） ==========

// RequisitionRow 提料单主表
type RequisitionRow struct {
	ID                   int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID             int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	RequisitionNo        string     `gorm:"column:requisition_no" json:"requisitionNo"`
	ProductionOrderID    *int64     `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo    string     `gorm:"column:production_order_no" json:"productionOrderNo"`
	WarehouseID          *int64     `gorm:"column:warehouse_id" json:"warehouseId"`
	WarehouseName        string     `gorm:"column:warehouse_name" json:"warehouseName"`
	BomNo                string     `gorm:"column:bom_no" json:"bomNo"`
	ApplicantID          *int64     `gorm:"column:applicant_id" json:"applicantId"`
	ApplicantName        string     `gorm:"column:applicant_name" json:"applicantName"`
	ApplicationDate      *time.Time `gorm:"column:application_date" json:"applicationDate"`
	Purpose              string     `gorm:"column:purpose" json:"purpose"`
	TotalItems           int        `gorm:"column:total_items" json:"totalItems"`
	TotalQuantity        float64    `gorm:"column:total_quantity" json:"totalQuantity"`
	Status               string     `gorm:"column:status" json:"status"`
	PendingMaterialCount int        `gorm:"column:pending_material_count" json:"pendingMaterialCount"`
	SourceBomDetailIds   string     `gorm:"column:source_bom_detail_ids" json:"sourceBomDetailIds"`
	CreateBy             string     `gorm:"column:create_by" json:"createBy"`
	CreateTime           time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy             string     `gorm:"column:update_by" json:"updateBy"`
	UpdateTime           time.Time  `gorm:"column:update_time" json:"updateTime"`
	DelFlag              string     `gorm:"column:del_flag" json:"delFlag"`
}

func (RequisitionRow) TableName() string { return "t_material_requisition" }

// RequisitionDetailRow 提料单明细
type RequisitionDetailRow struct {
	ID                 int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RequisitionID      int64     `gorm:"column:requisition_id" json:"requisitionId"`
	ProductID          *int64    `gorm:"column:product_id" json:"productId"`
	ProductName        string    `gorm:"column:product_name" json:"productName"`
	Specification      string    `gorm:"column:specification" json:"specification"`
	Length             string    `gorm:"column:length" json:"length"`
	Material           string    `gorm:"column:material" json:"material"`
	Unit               string    `gorm:"column:unit" json:"unit"`
	RequiredQuantity   float64   `gorm:"column:required_quantity" json:"requiredQuantity"`
	ActualQuantity     float64   `gorm:"column:actual_quantity" json:"actualQuantity"`
	CurrentStock       float64   `gorm:"column:current_stock" json:"currentStock"`
	StockSufficient    string    `gorm:"column:stock_sufficient" json:"stockSufficient"`
	ShortageQuantity   float64   `gorm:"column:shortage_quantity" json:"shortageQuantity"`
	PartialDeductedQty float64   `gorm:"column:partial_deducted_quantity" json:"partialDeductedQuantity"`
	MaterialID         *int64    `gorm:"column:material_id" json:"materialId"`
	UnitWeight         float64   `gorm:"column:unit_weight" json:"unitWeight"`
	TotalWeight        float64   `gorm:"column:total_weight" json:"totalWeight"`
	CreateBy           string    `gorm:"column:create_by" json:"createBy"`
	CreateTime         time.Time `gorm:"column:create_time" json:"createTime"`
	UpdateBy           string    `gorm:"column:update_by" json:"updateBy"`
	UpdateTime         time.Time `gorm:"column:update_time" json:"updateTime"`
}

func (RequisitionDetailRow) TableName() string { return "t_material_requisition_detail" }

// RequisitionShortageRow 缺料池行（t_material_requisition_shortage）
type RequisitionShortageRow struct {
	ID                   int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RequisitionID        int64      `gorm:"column:requisition_id" json:"requisitionId"`
	RequisitionNo        string     `gorm:"column:requisition_no" json:"requisitionNo"`
	RequisitionDetailID  int64      `gorm:"column:requisition_detail_id" json:"requisitionDetailId"`
	MaterialID           *int64     `gorm:"column:material_id" json:"materialId"`
	MaterialName         string     `gorm:"column:material_name" json:"materialName"`
	Specification        string     `gorm:"column:specification" json:"specification"`
	Length               string     `gorm:"column:length" json:"length"`
	MaterialType         string     `gorm:"column:material_type" json:"materialType"`
	Unit                 string     `gorm:"column:unit" json:"unit"`
	UnitWeight           float64    `gorm:"column:unit_weight" json:"unitWeight"`
	WarehouseID          *int64     `gorm:"column:warehouse_id" json:"warehouseId"`
	WarehouseName        string     `gorm:"column:warehouse_name" json:"warehouseName"`
	ProductionOrderID    *int64     `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo    string     `gorm:"column:production_order_no" json:"productionOrderNo"`
	BomNo                string     `gorm:"column:bom_no" json:"bomNo"`
	RequiredQuantity     float64    `gorm:"column:required_quantity" json:"requiredQuantity"`
	CurrentStock         float64    `gorm:"column:current_stock" json:"currentStock"`
	ShortageQuantity     float64    `gorm:"column:shortage_quantity" json:"shortageQuantity"`
	TotalWeight          float64    `gorm:"column:total_weight" json:"totalWeight"`
	ResolvedQuantity     float64    `gorm:"column:resolved_quantity" json:"resolvedQuantity"`
	TransferAvailableQty float64    `gorm:"column:transfer_available_quantity" json:"transferAvailableQuantity"`
	TransferDetail       string     `gorm:"column:transfer_detail" json:"transferDetail"`
	Status               string     `gorm:"column:status" json:"status"`
	CreateBy             string     `gorm:"column:create_by" json:"createBy"`
	CreateTime           *time.Time `gorm:"column:create_time" json:"createTime"`
	UpdateBy             string     `gorm:"column:update_by" json:"updateBy"`
	UpdateTime           *time.Time `gorm:"column:update_time" json:"updateTime"`
	DelFlag              string     `gorm:"column:del_flag" json:"delFlag"`
}

func (RequisitionShortageRow) TableName() string { return "t_material_requisition_shortage" }

// stockQty 库存行
type stockQty struct {
	Quantity          float64
	AvailableQuantity float64
}

// transferRow 其他仓库可调拨库存
type transferRow struct {
	WarehouseID   int64   `json:"warehouseId"`
	WarehouseName string  `json:"warehouseName"`
	Qty           float64 `json:"qty"`
}

// OrderMaterials 订单原料行清单（按吨领料页初始化）
// 返回原料行（detail_type IS NULL/”/'2'）理论需求/总重及指定仓库可用库存；
// 传 warehouseId 时精确返回该仓库可用量，否则为 0（库存以提交时后端校验为准）
func (h *RequisitionHandler) OrderMaterials(c *gin.Context) {
	orderID, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	warehouseID, _ := strconv.ParseInt(c.Query("warehouseId"), 10, 64)

	var order pm.ProductionOrder
	if err := h.db.Select("tenant_id").First(&order, orderID).Error; err != nil {
		response.Error(c, 500, "生产订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该生产订单")
		return
	}
	var bom pm.BomList
	if err := h.db.Where("production_order_id = ? AND del_flag = 0", orderID).
		Order("id DESC").First(&bom).Error; err != nil {
		response.Error(c, 500, "生产订单未关联BOM清单")
		return
	}
	var details []pm.BomDetail
	if err := h.db.Where("bom_id = ? AND (detail_type IS NULL OR detail_type = '' OR detail_type = '2')", bom.ID).
		Order("sort_order ASC, id ASC").Find(&details).Error; err != nil {
		response.ServerError(c, "查询原料清单失败")
		return
	}

	// 批量取仓库可用库存（物料主数据行 product_id > 0）
	available := make(map[int64]float64)
	var ids []int64
	for _, d := range details {
		if d.ProductID > 0 {
			ids = append(ids, d.ProductID)
		}
	}
	if len(ids) > 0 && warehouseID > 0 {
		q := h.db.Table("t_material_stock").
			Select("material_id, available_quantity").
			Where("material_id IN ? AND warehouse_id = ?", ids, warehouseID)
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		var rows []struct {
			MaterialID        int64
			AvailableQuantity float64
		}
		q.Scan(&rows)
		for _, r := range rows {
			available[r.MaterialID] = r.AvailableQuantity
		}
	}

	type materialRow struct {
		BomDetailID   int64   `json:"bomDetailId"`
		MaterialCode  string  `json:"materialCode"`
		ProductName   string  `json:"productName"`
		Specification string  `json:"specification"`
		Unit          string  `json:"unit"`
		RequiredQty   float64 `json:"requiredQuantity"` // 理论需求量（原单位：米/KG）
		TotalWeight   float64 `json:"totalWeight"`      // 理论总重（KG）
		CurrentStock  float64 `json:"currentStock"`     // 所选仓库可用量（原单位）
	}
	list := make([]materialRow, 0, len(details))
	for _, d := range details {
		list = append(list, materialRow{
			BomDetailID:   d.ID,
			MaterialCode:  d.MaterialCode,
			ProductName:   d.ProductName,
			Specification: d.Specification,
			Unit:          d.Unit,
			RequiredQty:   d.RequiredQuantity,
			TotalWeight:   d.TotalWeight,
			CurrentStock:  available[d.ProductID],
		})
	}
	response.Success(c, list)
}

// GenerateRequisition 一键生成提料单（生产订单原料行 → 物料汇总 → 提料单 + 库存校验 + 缺料池 + 自动采购申请草稿）
// 入参：{ "orderId": 1, "bomDetailIds": [1,2,3](可选，缺省=全部原料行), "warehouseId": 10(必填),
//
//	"items": [{"bomDetailId":1,"tons":2.5}](可选，按吨领料时逐行覆盖领用量) }
//
// tons 换算：领用原单位数量 = tons×1000 ÷ (行总重KG ÷ 理论数量)；unit 为 KG 时系数=1。
// 注意：只取原料行（detail_type='2'），构件行无物料库存、不直接领用（与 validateStock 口径一致）
func (h *RequisitionHandler) GenerateRequisition(c *gin.Context) {
	var req struct {
		OrderID      int64   `json:"orderId"`
		BomDetailIds []int64 `json:"bomDetailIds"`
		WarehouseID  int64   `json:"warehouseId"`
		Items        []struct {
			BomDetailID int64   `json:"bomDetailId"`
			Tons        float64 `json:"tons"` // 按吨领用量（<=0 忽略，保持 BOM 理论量）
		} `json:"items"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.OrderID <= 0 {
		response.BadRequest(c, "orderId参数不能为空")
		return
	}
	if req.WarehouseID <= 0 {
		response.BadRequest(c, "请选择领料仓库")
		return
	}
	uid, uname := currentUser(c)
	now := time.Now()

	// 1. 校验生产订单租户归属与状态：已完成/已取消的订单不能再提料（PC 与 APP 都会挡住）
	var prodOrder pm.ProductionOrder
	if err := h.db.Select("tenant_id, status").First(&prodOrder, req.OrderID).Error; err != nil {
		response.Error(c, 500, "生产订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, prodOrder.TenantID) {
		response.Forbidden(c, "无权操作该生产订单")
		return
	}
	if prodOrder.Status == "5" || prodOrder.Status == "9" {
		response.BadRequest(c, "生产订单已完成或已取消，不能再提料")
		return
	}
	// 领料单/缺料池/自动采购申请的租户一律跟随生产订单：超管 PC 代工人提料时
	// BodyTenantID 会落到默认租户 1，真实租户看不到这些单据，闭环断在采购环节。
	tid := prodOrder.TenantID
	if tid <= 0 {
		tid = tenant.BodyTenantID(c, 0)
	}

	// 2. 查 BOM：取订单的生效份（已审核中 id 最大），不是单纯 id 最大。
	// 否则重复导入后提料会按最后一份（可能是草稿）算需求，与装车/预检口径分叉。
	var bom pm.BomList
	if err := h.db.Where("id = "+commonbom.EffectiveIDSQL("?")+" AND del_flag = 0", req.OrderID).
		First(&bom).Error; err != nil {
		response.Error(c, 500, "生产订单未关联BOM清单")
		return
	}

	// 2. 查原料明细（仅原料行 detail_type='2'，旧数据为空视为物料；构件行无库存不直接领用）
	query := h.db.Where("bom_id = ? AND (detail_type IS NULL OR detail_type = '2')", bom.ID)
	if len(req.BomDetailIds) > 0 {
		query = query.Where("id IN ?", req.BomDetailIds)
	}
	var details []pm.BomDetail
	if err := query.Order("sort_order ASC, id ASC").Find(&details).Error; err != nil {
		response.ServerError(c, "查询构件失败")
		return
	}
	if len(details) == 0 {
		response.Error(c, 500, "未选择任何构件")
		return
	}

	// 2.1 按吨领料量覆盖（可选）：tons×1000 ÷ kgPerUnit 折回原单位数量，保留 2 位小数
	// kgPerUnit = 行理论总重 ÷ 理论数量；unit_weight 缺失时按此推导；仍不可得（吨/KG）按单位兜底
	for _, it := range req.Items {
		if it.BomDetailID <= 0 || it.Tons <= 0 {
			continue
		}
		for i := range details {
			d := &details[i]
			if d.ID != it.BomDetailID {
				continue
			}
			kgPerUnit := 0.0
			if d.RequiredQuantity > 0 && d.TotalWeight > 0 {
				kgPerUnit = d.TotalWeight / d.RequiredQuantity
			} else if d.UnitWeight > 0 {
				kgPerUnit = d.UnitWeight
			} else {
				switch d.Unit {
				case "KG", "kg", "千克":
					kgPerUnit = 1
				case "吨", "T", "t":
					kgPerUnit = 1000
				}
			}
			if kgPerUnit > 0 {
				d.RequiredQuantity = math.Round(it.Tons*1000/kgPerUnit*100) / 100
				d.UnitWeight = kgPerUnit
				d.TotalWeight = math.Round(it.Tons*1000*100) / 100
			}
		}
	}

	// 3. 按 物料编码|物料名称|规格 合并物料
	type mergedKey struct {
		code string
		name string
		spec string
	}
	merged := make(map[mergedKey]*RequisitionDetailRow)
	var order []mergedKey
	for _, d := range details {
		name := d.ProductName
		if name == "" {
			name = d.MaterialCode
		}
		key := mergedKey{d.MaterialCode, name, d.Specification}
		if row, ok := merged[key]; ok {
			row.RequiredQuantity += d.RequiredQuantity
			row.TotalWeight += d.TotalWeight // 同物料多行合并时重量需累加
		} else {
			mid := d.ProductID
			merged[key] = &RequisitionDetailRow{
				ProductID:        &mid,
				ProductName:      name,
				Specification:    d.Specification,
				Length:           d.Length,
				Material:         d.MaterialType,
				Unit:             d.Unit,
				RequiredQuantity: d.RequiredQuantity,
				ActualQuantity:   0,
				MaterialID:       &mid,
				UnitWeight:       d.UnitWeight,
				TotalWeight:      d.TotalWeight,
				CreateBy:         uname,
				CreateTime:       now,
				UpdateBy:         uname,
				UpdateTime:       now,
			}
			order = append(order, key)
		}
	}
	itemList := make([]*RequisitionDetailRow, 0, len(order))
	var totalQty float64
	for _, k := range order {
		itemList = append(itemList, merged[k])
		totalQty += merged[k].RequiredQuantity
	}

	// 4. 仓库名（同时校验仓库租户归属）
	var wh struct {
		WarehouseName string
		TenantID      int64
	}
	h.db.Table("t_warehouse").Where("id = ?", req.WarehouseID).Select("warehouse_name, tenant_id").Scan(&wh)
	if wh.WarehouseName == "" || !tenant.TenantAccessible(c, wh.TenantID) {
		response.BadRequest(c, "请选择有效的领料仓库")
		return
	}
	warehouseName := wh.WarehouseName

	// 5. 组装提料单
	sb := strings.Builder{}
	sb.WriteString(",")
	for _, d := range details {
		sb.WriteString(strconv.FormatInt(d.ID, 10))
		sb.WriteString(",")
	}
	requisitionNo := h.genRequisitionNo()
	oid := bom.ProductionOrderID
	wid := req.WarehouseID
	requisition := RequisitionRow{
		TenantID:           tid,
		RequisitionNo:      requisitionNo,
		ProductionOrderID:  &oid,
		ProductionOrderNo:  bom.ProductionOrderNo,
		WarehouseID:        &wid,
		WarehouseName:      warehouseName,
		BomNo:              bom.BomNo,
		ApplicantID:        &uid,
		ApplicantName:      uname,
		ApplicationDate:    &now,
		Purpose:            "原料一键提料（" + strconv.Itoa(len(details)) + "项原料）",
		TotalItems:         len(itemList),
		TotalQuantity:      totalQty,
		Status:             "1",
		SourceBomDetailIds: sb.String(),
		CreateBy:           uname,
		CreateTime:         now,
		UpdateBy:           uname,
		UpdateTime:         now,
		DelFlag:            "0",
	}

	// 6. 事务：建单 + 明细 + 库存校验（扣减/缺料池）+ 自动采购申请草稿
	var shortageCount, transferableCount int
	var prID int64
	var txErr error
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&requisition).Error; err != nil {
			return err
		}
		for i := range itemList {
			itemList[i].RequisitionID = requisition.ID
		}
		if err := tx.Create(&itemList).Error; err != nil {
			return err
		}

		// 6.1 库存校验（仅物料主数据模式：material_id 非空）
		// 注意：只校验不扣减——实际扣减统一在仓库确认领料（confirm-pick）时执行，避免双重扣减
		var shortages []RequisitionShortageRow
		for _, item := range itemList {
			if item.MaterialID == nil || *item.MaterialID <= 0 {
				continue
			}
			var st stockQty
			tx.Table("t_material_stock").
				Where("warehouse_id = ? AND material_id = ?", req.WarehouseID, *item.MaterialID).
				Select("quantity, available_quantity").Scan(&st)
			available := st.AvailableQuantity

			if available >= item.RequiredQuantity {
				// 充足：标记即可，不扣减
				item.PartialDeductedQty = 0
				item.ShortageQuantity = 0
				item.StockSufficient = "1"
				item.CurrentStock = available - item.RequiredQuantity
				if err := tx.Save(item).Error; err != nil {
					return err
				}
				continue
			}

			// 缺料：不扣减，直接写缺料池（补货后由确认领料统一校验扣减）
			shortageQty := item.RequiredQuantity - available
			item.PartialDeductedQty = 0
			item.ShortageQuantity = shortageQty
			item.StockSufficient = "0"
			item.CurrentStock = available
			// 单重兜底：unit_weight 缺失时按 行总重 ÷ 理论数量 推导
			kgPerUnit := item.UnitWeight
			if kgPerUnit <= 0 && item.TotalWeight > 0 && item.RequiredQuantity > 0 {
				kgPerUnit = item.TotalWeight / item.RequiredQuantity
			}
			if err := tx.Save(item).Error; err != nil {
				return err
			}

			// 其他仓库可调拨快照（仅提示）
			var others []transferRow
			tx.Table("t_material_stock s").
				Joins("LEFT JOIN t_warehouse w ON s.warehouse_id = w.id").
				Where("s.material_id = ? AND s.warehouse_id <> ? AND s.available_quantity > 0", *item.MaterialID, req.WarehouseID).
				Select("s.warehouse_id AS warehouse_id, w.warehouse_name AS warehouse_name, s.available_quantity AS qty").
				Scan(&others)
			var transferTotal float64
			var transferJSON string
			if len(others) > 0 {
				for _, o := range others {
					transferTotal += o.Qty
				}
				if b, err := json.Marshal(others); err == nil {
					transferJSON = string(b)
				}
			}
			shortages = append(shortages, RequisitionShortageRow{
				RequisitionID:        requisition.ID,
				RequisitionNo:        requisitionNo,
				RequisitionDetailID:  item.ID,
				MaterialID:           item.MaterialID,
				MaterialName:         item.ProductName,
				Specification:        item.Specification,
				Length:               item.Length,
				MaterialType:         item.Material,
				Unit:                 item.Unit,
				WarehouseID:          &wid,
				WarehouseName:        warehouseName,
				ProductionOrderID:    &oid,
				ProductionOrderNo:    bom.ProductionOrderNo,
				BomNo:                bom.BomNo,
				RequiredQuantity:     item.RequiredQuantity,
				CurrentStock:         available,
				ShortageQuantity:     shortageQty,
				UnitWeight:           math.Round(kgPerUnit*10000) / 10000,
				TotalWeight:          math.Round(kgPerUnit*shortageQty*10000) / 10000,
				TransferAvailableQty: transferTotal,
				TransferDetail:       transferJSON,
				Status:               "0",
				CreateBy:             uname,
				CreateTime:           &now,
				UpdateBy:             uname,
				UpdateTime:           &now,
				DelFlag:              "0",
			})
			if transferTotal > 0 {
				transferableCount++
			}
		}

		// 6.2 更新提料单状态
		if len(shortages) > 0 {
			shortageCount = len(shortages)
			if err := tx.Model(&RequisitionRow{}).Where("id = ?", requisition.ID).
				Updates(map[string]interface{}{
					"status": "5", "pending_material_count": shortageCount, "update_time": now,
				}).Error; err != nil {
				return err
			}
			// 6.3 写缺料池
			if err := tx.Create(&shortages).Error; err != nil {
				return err
			}
			// 6.4 自动生成采购申请草稿并绑定
			prID, txErr = h.autoGenPurchaseDraft(tx, requisition, shortages, uname, now, tid)
			if txErr != nil {
				return txErr
			}
		}
		return nil
	})
	if err != nil {
		response.Error(c, 500, "生成提料单失败: "+err.Error())
		return
	}

	msg := "提料单已生成，合并了 " + strconv.Itoa(len(details)) + " 项原料的物料需求"
	if shortageCount > 0 {
		msg += "；其中 " + strconv.Itoa(shortageCount) + " 项库存不足，已加入缺料池并自动生成采购申请"
	} else {
		msg += "，库存充足可直接领料"
	}
	response.SuccessMsg(c, msg, gin.H{
		"requisitionId":     requisition.ID,
		"requisitionNo":     requisitionNo,
		"totalItems":        len(itemList),
		"shortageCount":     shortageCount,
		"transferableCount": transferableCount,
		"purchaseRequestId": prID,
	})
}

// RequalifyRequisition 缺料提料单重新校验（补货后调用）
// 重新核对每项明细库存：全部充足 → 状态 5缺料 → 1已审（可领料）；仍缺料则更新缺料池缺口并保持 5
func (h *RequisitionHandler) RequalifyRequisition(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var requisition RequisitionRow
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&requisition).Error; err != nil {
		response.Error(c, 500, "提料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, requisition.TenantID) {
		response.Forbidden(c, "无权操作该提料单")
		return
	}
	if requisition.Status != "5" {
		response.Error(c, 500, "只有缺料状态的提料单才能重新校验")
		return
	}

	var items []RequisitionDetailRow
	if err := h.db.Where("requisition_id = ?", id).Find(&items).Error; err != nil || len(items) == 0 {
		response.ServerError(c, "提料单没有明细")
		return
	}

	now := time.Now()
	shortageCount := 0
	err := h.db.Transaction(func(tx *gorm.DB) error {
		for i := range items {
			item := &items[i]
			if item.MaterialID == nil || *item.MaterialID <= 0 || item.RequiredQuantity <= 0 {
				continue
			}
			var st stockQty
			tx.Table("t_material_stock").
				Where("warehouse_id = ? AND material_id = ?", requisition.WarehouseID, *item.MaterialID).
				Select("quantity, available_quantity").Scan(&st)
			available := st.AvailableQuantity

			if available >= item.RequiredQuantity {
				// 已补足：标记充足，缺料池对应行结案
				item.StockSufficient = "1"
				item.ShortageQuantity = 0
				item.CurrentStock = available - item.RequiredQuantity
				if err := tx.Model(&RequisitionShortageRow{}).
					Where("requisition_id = ? AND material_id = ? AND status IN ('0','1')", id, *item.MaterialID).
					Updates(map[string]interface{}{
						"status": "2", "resolved_quantity": gorm.Expr("shortage_quantity"),
						"shortage_quantity": 0, "current_stock": available, "update_time": now,
					}).Error; err != nil {
					return err
				}
			} else {
				// 仍缺料：更新缺口
				shortageCount++
				item.StockSufficient = "0"
				item.ShortageQuantity = item.RequiredQuantity - available
				item.CurrentStock = available
				if err := tx.Model(&RequisitionShortageRow{}).
					Where("requisition_id = ? AND material_id = ? AND status IN ('0','1')", id, *item.MaterialID).
					Updates(map[string]interface{}{
						"shortage_quantity": item.ShortageQuantity, "current_stock": available, "update_time": now,
					}).Error; err != nil {
					return err
				}
			}
			if err := tx.Save(item).Error; err != nil {
				return err
			}
		}

		// 主表状态：全部充足 → 恢复可领（1）；仍缺料 → 保持 5 并更新待料数
		updates := map[string]interface{}{"update_time": now}
		if shortageCount == 0 {
			updates["status"] = "1"
			updates["pending_material_count"] = 0
		} else {
			updates["pending_material_count"] = shortageCount
		}
		return tx.Model(&RequisitionRow{}).Where("id = ?", id).Updates(updates).Error
	})
	if err != nil {
		response.Error(c, 500, "重新校验失败: "+err.Error())
		return
	}

	msg := "提料单库存已重新校验"
	finalStatus := "5"
	if shortageCount == 0 {
		msg += "，全部物料已补足，可前往仓库领料"
		finalStatus = "1"
	} else {
		msg += "，仍有 " + strconv.Itoa(shortageCount) + " 项缺料待补货"
	}
	response.SuccessMsg(c, msg, gin.H{
		"requisitionId": id,
		"requisitionNo": requisition.RequisitionNo,
		"status":        finalStatus,
		"shortageCount": shortageCount,
	})
}

// autoGenPurchaseDraft 缺料自动生成采购申请草稿（status=0 待采购员处理），并回写缺料池绑定
func (h *RequisitionHandler) autoGenPurchaseDraft(tx *gorm.DB, req RequisitionRow, shortages []RequisitionShortageRow, uname string, now time.Time, tid int64) (int64, error) {
	requestNo := "PR-" + now.Format("20060102") + "-" + h.seqNo(tx, "t_purchase_request", "request_no", "PR-"+now.Format("20060102")+"-")
	var pid, wid int64
	if req.ProductionOrderID != nil {
		pid = *req.ProductionOrderID
	}
	if req.WarehouseID != nil {
		wid = *req.WarehouseID
	}
	request := pm.PurchaseRequest{
		TenantID:          tid,
		RequestNo:         requestNo,
		BomNo:             req.BomNo,
		ProductionOrderID: &pid,
		ProductionOrderNo: req.ProductionOrderNo,
		WarehouseID:       &wid,
		RequestType:       "1",
		ApplicantID:       req.ApplicantID,
		ApplicantName:     req.ApplicantName,
		ApplicationDate:   &now,
		Priority:          "2",
		Status:            "0",
		TotalItems:        len(shortages),
		CreateTime:        now,
		UpdateTime:        now,
	}
	if err := tx.Create(&request).Error; err != nil {
		return 0, err
	}
	var totalQty float64
	// 记录 缺料行ID -> 申请明细ID 的绑定关系
	binds := make(map[int64]int64, len(shortages))
	for _, s := range shortages {
		totalQty += s.ShortageQuantity
		detail := map[string]interface{}{
			"request_id":        request.ID,
			"request_no":        requestNo,
			"material_id":       s.MaterialID,
			"material_name":     s.MaterialName,
			"specification":     s.Specification,
			"length":            s.Length,
			"material_type":     s.MaterialType,
			"unit":              s.Unit,
			"required_quantity": s.ShortageQuantity,
			"current_stock":     s.CurrentStock,
			"shortage_quantity": s.ShortageQuantity,
			"unit_weight":       s.UnitWeight,
			"total_weight":      s.TotalWeight,
			"status":            "0",
			"remark":            "提料单自动生成-草稿待审核",
			"sort_order":        s.ID,
		}
		if err := tx.Table("t_purchase_request_detail").Create(detail).Error; err != nil {
			return 0, err
		}
		var did int64
		tx.Table("t_purchase_request_detail").Where("request_id = ?", request.ID).
			Order("id DESC").Limit(1).Pluck("id", &did)
		binds[s.ID] = did
	}
	if err := tx.Model(&pm.PurchaseRequest{}).Where("id = ?", request.ID).Updates(map[string]interface{}{
		"total_quantity": totalQty,
		"create_by":      uname,
		"update_by":      uname,
		"remark":         "提料单[" + req.RequisitionNo + "]一键提料自动生成草稿",
		"del_flag":       "0",
	}).Error; err != nil {
		return 0, err
	}
	// 回写缺料池绑定
	for _, s := range shortages {
		if err := tx.Model(&RequisitionShortageRow{}).Where("id = ?", s.ID).
			Updates(map[string]interface{}{
				"status": "1", "purchase_request_id": request.ID,
				"purchase_request_detail_id": binds[s.ID],
				"update_time":                now,
			}).Error; err != nil {
			return 0, err
		}
	}
	return request.ID, nil
}

// genRequisitionNo 提料单号 MR-YYYYMMDD-序号
func (h *RequisitionHandler) genRequisitionNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "MR-" + dateStr + "-"
	return prefix + h.seqNo(h.db, "t_material_requisition", "requisition_no", prefix)
}

// seqNo 通用日序号生成：按前缀查最大序号 +1（跨表可用）
func (h *RequisitionHandler) seqNo(db *gorm.DB, table, field, prefix string) string {
	var max string
	db.Table(table).Where(field+" LIKE ?", prefix+"%").Select("MAX(" + field + ")").Scan(&max)
	maxSeq := 0
	if max != "" {
		if idx := strings.LastIndex(max, "-"); idx >= 0 {
			if n, err := strconv.Atoi(max[idx+1:]); err == nil {
				maxSeq = n
			}
		}
	}
	return strconv.Itoa(maxSeq + 1)
}
