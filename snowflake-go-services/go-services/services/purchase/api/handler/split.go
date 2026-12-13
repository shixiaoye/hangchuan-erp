package handler

import (
	"fmt"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	pur "github.com/snowflake/erp/services/purchase/model"
	"gorm.io/gorm"
)

// MaterialSupplierRow 物料-供应商关系（t_material_supplier）
type MaterialSupplierRow struct {
	ID                 int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	MaterialID         int64      `gorm:"column:material_id" json:"materialId"`
	MaterialCode       string     `gorm:"column:material_code" json:"materialCode"`
	MaterialName       string     `gorm:"column:material_name" json:"materialName"`
	SupplierID         int64      `gorm:"column:supplier_id" json:"supplierId"`
	SupplierName       string     `gorm:"column:supplier_name" json:"supplierName"`
	PurchasePrice      float64    `gorm:"column:purchase_price" json:"purchasePrice"`
	MinPurchaseQty     float64    `gorm:"column:min_purchase_qty" json:"minPurchaseQty"`
	PriceUnit          string     `gorm:"column:price_unit" json:"priceUnit"`
	LeadTime           int        `gorm:"column:lead_time" json:"leadTime"`
	IsPreferred        string     `gorm:"column:is_preferred" json:"isPreferred"`
	PriorityLevel      int        `gorm:"column:priority_level" json:"priorityLevel"`
	ComprehensiveScore float64    `gorm:"column:comprehensive_score" json:"comprehensiveScore"`
	LastPurchaseDate   *time.Time `gorm:"column:last_purchase_date" json:"lastPurchaseDate"`
	Status             string     `gorm:"column:status" json:"status"`
	DelFlag            string     `gorm:"column:del_flag" json:"delFlag"`
	Remark             string     `gorm:"column:remark" json:"remark"`
	CreateBy           string     `gorm:"column:create_by" json:"createBy"`
	CreateTime         time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy           string     `gorm:"column:update_by" json:"updateBy"`
	UpdateTime         time.Time  `gorm:"column:update_time" json:"updateTime"`
}

func (MaterialSupplierRow) TableName() string { return "t_material_supplier" }

// SplitItem 拆分明细（一条申请明细）
type SplitItem struct {
	ItemID           int64   `json:"itemId"`
	MaterialID       int64   `json:"materialId"`
	MaterialCode     string  `json:"materialCode"`
	MaterialName     string  `json:"materialName"`
	Specification    string  `json:"specification"`
	Unit             string  `json:"unit"`
	RequiredQuantity float64 `json:"requiredQuantity"`
	UnitWeight       float64 `json:"unitWeight"`  // 单重(kg)
	TotalWeight      float64 `json:"totalWeight"` // 总重(kg)
	UnitPrice        float64 `json:"unitPrice"`
	Amount           float64 `json:"amount"`
	LeadTime         int     `json:"leadTime"`
}

// SplitGroup 拆单分组（一个供应商一张订单）
type SplitGroup struct {
	SupplierID   int64       `json:"supplierId"`
	SupplierName string      `json:"supplierName"`
	Items        []SplitItem `json:"items"`
	ItemCount    int         `json:"itemCount"`
	TotalQty     float64     `json:"totalQty"`
	TotalAmount  float64     `json:"totalAmount"`
	LeadTime     int         `json:"leadTime"`
}

// RegisterSplitRoutes 拆单路由（缺料→申请→自动拆单→订单下发供应商）
func (h *PurchaseHandler) RegisterSplitRoutes(rg *gin.RouterGroup) {
	rg.GET("/requests/:id/splitPreview", h.SplitPreviewRequest)
	rg.POST("/requests/:id/split", h.SplitRequest)
	rg.POST("/requests/:id/splitManual", h.SplitRequestManual)
}

