package handler

import (
	"fmt"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

// ========== 领料单（对照 Java material_requisition / wechat materialRequisition） ==========
// 状态机：0待审核 → 1已审核 → 3已领料 → 4已完成；审核可驳回 → 2；0/1状态可取消 → 9

// ListRequisitions 领料单分页列表
func (h *WarehouseHandler) ListRequisitions(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	whID := c.Query("whId")
	status := c.Query("status")
	keyword := c.Query("keyword")

	var total int64
	var list []wh.WhRequisition
	query := h.db.Model(&wh.WhRequisition{}).Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if keyword != "" {
		query = query.Where("requisition_no LIKE ? OR warehouse_name LIKE ? OR applicant_name LIKE ? OR production_order_no LIKE ?",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Count(&total)
	query.Order("create_time DESC").Offset((page - 1) * size).Limit(size).Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

// GetRequisition 领料单详情（含明细，明细带实时库存/是否缺料）
func (h *WarehouseHandler) GetRequisition(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&order).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	var details []wh.WhRequisitionDetail
	h.db.Where("requisition_id = ?", id).Find(&details)
	order.DetailList = details
	response.Success(c, order)
}

// CreateRequisition 创建领料单（明细自动带实时库存与缺料标记）
func (h *WarehouseHandler) CreateRequisition(c *gin.Context) {
	var req wh.WhRequisition
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhID == 0 {
		response.BadRequest(c, "请选择领料仓库")
		return
	}
	if len(req.DetailList) == 0 {
		response.BadRequest(c, "领料明细不能为空")
		return
	}

	// 领料单的租户跟随领料仓库：否则超管代录时 fillDetailStock 按默认租户 1 查库存，
	// 实时库存全显示 0 并误标缺料，确认领料时再按租户扣减也扣不动。
	tid, whName, msg := h.warehouseTenantOf(c, req.WhID)
	if msg != "" {
		response.BadRequest(c, msg)
		return
	}
	req.TenantID = tid
	if req.WhName == "" {
		req.WhName = whName
	}
	now := time.Now()
	req.RequisitionNo = h.generateRequisitionNo()
	req.Status = "0"
	req.CreateTime = now
	h.fillRequisitionSummary(&req)

	// 填充明细实时库存与缺料标记
	h.fillDetailStock(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].RequisitionID = req.ID
			req.DetailList[i].RequisitionNo = req.RequisitionNo
		}
		return tx.Create(&req.DetailList).Error
	})
	if err != nil {
		response.Error(c, 500, "创建领料单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{"id": req.ID, "requisitionNo": req.RequisitionNo})
}

// UpdateRequisition 修改领料单（仅待审核状态）
func (h *WarehouseHandler) UpdateRequisition(c *gin.Context) {
	var req wh.WhRequisition
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.ID == 0 {
		response.BadRequest(c, "缺少领料单ID")
		return
	}
	var exist wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", req.ID).First(&exist).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待审核状态的领料单才能修改")
		return
	}

	now := time.Now()
	req.TenantID = exist.TenantID
	req.RequisitionNo = exist.RequisitionNo
	req.CreateTime = exist.CreateTime
	req.Status = "0"
	req.UpdateTime = &now
	h.fillRequisitionSummary(&req)
	h.fillDetailStock(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhRequisition{}).Where("id = ?", req.ID).
			Omit("requisition_no", "create_time").Save(&req).Error; err != nil {
			return err
		}
		if err := tx.Where("requisition_id = ?", req.ID).Delete(&wh.WhRequisitionDetail{}).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].RequisitionID = req.ID
			req.DetailList[i].RequisitionNo = req.RequisitionNo
		}
		if len(req.DetailList) > 0 {
			return tx.Create(&req.DetailList).Error
		}
		return nil
	})
	if err != nil {
		response.Error(c, 500, "修改领料单失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// DeleteRequisition 删除领料单（逻辑删除）
func (h *WarehouseHandler) DeleteRequisition(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var exist wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	if exist.Status != "0" && exist.Status != "2" && exist.Status != "9" {
		response.Error(c, 500, "只有待审核/已驳回/已取消状态的领料单才能删除")
		return
	}
	now := time.Now()
	if err := h.db.Model(&wh.WhRequisition{}).Where("id = ?", id).
		Updates(map[string]interface{}{"del_flag": "1", "update_time": now}).Error; err != nil {
		response.Error(c, 500, "删除失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ReviewRequisition 审核领料单（0→1通过 / 0→2驳回）
func (h *WarehouseHandler) ReviewRequisition(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Pass     bool   `json:"pass"` // true=通过 false=驳回
		Reviewer string `json:"reviewer"`
		Remark   string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待审核状态的领料单才能审核")
		return
	}

	newStatus := "1"
	if !req.Pass {
		newStatus = "2"
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		updates := map[string]interface{}{
			"status": newStatus, "reviewer_name": req.Reviewer,
			"review_time": now, "update_time": now,
		}
		if req.Remark != "" {
			updates["review_remark"] = req.Remark
		}
		if err := tx.Model(&wh.WhRequisition{}).Where("id = ?", id).Updates(updates).Error; err != nil {
			return err
		}
		operateType := "审核通过"
		if !req.Pass {
			operateType = "审核驳回"
		}
		return tx.Create(&wh.WhRequisitionLog{
			RequisitionID: id, RequisitionNo: exist.RequisitionNo,
			OperateType: operateType, OperateContent: operateType,
			OldStatus: "0", NewStatus: newStatus,
			OperatorName: req.Reviewer, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "审核失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ConfirmPick 确认领料（1→3），校验库存并扣减（对照 Java confirmPick）
func (h *WarehouseHandler) ConfirmPick(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		PickPerson string `json:"pickPerson"`
		Remark     string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	if exist.Status != "1" {
		response.Error(c, 500, "只有审核通过状态的领料单才能领料")
		return
	}

	var details []wh.WhRequisitionDetail
	h.db.Where("requisition_id = ?", id).Find(&details)
	if len(details) == 0 {
		response.Error(c, 500, "领料单没有明细")
		return
	}

	// 校验库存充足（按仓库汇总可用量）
	stockMap := make(map[int64]float64)
	var invs []wh.WhInventory
	invQuery := h.db.Where("warehouse_id = ?", exist.WhID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		invQuery = invQuery.Where("tenant_id = ?", tid)
	}
	invQuery.Find(&invs)
	for _, inv := range invs {
		stockMap[inv.MaterialID] = inv.AvailableQuantity
	}
	for _, d := range details {
		if stockMap[d.MaterialID] < d.RequiredQty {
			response.Error(c, 500, fmt.Sprintf("物料[%s]库存不足，可用: %v，需要: %v", d.MaterialName, stockMap[d.MaterialID], d.RequiredQty))
			return
		}
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		for _, d := range details {
			if d.RequiredQty <= 0 {
				continue
			}
			// 扣减库存（quantity 与 available_quantity 同步扣减）
			if err := tx.Model(&wh.WhInventory{}).Where("material_id = ? AND warehouse_id = ? AND tenant_id = ?", d.MaterialID, exist.WhID, exist.TenantID).
				Updates(map[string]interface{}{
					"quantity":           gorm.Expr("quantity - ?", d.RequiredQty),
					"available_quantity": gorm.Expr("available_quantity - ?", d.RequiredQty),
					"last_outbound_time": now,
					"update_time":        now,
				}).Error; err != nil {
				return err
			}
			// 写实际领料数量与出入库记录
			if err := tx.Model(&wh.WhRequisitionDetail{}).Where("id = ?", d.ID).
				Update("actual_quantity", d.RequiredQty).Error; err != nil {
				return err
			}
			if err := tx.Create(&wh.WhStockRecord{
				RecordNo:     "SR" + now.Format("20060102150405"),
				RecordType:   "2",
				MaterialID:   d.MaterialID,
				MaterialNo:   d.MaterialNo,
				MaterialName: d.MaterialName,
				Spec:         d.Spec,
				Unit:         d.Unit,
				WhID:         exist.WhID,
				WhName:       exist.WhName,
				Quantity:     d.RequiredQty,
				SourceType:   "4",
				SourceNo:     exist.RequisitionNo,
				Operator:     req.PickPerson,
				Remark:       "领料单确认领料",
				CreateTime:   now,
			}).Error; err != nil {
				return err
			}
		}
		if err := tx.Model(&wh.WhRequisition{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "3", "picker_name": req.PickPerson,
			"pick_time": now, "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhRequisitionLog{
			RequisitionID: id, RequisitionNo: exist.RequisitionNo,
			OperateType: "确认领料", OperateContent: "确认领料并扣减库存",
			OldStatus: "1", NewStatus: "3",
			OperatorName: req.PickPerson, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "确认领料失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// CompleteRequisition 完成领料（3→4，对照 Java complete/{id}）
func (h *WarehouseHandler) CompleteRequisition(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var exist wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	if exist.Status != "3" {
		response.Error(c, 500, "只有已领料状态的领料单才能完成")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhRequisition{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "4", "actual_requisition_date": now, "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhRequisitionLog{
			RequisitionID: id, RequisitionNo: exist.RequisitionNo,
			OperateType: "完成领料", OperateContent: "领料完成",
			OldStatus: "3", NewStatus: "4",
			OperatorName: exist.PickPersonName, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "操作失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// CancelRequisition 取消领料单（→9）
func (h *WarehouseHandler) CancelRequisition(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Reason   string `json:"reason"`
		Operator string `json:"operator"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhRequisition
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该领料单")
		return
	}
	if exist.Status == "3" || exist.Status == "4" || exist.Status == "9" {
		response.Error(c, 500, "已领料/已完成/已取消的领料单不能取消")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhRequisition{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "9", "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhRequisitionLog{
			RequisitionID: id, RequisitionNo: exist.RequisitionNo,
			OperateType: "取消领料单", OperateContent: "取消领料单",
			OldStatus: exist.Status, NewStatus: "9",
			OperatorName: req.Operator, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "取消失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// RequisitionLogs 领料单操作日志
func (h *WarehouseHandler) RequisitionLogs(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order wh.WhRequisition
	if err := h.db.Select("tenant_id").First(&order, id).Error; err != nil {
		response.Error(c, 500, "领料单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权查看该领料单")
		return
	}
	var logs []wh.WhRequisitionLog
	h.db.Where("requisition_id = ?", id).Order("operate_time ASC").Find(&logs)
	response.Success(c, logs)
}

// RequisitionStats 领料单统计
func (h *WarehouseHandler) RequisitionStats(c *gin.Context) {
	var total, pendingReview, approved, picked, completed, cancelled int64
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&wh.WhRequisition{}).Where("del_flag = '0'")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	baseQuery().Count(&total)
	baseQuery().Where("status = '0'").Count(&pendingReview)
	baseQuery().Where("status = '1'").Count(&approved)
	baseQuery().Where("status = '3'").Count(&picked)
	baseQuery().Where("status = '4'").Count(&completed)
	baseQuery().Where("status IN ('2','9')").Count(&cancelled)

	response.Success(c, gin.H{
		"total":         total,
		"pendingReview": pendingReview,
		"approved":      approved,
		"picked":        picked,
		"completed":     completed,
		"cancelled":     cancelled,
	})
}

// PendingRequisitions 待审核领料单列表
func (h *WarehouseHandler) PendingRequisitions(c *gin.Context) {
	var list []wh.WhRequisition
	query := h.db.Where("status = '0' AND del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, list)
}

// ========== 内部工具方法 ==========

// generateRequisitionNo 生成领料单号 RQ+yyyyMMdd+4位序号
func (h *WarehouseHandler) generateRequisitionNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "RQ" + dateStr
	var maxNo string
	h.db.Model(&wh.WhRequisition{}).Where("requisition_no LIKE ?", prefix+"%").
		Order("requisition_no DESC").Limit(1).Pluck("requisition_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

// fillRequisitionSummary 汇总领料单统计信息
func (h *WarehouseHandler) fillRequisitionSummary(order *wh.WhRequisition) {
	order.TotalVariety = len(order.DetailList)
	total := 0.0
	for _, d := range order.DetailList {
		total += d.RequiredQty
	}
	order.TotalQuantity = total
}

// fillDetailStock 填充明细实时库存与缺料标记
func (h *WarehouseHandler) fillDetailStock(order *wh.WhRequisition) {
	for i := range order.DetailList {
		d := &order.DetailList[i]
		var inv wh.WhInventory
		err := h.db.Where("material_id = ? AND warehouse_id = ? AND tenant_id = ?", d.MaterialID, order.WhID, order.TenantID).First(&inv).Error
		if err != nil {
			d.CurrentStock = 0
			d.StockSufficient = "0"
		} else {
			d.CurrentStock = inv.AvailableQuantity
			if inv.AvailableQuantity >= d.RequiredQty {
				d.StockSufficient = "1"
			} else {
				d.StockSufficient = "0"
			}
		}
	}
}
