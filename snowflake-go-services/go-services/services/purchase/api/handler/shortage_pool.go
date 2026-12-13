package handler

import (
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	pur "github.com/snowflake/erp/services/purchase/model"
	"gorm.io/gorm"
)

// ShortageRow 缺料池行（t_material_requisition_shortage，Go 侧仅查询，不建模型）
type ShortageRow struct {
	ID                   int64      `gorm:"column:id" json:"id"`
	TenantID             int64      `gorm:"column:tenant_id" json:"tenantId"`
	RequisitionID        int64      `gorm:"column:requisition_id" json:"requisitionId"`
	RequisitionNo        string     `gorm:"column:requisition_no" json:"requisitionNo"`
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
	Status               string     `gorm:"column:status" json:"status"` // 0待采购 1采购中 2已解决 3已挂起
	PurchaseRequestID    *int64     `gorm:"column:purchase_request_id" json:"purchaseRequestId"`
	HoldReason           string     `gorm:"column:hold_reason" json:"holdReason"`
	CreateTime           *time.Time `gorm:"column:create_time" json:"createTime"`
}

func (ShortageRow) TableName() string { return "t_material_requisition_shortage" }

// RegisterShortageRoutes 缺料池路由（采购端缺料待办闭环）
func (h *PurchaseHandler) RegisterShortageRoutes(rg *gin.RouterGroup) {
	rg.GET("/shortagePool/list", h.ListShortagePool)
	rg.GET("/shortagePool/summary", h.ShortagePoolSummary)
	rg.POST("/shortagePool/merge", h.MergeShortagePool)
}

// ListShortagePool 缺料池分页列表（status: 0待采购 1采购中 2已解决 3已挂起）
func (h *PurchaseHandler) ListShortagePool(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	if page < 1 {
		page = 1
	}
	if size < 1 {
		size = 10
	}
	status := c.Query("status")
	materialName := c.Query("materialName")
	specification := c.Query("specification")

	query := h.db.Model(&ShortageRow{}).
		Joins("JOIN t_material_requisition r ON r.id = t_material_requisition_shortage.requisition_id").
		Where("t_material_requisition_shortage.del_flag = 0")
	// 租户隔离：明细表无 tenant_id，经领料单主表归属（S 按 query tenantId，其他用户强制请求租户）
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("r.tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("t_material_requisition_shortage.status = ?", status)
	}
	if materialName != "" {
		query = query.Where("t_material_requisition_shortage.material_name LIKE ?", "%"+materialName+"%")
	}
	if specification != "" {
		query = query.Where("t_material_requisition_shortage.specification LIKE ?", "%"+specification+"%")
	}

	var total int64
	query.Count(&total)
	var rows []ShortageRow
	query.Select("t_material_requisition_shortage.*, r.tenant_id").
		Order("t_material_requisition_shortage.id DESC").Offset((page - 1) * size).Limit(size).Find(&rows)
	response.SuccessPage(c, rows, total, page, size)
}

// ShortagePoolSummary 缺料池概览统计
func (h *PurchaseHandler) ShortagePoolSummary(c *gin.Context) {
	var all []ShortageRow
	q := h.db.Model(&ShortageRow{}).
		Joins("JOIN t_material_requisition r ON r.id = t_material_requisition_shortage.requisition_id").
		Where("t_material_requisition_shortage.del_flag = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("r.tenant_id = ?", tid)
	}
	if err := q.Select("t_material_requisition_shortage.*, r.tenant_id").Find(&all).Error; err != nil {
		response.ServerError(c, "查询缺料概览失败")
		return
	}
	var pending, inPurchase, resolved, held int64
	var pendingQty float64
	for _, s := range all {
		switch s.Status {
		case "0":
			pending++
			pendingQty += math.Max(0, s.ShortageQuantity-s.ResolvedQuantity)
		case "1":
			inPurchase++
		case "2":
			resolved++
		case "3":
			held++
		}
	}
	response.Success(c, gin.H{
		"pending": pending, "inPurchase": inPurchase,
		"resolved": resolved, "held": held, "total": len(all),
		"pendingQuantity": pendingQty,
	})
}

// shortageBomKey 缺料行归属 BOM 的分组键：优先 BOM 号，没有则回落生产订单。
func shortageBomKey(s ShortageRow) string {
	if s.BomNo != "" {
		return "bom:" + s.BomNo
	}
	if s.ProductionOrderID != nil && *s.ProductionOrderID > 0 {
		return "order:" + strconv.FormatInt(*s.ProductionOrderID, 10)
	}
	return ""
}