// loadRequestItems 加载采购申请与明细
func (h *PurchaseHandler) loadRequestItems(id int64) (*pur.PurchaseRequest, []pur.PurchaseRequestItem, error) {
	var req pur.PurchaseRequest
	if err := h.db.Where("del_flag = 0").First(&req, id).Error; err != nil {
		return nil, nil, fmt.Errorf("采购申请不存在")
	}
	var items []pur.PurchaseRequestItem
	if err := h.db.Where("request_id = ?", id).Order("sort_order ASC, id ASC").Find(&items).Error; err != nil {
		return nil, nil, fmt.Errorf("查询申请明细失败")
	}
	return &req, items, nil
}

// preferredSupplier 物料的首选供应商：is_preferred=1 优先，无首选则取优先级最高/评分最高的启用供应商
func (h *PurchaseHandler) preferredSupplier(materialID *int64) *MaterialSupplierRow {
	if materialID == nil || *materialID <= 0 {
		return nil
	}
	var ms MaterialSupplierRow
	if err := h.db.Where("material_id = ? AND is_preferred = '1' AND status = '0' AND del_flag = '0'", *materialID).First(&ms).Error; err == nil {
		return &ms
	}
	if err := h.db.Where("material_id = ? AND status = '0' AND del_flag = '0'", *materialID).
		Order("priority_level ASC, comprehensive_score DESC, last_purchase_date DESC, id ASC").First(&ms).Error; err == nil {
		return &ms
	}
	return nil
}

// groupByPreferredSupplier 按首选供应商分组申请明细（无供应商配置的进入待分配）
func (h *PurchaseHandler) groupByPreferredSupplier(items []pur.PurchaseRequestItem) ([]SplitGroup, []SplitItem) {
	groups := make([]SplitGroup, 0)
	unassigned := make([]SplitItem, 0)
	for _, it := range items {
		ms := h.preferredSupplier(it.MaterialID)
		if ms == nil {
			unassigned = append(unassigned, SplitItem{
				ItemID: it.ID, MaterialID: derefID(it.MaterialID), MaterialCode: it.MaterialCode,
				MaterialName: it.MaterialName, Specification: it.Specification, Unit: it.Unit,
				RequiredQuantity: it.RequiredQuantity, UnitWeight: it.UnitWeight, TotalWeight: it.TotalWeight,
				UnitPrice: it.EstimatedPrice,
				Amount:    it.EstimatedPrice * it.RequiredQuantity,
			})
			continue
		}
		price := ms.PurchasePrice
		if price <= 0 {
			price = it.EstimatedPrice
		}
		amount := price * it.RequiredQuantity
		idx := -1
		for i := range groups {
			if groups[i].SupplierID == ms.SupplierID {
				idx = i
				break
			}
		}
		if idx == -1 {
			groups = append(groups, SplitGroup{SupplierID: ms.SupplierID, SupplierName: ms.SupplierName})
			idx = len(groups) - 1
		}
		if ms.LeadTime > groups[idx].LeadTime {
			groups[idx].LeadTime = ms.LeadTime
		}
		groups[idx].Items = append(groups[idx].Items, SplitItem{
			ItemID: it.ID, MaterialID: derefID(it.MaterialID), MaterialCode: it.MaterialCode,
			MaterialName: it.MaterialName, Specification: it.Specification, Unit: it.Unit,
			RequiredQuantity: it.RequiredQuantity, UnitWeight: it.UnitWeight, TotalWeight: it.TotalWeight,
			UnitPrice: price, Amount: amount, LeadTime: ms.LeadTime,
		})
		groups[idx].TotalQty += it.RequiredQuantity
		groups[idx].TotalAmount += amount
	}
	for i := range groups {
		groups[i].ItemCount = len(groups[i].Items)
	}
	return groups, unassigned
}

func derefID(id *int64) int64 {
	if id == nil {
		return 0
	}
	return *id
}

