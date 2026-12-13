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

// ========== 出库单（对照 Java t_outbound_order / wechat outbound） ==========
// 状态机：0待审核 → 1审核通过(待出库) → 2已出库；0/1状态可取消 → 9

// ListOutbounds 出库单分页列表
func (h *WarehouseHandler) ListOutbounds(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	whID := c.Query("whId")
	status := c.Query("status")
	outboundType := c.Query("outboundType")
	keyword := c.Query("keyword")

	var total int64
	var list []wh.WhOutboundOrder
	query := h.db.Model(&wh.WhOutboundOrder{}).Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if outboundType != "" {
		query = query.Where("outbound_type = ?", outboundType)
	}
	if keyword != "" {
		query = query.Where("outbound_no LIKE ? OR warehouse_name LIKE ? OR customer_name LIKE ?",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Count(&total)
	query.Order("create_time DESC").Offset((page - 1) * size).Limit(size).Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

// GetOutbound 出库单详情（含明细与日志）
func (h *WarehouseHandler) GetOutbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order wh.WhOutboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&order).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该出库单")
		return
	}
	var details []wh.WhOutboundDetail
	h.db.Where("outbound_order_id = ?", id).Find(&details)
	order.DetailList = details
	var logs []wh.WhOutboundLog
	h.db.Where("outbound_order_id = ?", id).Order("operate_time ASC").Find(&logs)
	order.LogList = logs
	response.Success(c, order)
}

// CreateOutbound 创建出库单
func (h *WarehouseHandler) CreateOutbound(c *gin.Context) {
	var req wh.WhOutboundOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhID == 0 {
		response.BadRequest(c, "请选择出库仓库")
		return
	}
	if len(req.DetailList) == 0 {
		response.BadRequest(c, "出库明细不能为空")
		return
	}

	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	now := time.Now()
	req.OutboundNo = h.generateOutboundNo()
	req.OutboundDate = now
	req.Status = "0"
	req.CreateTime = now
	if err := h.enrichComponentDetails(&req); err != nil {
		response.BadRequest(c, err.Error())
		return
	}
	h.fillOutboundSummary(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].OutboundID = req.ID
			req.DetailList[i].OutboundNo = req.OutboundNo
			req.DetailList[i].ActualQty = req.DetailList[i].RequiredQty
		}
		if err := tx.Create(&req.DetailList).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhOutboundLog{
			OutboundID: req.ID, OutboundNo: req.OutboundNo,
			OperateType: "创建出库单", OperateContent: "创建出库单",
			OldStatus: "", NewStatus: "0",
			OperatorName: req.ApplicantName, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "创建出库单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{"id": req.ID, "outboundNo": req.OutboundNo})
}