// bomAmountsByShortage 按缺料行所属 BOM 取清单金额（t_bom_list.total_amount），
// 每张 BOM 只查一次；无 BOM 号时取该生产订单的生效份 BOM。
func (h *PurchaseHandler) bomAmountsByShortage(shortages []ShortageRow) map[string]float64 {
	out := make(map[string]float64, len(shortages))
	for _, s := range shortages {
		key := shortageBomKey(s)
		if key == "" {
			continue
		}
		if _, ok := out[key]; ok {
			continue
		}
		var amount float64
		if strings.HasPrefix(key, "bom:") {
			h.db.Table("t_bom_list").Select("COALESCE(total_amount, 0)").
				Where("bom_no = ? AND del_flag = '0'", strings.TrimPrefix(key, "bom:")).
				Order("id DESC").Limit(1).Scan(&amount)
		} else {
			h.db.Table("t_bom_list").Select("COALESCE(total_amount, 0)").
				Where("production_order_id = ? AND status = '2' AND del_flag = '0'", strings.TrimPrefix(key, "order:")).
				Order("id DESC").Limit(1).Scan(&amount)
		}
		out[key] = amount
	}
	return out
}

// MergeShortagePool 合并缺料生成采购申请单（一条缺料=一行明细，保留可追溯性）
// 入参：{ "ids": [1,2,3], "warehouseId": 10(可选), "remark": "备注(可选)" }
func (h *PurchaseHandler) MergeShortagePool(c *gin.Context) {
	var req struct {
		IDs         []int64 `json:"ids"`
		WarehouseID *int64  `json:"warehouseId"`
		Remark      string  `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || len(req.IDs) == 0 {
		response.BadRequest(c, "请至少选择一条缺料记录")
		return
	}

	var shortages []ShortageRow
	q := h.db.Model(&ShortageRow{}).
		Select("t_material_requisition_shortage.*, r.tenant_id AS tenant_id").
		Joins("JOIN t_material_requisition r ON r.id = t_material_requisition_shortage.requisition_id").
		Where("t_material_requisition_shortage.del_flag = 0 AND t_material_requisition_shortage.status IN ? AND t_material_requisition_shortage.id IN ?", []string{"0", "3"}, req.IDs)
	// 租户隔离：仅能合并本租户缺料
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("r.tenant_id = ?", tid)
	}
	if err := q.Find(&shortages).Error; err != nil {
		response.ServerError(c, "查询缺料记录失败")
		return
	}
	if len(shortages) == 0 {
		response.Error(c, 500, "所选记录不存在或状态不可合并（需为待采购或已挂起）")
		return
	}

	// 仓库一致性：未指定 warehouseId 时全部必须同仓库
	warehouseID := req.WarehouseID
	if warehouseID == nil {
		var first *int64
		same := true
		for _, s := range shortages {
			if s.WarehouseID == nil {
				continue
			}
			if first == nil {
				first = s.WarehouseID
			} else if *first != *s.WarehouseID {
				same = false
				break
			}
		}
		if first == nil {
			response.Error(c, 500, "缺料记录缺少仓库信息，请手动指定目标入库仓库")
			return
		}
		if !same {
			response.Error(c, 500, "所选缺料记录来自不同仓库，请手动指定目标入库仓库")
			return
		}
		warehouseID = first
	}

	uid, uname := currentUser(c)
	now := time.Now()
	requestNo := "PR-" + now.Format("20060102") + "-" + padNum(nowCount(h.db, "t_purchase_request", "PR-")+1)

	remark := req.Remark
	if remark == "" {
		remark = "缺料池合并建单，来源缺料记录数：" + strconv.Itoa(len(shortages))
	}

	// 租户跟随领料单：缺料池本身不存租户，超管 PC 建单时 BodyTenantID 会落到默认租户 1，
	// 真实租户（如 4）的采购申请列表里就再也看不到这张单，采购链路断在这里。
	mergeTID := shortages[0].TenantID
	for _, s := range shortages[1:] {
		if s.TenantID != mergeTID {
			response.Error(c, 500, "所选缺料记录属于不同租户，请分开合并")
			return
		}
	}
	if !tenant.TenantAccessible(c, mergeTID) {
		response.Forbidden(c, "无权合并该租户的缺料记录")
		return
	}
	if mergeTID <= 0 {
		mergeTID = tenant.BodyTenantID(c, 0)
	}

	head := shortages[0]
	request := pur.PurchaseRequest{
		TenantID:          mergeTID,
		RequestNo:         requestNo,
		BomNo:             head.BomNo,
		ProductionOrderID: head.ProductionOrderID,
		ProductionOrderNo: head.ProductionOrderNo,
		WarehouseID:       warehouseID,
		RequestType:       "1",
		ApplicantID:       &uid,
		ApplicantName:     uname,
		ApplicationDate:   &now,
		Priority:          "2",
		Status:            "0",
		Remark:            remark,
		CreateBy:          uname,
		CreateTime:        now,
		UpdateBy:          uname,
		UpdateTime:        now,
		DelFlag:           "0",
	}

	items := make([]pur.PurchaseRequestItem, 0, len(shortages))
	var totalQty, totalAmount float64
	// 金额口径：预估金额跟随缺料行所属 BOM 的清单金额（t_bom_list.total_amount），
	// 按同一 BOM 内的缺口数量占比分摊；明细合计等于主单「预估金额」。
	bomAmounts := h.bomAmountsByShortage(shortages)
	groupQty := map[string]float64{}
	lastIndex := map[string]int{}
	outstandingQty := make([]float64, len(shortages))
	for i, s := range shortages {
		outstanding := math.Max(0, s.ShortageQuantity-s.ResolvedQuantity)
		if outstanding <= 0 {
			outstanding = s.ShortageQuantity
		}
		outstandingQty[i] = outstanding
		key := shortageBomKey(s)
		groupQty[key] += outstanding
		lastIndex[key] = i
	}
	usedAmount := map[string]float64{}
	for i, s := range shortages {
		outstanding := outstandingQty[i]
		key := shortageBomKey(s)
		amount := 0.0
		if bomAmount := bomAmounts[key]; bomAmount > 0 && groupQty[key] > 0 {
			if lastIndex[key] == i {
				amount = math.Round((bomAmount-usedAmount[key])*100) / 100
				if amount < 0 {
					amount = 0
				}
			} else {
				amount = math.Round(bomAmount*outstanding/groupQty[key]*100) / 100
				usedAmount[key] += amount
			}
		}
		unitPrice := 0.0
		if outstanding > 0 {
			unitPrice = math.Round(amount/outstanding*100) / 100
		}
		totalQty += outstanding
		totalAmount += amount
		// 单重兜底：unit_weight 缺失时按 缺口总重 ÷ 缺口数量 推导
		unitWeight := s.UnitWeight
		if unitWeight <= 0 && s.TotalWeight > 0 && s.ShortageQuantity > 0 {
			unitWeight = s.TotalWeight / s.ShortageQuantity
		}
		items = append(items, pur.PurchaseRequestItem{
			RequestNo:        requestNo,
			MaterialID:       s.MaterialID,
			MaterialName:     s.MaterialName,
			Specification:    s.Specification,
			Length:           s.Length,
			MaterialType:     s.MaterialType,
			Unit:             s.Unit,
			RequiredQuantity: outstanding,
			CurrentStock:     s.CurrentStock,
			ShortageQuantity: outstanding,
			UnitWeight:       unitWeight,
			TotalWeight:      math.Round(unitWeight*outstanding*10000) / 10000,
			EstimatedPrice:   unitPrice,
			EstimatedAmount:  amount,
			Status:           "0",
			SortOrder:        i + 1,
		})
	}
	request.TotalItems = len(items)
	request.TotalQuantity = totalQty
	request.EstimatedAmount = totalAmount

	var boundCount int64
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&request).Error; err != nil {
			return err
		}
		for i := range items {
			items[i].RequestID = request.ID
		}
		if err := tx.Create(&items).Error; err != nil {
			return err
		}
		// 回写缺料池：状态置为采购中并绑定申请单
		for i, s := range shortages {
			res := tx.Model(&ShortageRow{}).Where("id = ? AND del_flag = 0", s.ID).
				Updates(map[string]interface{}{
					"status":                     "1",
					"purchase_request_id":        request.ID,
					"purchase_request_detail_id": items[i].ID,
					"update_time":                now,
				})
			if res.Error != nil {
				return res.Error
			}
			boundCount += res.RowsAffected
		}
		return nil
	})
	if err != nil {
		response.Error(c, 500, "合并建单失败: "+err.Error())
		return
	}

	response.SuccessMsg(c, "合并建单成功", gin.H{
		"purchaseRequestId": request.ID,
		"requestNo":         requestNo,
		"shortageCount":     len(shortages),
		"boundCount":        boundCount,
	})
}