// SplitPreviewRequest 拆单预览：按首选供应商展示"将生成 N 张订单"
func (h *PurchaseHandler) SplitPreviewRequest(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	req, items, err := h.loadRequestItems(id)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	if !tenant.TenantAccessible(c, req.TenantID) {
		response.Forbidden(c, "无权操作该采购申请")
		return
	}
	if req.Status != "1" {
		response.Error(c, 500, "仅「已审核」状态的申请可拆单")
		return
	}
	groups, unassigned := h.groupByPreferredSupplier(items)
	response.Success(c, gin.H{
		"requestId": req.ID, "requestNo": req.RequestNo,
		"groups": groups, "unassigned": unassigned,
		"groupCount": len(groups), "unassignedCount": len(unassigned), "totalItems": len(items),
	})
}

// SplitRequest 执行自动拆单：按首选供应商分组生成采购订单（状态直接置已审核，供应商端立即可见）
func (h *PurchaseHandler) SplitRequest(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	req, items, err := h.loadRequestItems(id)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	if !tenant.TenantAccessible(c, req.TenantID) {
		response.Forbidden(c, "无权操作该采购申请")
		return
	}
	if req.Status != "1" {
		response.Error(c, 500, "仅「已审核」状态的申请可拆单")
		return
	}
	groups, _ := h.groupByPreferredSupplier(items)
	if len(groups) == 0 {
		response.Error(c, 500, "没有可拆分的物料（请先为物料配置供应商关系）")
		return
	}

	uid, uname := currentUser(c)
	now := time.Now()
	orderNos := make([]string, 0, len(groups))

	err = h.db.Transaction(func(tx *gorm.DB) error {
		for _, g := range groups {
			orderNo := "PO-" + now.Format("20060102") + "-" + padNum(nowCount(h.db, "t_purchase_order", "PO-")+int64(len(orderNos))+1)
			order := pur.PurchaseOrder{
				OrderNo: orderNo, PurchaseRequestID: &id,
				TenantID:   req.TenantID,
				SupplierID: g.SupplierID, SupplierName: g.SupplierName,
				OrderDate: &now, TotalAmount: g.TotalAmount,
				Status:     "1", // 申请已审批，订单直接置为已审核并下发供应商
				ReviewerID: &uid, ReviewerName: uname, ReviewTime: &now,
				CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
				DelFlag: "0", Remark: "由采购申请 " + req.RequestNo + " 自动拆单生成",
			}
			if g.LeadTime > 0 {
				exp := now.AddDate(0, 0, g.LeadTime)
				order.ExpectedDeliveryDate = &exp
			}
			if err := tx.Create(&order).Error; err != nil {
				return err
			}
			orderItems := make([]pur.PurchaseOrderItem, 0, len(g.Items))
			for _, it := range g.Items {
				orderItems = append(orderItems, pur.PurchaseOrderItem{
					OrderID: order.ID, MaterialID: it.MaterialID,
					MaterialName: it.MaterialName, Specification: it.Specification,
					Unit: it.Unit, OrderQuantity: it.RequiredQuantity,
					UnitWeight: it.UnitWeight, TotalWeight: it.TotalWeight,
					UnitPrice: it.UnitPrice, Amount: it.Amount, DeliveryStatus: "0",
					CreateTime: now, UpdateTime: now,
					PendingQuantity: it.RequiredQuantity, // 待发数量初始=拆单数量，发货时逐步扣减
				})
			}
			if err := tx.Create(&orderItems).Error; err != nil {
				return err
			}
			tx.Create(&pur.PurchaseOrderLog{
				OrderID: order.ID, OrderNo: order.OrderNo,
				OperationType: "SPLIT", OperationContent: "由采购申请 " + req.RequestNo + " 自动拆单生成（首选供应商自动分配）",
				OldStatus: "-", NewStatus: "1", OperatorID: &uid, OperatorName: uname, OperationTime: now,
			})
			// 申请明细回写：已转单
			for _, it := range g.Items {
				tx.Model(&pur.PurchaseRequestItem{}).Where("id = ? AND status <> '1'", it.ItemID).Updates(map[string]interface{}{
					"status": "1", "purchase_quantity": it.RequiredQuantity,
					"actual_price": it.UnitPrice, "actual_amount": it.Amount,
					"suggested_supplier": g.SupplierName,
				})
			}
			orderNos = append(orderNos, orderNo)
		}
		// 全部明细转单则申请置已转单，否则保持已审核（剩余待人工分配）
		var remain int64
		tx.Model(&pur.PurchaseRequestItem{}).Where("request_id = ? AND status <> '1'", id).Count(&remain)
		newStatus := "3"
		if remain > 0 {
			newStatus = "1"
		}
		tx.Model(&pur.PurchaseRequest{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": newStatus, "update_by": uname, "update_time": now,
		})
		tx.Exec("INSERT INTO t_purchase_request_log (request_id, request_no, old_status, new_status, operator_id, operator_name, operation_time, operation_remark) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
			id, req.RequestNo, req.Status, newStatus, uid, uname, now,
			"自动拆单生成 "+strconv.Itoa(len(groups))+" 张采购订单")
		return nil
	})
	if err != nil {
		response.Error(c, 500, "拆单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "拆单成功，订单已自动下发供应商", gin.H{
		"requestId": id, "requestNo": req.RequestNo,
		"orders": orderNos, "orderCount": len(groups),
	})
}