// UpdateOutbound 修改出库单（仅待审核状态）
func (h *WarehouseHandler) UpdateOutbound(c *gin.Context) {
	var req wh.WhOutboundOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.ID == 0 {
		response.BadRequest(c, "缺少出库单ID")
		return
	}
	var exist wh.WhOutboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", req.ID).First(&exist).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该出库单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待审核状态的出库单才能修改")
		return
	}

	now := time.Now()
	req.OutboundNo = exist.OutboundNo
	req.OutboundDate = exist.OutboundDate
	req.CreateTime = exist.CreateTime
	req.Status = "0"
	req.UpdateTime = &now
	if err := h.enrichComponentDetails(&req); err != nil {
		response.BadRequest(c, err.Error())
		return
	}
	h.fillOutboundSummary(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhOutboundOrder{}).Where("id = ?", req.ID).
			Omit("outbound_no", "create_time").Save(&req).Error; err != nil {
			return err
		}
		if err := tx.Where("outbound_order_id = ?", req.ID).Delete(&wh.WhOutboundDetail{}).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].OutboundID = req.ID
			req.DetailList[i].OutboundNo = req.OutboundNo
			req.DetailList[i].ActualQty = req.DetailList[i].RequiredQty
		}
		if len(req.DetailList) > 0 {
			return tx.Create(&req.DetailList).Error
		}
		return nil
	})
	if err != nil {
		response.Error(c, 500, "修改出库单失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// DeleteOutbound 删除出库单（逻辑删除）
func (h *WarehouseHandler) DeleteOutbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var exist wh.WhOutboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该出库单")
		return
	}
	if exist.Status != "0" && exist.Status != "9" {
		response.Error(c, 500, "只有待审核或已取消状态的出库单才能删除")
		return
	}
	now := time.Now()
	if err := h.db.Model(&wh.WhOutboundOrder{}).Where("id = ?", id).
		Updates(map[string]interface{}{"del_flag": "1", "update_time": now}).Error; err != nil {
		response.Error(c, 500, "删除失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ReviewOutbound 审核出库单（0→1通过 / 0→9驳回）
func (h *WarehouseHandler) ReviewOutbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Pass     bool   `json:"pass"` // true=通过 false=驳回
		Reviewer string `json:"reviewer"`
		Remark   string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhOutboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该出库单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待审核状态的出库单才能审核")
		return
	}

	newStatus := "1"
	operateType := "审核通过"
	content := "审核通过"
	if !req.Pass {
		newStatus = "9"
		operateType = "审核驳回"
		content = "审核驳回"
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
		if err := tx.Model(&wh.WhOutboundOrder{}).Where("id = ?", id).Updates(updates).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhOutboundLog{
			OutboundID: id, OutboundNo: exist.OutboundNo,
			OperateType: operateType, OperateContent: content,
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

// ConfirmOutbound 确认出库（1→2），扣减库存并写出入库记录
func (h *WarehouseHandler) ConfirmOutbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		OutboundPerson string `json:"outboundPerson"`
		Remark         string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhOutboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该出库单")
		return
	}
	if exist.Status != "1" {
		response.Error(c, 500, "只有审核通过状态的出库单才能确认出库")
		return
	}

	var details []wh.WhOutboundDetail
	h.db.Where("outbound_order_id = ?", id).Find(&details)
	if len(details) == 0 {
		response.Error(c, 500, "出库单没有明细")
		return
	}

	// 校验库存充足（按仓库汇总；构件行按重量折算吨数扣减）
	stockMap := make(map[int64]float64) // materialId -> available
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
		need := componentDeductQty(&d)
		if stockMap[d.MaterialID] < need {
			response.Error(c, 500, fmt.Sprintf("物料[%s]库存不足，可用: %v，需要: %v", d.MaterialName, stockMap[d.MaterialID], need))
			return
		}
	}

	// 构件发货防超发校验：已发货重量 + 本次 ≤ 累计生产入库吨数
	if err := h.checkComponentShipLimit(&exist, details); err != nil {
		response.Error(c, 500, err.Error())
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 扣减库存（构件行按重量折算吨数）
		for _, d := range details {
			if d.ActualQty <= 0 {
				continue
			}
			deductQty := componentDeductQty(&d)
			if err := tx.Model(&wh.WhInventory{}).Where("material_id = ? AND warehouse_id = ? AND tenant_id = ?", d.MaterialID, exist.WhID, exist.TenantID).
				Updates(map[string]interface{}{
					"quantity":           gorm.Expr("quantity - ?", deductQty),
					"available_quantity": gorm.Expr("available_quantity - ?", deductQty),
					"last_outbound_time": now,
					"update_time":        now,
				}).Error; err != nil {
				return err
			}
			// 构件发货联动：状态置为已出库
			if d.BomDetailID > 0 {
				if err := tx.Table("t_bom_detail").Where("id = ? AND construction_status != 'SHIPPED'", d.BomDetailID).
					Updates(map[string]interface{}{
						"construction_status":   "SHIPPED",
						"current_operator_name": req.OutboundPerson,
						"last_progress_time":    now,
					}).Error; err != nil {
					return err
				}
			}
			// 写出入库记录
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
				Quantity:     deductQty,
				SourceType:   "2",
				SourceNo:     exist.OutboundNo,
				Operator:     req.OutboundPerson,
				Remark:       "出库单确认出库",
				CreateTime:   now,
			}).Error; err != nil {
				return err
			}
		}
		if err := tx.Model(&wh.WhOutboundOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "2", "outbound_person_name": req.OutboundPerson,
			"actual_outbound_time": now, "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhOutboundLog{
			OutboundID: id, OutboundNo: exist.OutboundNo,
			OperateType: "确认出库", OperateContent: "确认出库并扣减库存",
			OldStatus: "1", NewStatus: "2",
			OperatorName: req.OutboundPerson, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "确认出库失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// CancelOutbound 取消出库单（→9）
func (h *WarehouseHandler) CancelOutbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Reason   string `json:"reason"`
		Operator string `json:"operator"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhOutboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该出库单")
		return
	}
	if exist.Status == "2" || exist.Status == "9" {
		response.Error(c, 500, "已出库或已取消的出库单不能取消")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhOutboundOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "9", "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhOutboundLog{
			OutboundID: id, OutboundNo: exist.OutboundNo,
			OperateType: "取消出库单", OperateContent: "取消出库单",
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

// OutboundLogs 出库单操作日志
func (h *WarehouseHandler) OutboundLogs(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order wh.WhOutboundOrder
	if err := h.db.Select("tenant_id").First(&order, id).Error; err != nil {
		response.Error(c, 500, "出库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权查看该出库单")
		return
	}
	var logs []wh.WhOutboundLog
	h.db.Where("outbound_order_id = ?", id).Order("operate_time ASC").Find(&logs)
	response.Success(c, logs)
}

// OutboundStats 出库单统计
func (h *WarehouseHandler) OutboundStats(c *gin.Context) {
	var total, pendingReview, approved, outbound, cancelled int64
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&wh.WhOutboundOrder{}).Where("del_flag = '0'")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	baseQuery().Count(&total)
	baseQuery().Where("status = '0'").Count(&pendingReview)
	baseQuery().Where("status = '1'").Count(&approved)
	baseQuery().Where("status = '2'").Count(&outbound)
	baseQuery().Where("status = '9'").Count(&cancelled)

	response.Success(c, gin.H{
		"total":         total,
		"pendingReview": pendingReview,
		"approved":      approved,
		"outbound":      outbound,
		"cancelled":     cancelled,
	})
}

// PendingOutbounds 待审核出库单列表
func (h *WarehouseHandler) PendingOutbounds(c *gin.Context) {
	var list []wh.WhOutboundOrder
	query := h.db.Where("status = '0' AND del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, list)
}

// ========== 内部工具方法 ==========

// generateOutboundNo 生成出库单号 OB+yyyyMMdd+4位序号
func (h *WarehouseHandler) generateOutboundNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "OB" + dateStr
	var maxNo string
	h.db.Model(&wh.WhOutboundOrder{}).Where("outbound_no LIKE ?", prefix+"%").
		Order("outbound_no DESC").Limit(1).Pluck("outbound_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

// fillOutboundSummary 汇总出库单统计信息
func (h *WarehouseHandler) fillOutboundSummary(order *wh.WhOutboundOrder) {
	order.TotalVariety = len(order.DetailList)
	total := 0.0
	for _, d := range order.DetailList {
		total += d.RequiredQty
	}
	order.TotalQuantity = total
}

// ========== 构件发货支持（按构件编号出库） ==========

// enrichComponentDetails 构件明细校验与信息带出：
// 校验构件属于该生产订单的 BOM、未出库；带出编号/名称/规格/重量；
// material_id 回填为订单产品对应的成品物料（与生产入库同物料，库存才能守恒）
func (h *WarehouseHandler) enrichComponentDetails(req *wh.WhOutboundOrder) error {
	if req.ProductionOrderID <= 0 {
		return nil
	}
	// 生产订单产品名（成品物料按订单产品查找，入库时同规则）
	var prod struct {
		ProductName string `gorm:"column:product_name"`
	}
	if err := h.db.Table("t_production_order").Where("id = ?", req.ProductionOrderID).Take(&prod).Error; err != nil {
		return fmt.Errorf("生产订单不存在")
	}
	for i := range req.DetailList {
		d := &req.DetailList[i]
		if d.BomDetailID <= 0 {
			continue
		}
		var comp struct {
			MaterialCode string  `gorm:"column:material_code"`
			ProductName  string  `gorm:"column:product_name"`
			Spec         string  `gorm:"column:specification"`
			Unit         string  `gorm:"column:unit"`
			UnitWeight   float64 `gorm:"column:unit_weight"`
			TotalWeight  float64 `gorm:"column:total_weight"`
			Status       string  `gorm:"column:construction_status"`
		}
		err := h.db.Table("t_bom_detail d").
			Select("d.material_code, d.product_name, d.specification, d.unit, d.unit_weight, d.total_weight, d.construction_status").
			Joins("JOIN t_bom_list b ON d.bom_id = b.id").
			Where("d.id = ? AND b.production_order_id = ? AND d.detail_type = '1'", d.BomDetailID, req.ProductionOrderID).
			Take(&comp).Error
		if err != nil {
			return fmt.Errorf("构件(id=%d)不存在或不属于该生产订单", d.BomDetailID)
		}
		if comp.Status == "SHIPPED" {
			return fmt.Errorf("构件[%s]已出库，无法重复发货", comp.MaterialCode)
		}
		matID, err := h.findProductMaterialID(req.TenantID, prod.ProductName)
		if err != nil || matID <= 0 {
			return fmt.Errorf("订单成品物料不存在，请先进行生产入库")
		}
		d.MaterialID = matID
		d.ComponentCode = comp.MaterialCode
		d.MaterialName = comp.ProductName
		d.Spec = comp.Spec
		d.Unit = comp.Unit
		d.UnitWeight = comp.UnitWeight
		d.TotalWeight = comp.TotalWeight
	}
	return nil
}

// findProductMaterialID 按产品名查找成品物料（与生产入库同一规则）
func (h *WarehouseHandler) findProductMaterialID(tid int64, name string) (int64, error) {
	var id int64
	err := h.db.Table("t_material").
		Where("material_name = ? AND (category_name = '成品' OR category_name LIKE '%成品%') AND status = '0' AND tenant_id = ?", name, tid).
		Order("id ASC").Pluck("id", &id).Error
	if err != nil {
		return 0, err
	}
	if id <= 0 {
		return 0, fmt.Errorf("成品物料不存在")
	}
	return id, nil
}

// checkComponentShipLimit 构件发货防超发校验：
// 该订单已发货构件重量 + 本次发货重量 ≤ 累计生产入库吨数（kg 口径）
func (h *WarehouseHandler) checkComponentShipLimit(exist *wh.WhOutboundOrder, details []wh.WhOutboundDetail) error {
	hasComponent := false
	for _, d := range details {
		if d.BomDetailID > 0 {
			hasComponent = true
			break
		}
	}
	if !hasComponent || exist.ProductionOrderID <= 0 {
		return nil
	}
	var shippedKg, inboundTons float64
	h.db.Table("t_outbound_order_detail d").
		Joins("JOIN t_outbound_order o ON d.outbound_order_id = o.id").
		Where("o.production_order_id = ? AND o.status = '2' AND o.del_flag = '0' AND d.bom_detail_id > 0 AND d.outbound_order_id != ?",
			exist.ProductionOrderID, exist.ID).
		Select("COALESCE(SUM(IFNULL(d.unit_weight,0) * IFNULL(d.actual_quantity,0)), 0)").Scan(&shippedKg)
	h.db.Table("t_inbound_order").
		Where("production_order_id = ? AND inbound_type = '6' AND status = '2' AND del_flag = '0'", exist.ProductionOrderID).
		Select("COALESCE(SUM(total_quantity), 0)").Scan(&inboundTons)
	thisKg := 0.0
	for _, d := range details {
		if d.BomDetailID > 0 {
			unitW := d.UnitWeight
			if unitW <= 0 {
				unitW = d.TotalWeight
			}
			thisKg += unitW * d.ActualQty
		}
	}
	if inboundTons*1000 < shippedKg+thisKg {
		return fmt.Errorf("发货超限：已发货 %.2f kg + 本次 %.2f kg 超过累计生产入库 %.2f 吨", shippedKg, thisKg, inboundTons)
	}
	return nil
}

// componentDeductQty 构件行扣减库存吨数（重量 kg → 吨）；普通行返回原始数量
func componentDeductQty(d *wh.WhOutboundDetail) float64 {
	if d.BomDetailID <= 0 {
		return d.ActualQty
	}
	unitW := d.UnitWeight
	if unitW <= 0 {
		unitW = d.TotalWeight
	}
	return unitW * d.ActualQty / 1000
}