// SplitRequestManual 人工指定供应商拆单（处理无首选供应商的明细）
// 入参：{"assignments":[{"supplierId":1001,"itemIds":[1,2]}]}
func (h *PurchaseHandler) SplitRequestManual(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Assignments []struct {
			SupplierID int64   `json:"supplierId"`
			ItemIDs    []int64 `json:"itemIds"`
		} `json:"assignments"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || len(req.Assignments) == 0 {
		response.BadRequest(c, "请提供分配方案")
		return
	}
	request, _, err := h.loadRequestItems(id)
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	if !tenant.TenantAccessible(c, request.TenantID) {
		response.Forbidden(c, "无权操作该采购申请")
		return
	}
	uid, uname := currentUser(c)
	now := time.Now()
	orderNos := make([]string, 0)

	err = h.db.Transaction(func(tx *gorm.DB) error {
		for _, as := range req.Assignments {
			if as.SupplierID <= 0 || len(as.ItemIDs) == 0 {
				continue
			}
			var supplier pur.Supplier
			if err := tx.Where("id = ? AND del_flag = '0'", as.SupplierID).First(&supplier).Error; err != nil {
				return fmt.Errorf("供应商不存在或已停用: %d", as.SupplierID)
			}
			if !tenant.TenantAccessible(c, supplier.TenantID) {
				return fmt.Errorf("供应商不存在或已停用: %d", as.SupplierID)
			}
			var items []pur.PurchaseRequestItem
			if err := tx.Where("id IN ? AND request_id = ? AND status <> '1'", as.ItemIDs, id).Find(&items).Error; err != nil {
				return err
			}
			if len(items) == 0 {
				continue
			}
			orderNo := "PO-" + now.Format("20060102") + "-" + padNum(nowCount(h.db, "t_purchase_order", "PO-")+int64(len(orderNos))+1)
			orderItems := make([]pur.PurchaseOrderItem, 0, len(items))
			var total float64
			leadTime := 0
			for _, it := range items {
				price := it.EstimatedPrice
				var ms MaterialSupplierRow
				if err := tx.Where("material_id = ? AND supplier_id = ? AND del_flag = '0'", it.MaterialID, as.SupplierID).First(&ms).Error; err == nil {
					if ms.PurchasePrice > 0 {
						price = ms.PurchasePrice
					}
					if ms.LeadTime > leadTime {
						leadTime = ms.LeadTime
					}
				}
				amount := price * it.RequiredQuantity
				total += amount
				orderItems = append(orderItems, pur.PurchaseOrderItem{
					OrderID: 0, MaterialID: derefID(it.MaterialID),
					MaterialName: it.MaterialName, Specification: it.Specification,
					Unit: it.Unit, OrderQuantity: it.RequiredQuantity,
					UnitWeight: it.UnitWeight, TotalWeight: it.TotalWeight,
					UnitPrice: price, Amount: amount, DeliveryStatus: "0",
					CreateTime: now, UpdateTime: now,
					PendingQuantity: it.RequiredQuantity, // 待发数量初始=拆单数量，发货时逐步扣减
				})
				tx.Model(&pur.PurchaseRequestItem{}).Where("id = ?", it.ID).Updates(map[string]interface{}{
					"status": "1", "purchase_quantity": it.RequiredQuantity,
					"actual_price": price, "actual_amount": amount,
					"suggested_supplier": supplier.SupplierName,
				})
				// 拆单记忆：人工指定过的物料-供应商组合自动写入映射，下次拆单自动分配
				// 无映射则新建（低优先级不抢手工维护的首选关系）；已有则刷新最近采购时间增强排序
				if it.MaterialID != nil && *it.MaterialID > 0 {
					if ms.ID > 0 {
						tx.Model(&MaterialSupplierRow{}).Where("id = ?", ms.ID).Update("last_purchase_date", now)
					} else {
						var mat struct {
							MaterialCode string `gorm:"column:material_code"`
						}
						tx.Table("t_material").Where("id = ?", *it.MaterialID).Scan(&mat)
						mem := MaterialSupplierRow{
							MaterialID: *it.MaterialID, MaterialCode: mat.MaterialCode, MaterialName: it.MaterialName,
							SupplierID: as.SupplierID, SupplierName: supplier.SupplierName,
							PurchasePrice: price, LeadTime: leadTime, IsPreferred: "0", PriorityLevel: 5,
							Status: "0", DelFlag: "0", Remark: "拆单人工分配自动记忆",
							CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
							LastPurchaseDate: &now,
						}
						if err := tx.Create(&mem).Error; err != nil {
							return err
						}
					}
				}
			}
			order := pur.PurchaseOrder{
				OrderNo: orderNo, PurchaseRequestID: &id,
				TenantID:   request.TenantID,
				SupplierID: supplier.ID, SupplierName: supplier.SupplierName,
				OrderDate: &now, TotalAmount: total,
				Status:     "1",
				ReviewerID: &uid, ReviewerName: uname, ReviewTime: &now,
				CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
				DelFlag: "0", Remark: "由采购申请 " + request.RequestNo + " 人工指定供应商生成",
			}
			if leadTime > 0 {
				exp := now.AddDate(0, 0, leadTime)
				order.ExpectedDeliveryDate = &exp
			}
			if err := tx.Create(&order).Error; err != nil {
				return err
			}
			for i := range orderItems {
				orderItems[i].OrderID = order.ID
			}
			if err := tx.Create(&orderItems).Error; err != nil {
				return err
			}
			tx.Create(&pur.PurchaseOrderLog{
				OrderID: order.ID, OrderNo: order.OrderNo,
				OperationType: "SPLIT", OperationContent: "由采购申请 " + request.RequestNo + " 人工指定供应商生成",
				OldStatus: "-", NewStatus: "1", OperatorID: &uid, OperatorName: uname, OperationTime: now,
			})
			orderNos = append(orderNos, orderNo)
		}
		var remain int64
		tx.Model(&pur.PurchaseRequestItem{}).Where("request_id = ? AND status <> '1'", id).Count(&remain)
		newStatus := "1"
		if remain == 0 {
			newStatus = "3"
		}
		tx.Model(&pur.PurchaseRequest{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": newStatus, "update_by": uname, "update_time": now,
		})
		tx.Exec("INSERT INTO t_purchase_request_log (request_id, request_no, old_status, new_status, operator_id, operator_name, operation_time, operation_remark) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
			id, request.RequestNo, request.Status, newStatus, uid, uname, now,
			"人工指定供应商生成 "+strconv.Itoa(len(orderNos))+" 张采购订单")
		return nil
	})
	if err != nil {
		response.Error(c, 500, "拆单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "拆单成功，订单已下发供应商", gin.H{
		"requestId": id, "requestNo": request.RequestNo,
		"orders": orderNos, "orderCount": len(orderNos),
	})
}
