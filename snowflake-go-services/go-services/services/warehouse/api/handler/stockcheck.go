package handler

import (
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

// ========== 库存盘点（对照 Java /wechat/stockCheck） ==========
// 状态机：0待盘点 → 1盘点中 → 2待审核 → 3已完成；任意非3/9状态可取消 → 9

// ListChecks 盘点单列表（支持分页/仓库/状态/关键字搜索）
func (h *WarehouseHandler) ListChecks(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	whID := c.Query("whId")
	status := c.Query("status")
	searchValue := c.Query("searchValue")

	var total int64
	var list []wh.WhCheck
	query := h.db.Model(&wh.WhCheck{}).Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if searchValue != "" {
		query = query.Where("check_no LIKE ? OR warehouse_name LIKE ?", "%"+searchValue+"%", "%"+searchValue+"%")
	}
	query.Count(&total)
	query.Order("create_time DESC").Offset((page - 1) * size).Limit(size).Find(&list)
	ptrs := make([]*wh.WhCheck, 0, len(list))
	for i := range list {
		ptrs = append(ptrs, &list[i])
	}
	h.resolveCheckUserNames(ptrs...)
	response.SuccessPage(c, list, total, page, size)
}

// GetCheck 盘点单详情（含明细与日志）
func (h *WarehouseHandler) GetCheck(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var check wh.WhCheck
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&check).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, check.TenantID) {
		response.Forbidden(c, "无权操作该盘点单")
		return
	}
	h.loadCheckDetails(&check)
	h.resolveCheckUserNames(&check)
	response.Success(c, check)
}

// CreateCheck 创建盘点单（含明细）
func (h *WarehouseHandler) CreateCheck(c *gin.Context) {
	var req wh.WhCheck
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhID == 0 {
		response.BadRequest(c, "请选择盘点仓库")
		return
	}

	now := time.Now()
	req.CheckNo = h.generateCheckNo()
	req.CheckDate = now
	if req.CheckType == "" {
		req.CheckType = "0"
	}
	if req.Status == "" {
		req.Status = "0"
	}
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	req.CreateTime = now
	h.fillCheckSummary(&req)
	h.calcCheckDetailDiff(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		// 保存明细
		if len(req.DetailList) > 0 {
			for i := range req.DetailList {
				req.DetailList[i].CheckID = req.ID
				req.DetailList[i].CheckNo = req.CheckNo
			}
			if err := tx.Create(&req.DetailList).Error; err != nil {
				return err
			}
		}
		// 操作日志
		return tx.Create(&wh.WhCheckLog{
			CheckID:        req.ID,
			CheckNo:        req.CheckNo,
			OperateType:    "创建盘点单",
			OperateContent: "创建盘点单",
			OldStatus:      "",
			NewStatus:      req.Status,
			OperatorName:   req.CheckerName,
			OperateTime:    now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "创建盘点单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{"id": req.ID, "checkNo": req.CheckNo})
}

// UpdateCheck 修改盘点单（仅待盘点状态可修改）
func (h *WarehouseHandler) UpdateCheck(c *gin.Context) {
	var req wh.WhCheck
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.ID == 0 {
		response.BadRequest(c, "缺少盘点单ID")
		return
	}

	var exist wh.WhCheck
	if err := h.db.Where("id = ? AND del_flag = '0'", req.ID).First(&exist).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该盘点单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待盘点状态的盘点单才能修改")
		return
	}

	now := time.Now()
	req.CheckNo = exist.CheckNo
	req.CheckDate = exist.CheckDate
	req.CreateTime = exist.CreateTime
	req.Status = "0"
	req.UpdateTime = &now
	h.fillCheckSummary(&req)
	h.calcCheckDetailDiff(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhCheck{}).Where("id = ?", req.ID).Omit("check_no", "create_time").Save(&req).Error; err != nil {
			return err
		}
		// 重建明细
		if err := tx.Where("check_id = ?", req.ID).Delete(&wh.WhCheckDetail{}).Error; err != nil {
			return err
		}
		if len(req.DetailList) > 0 {
			for i := range req.DetailList {
				req.DetailList[i].CheckID = req.ID
				req.DetailList[i].CheckNo = req.CheckNo
			}
			return tx.Create(&req.DetailList).Error
		}
		return nil
	})
	if err != nil {
		response.Error(c, 500, "修改盘点单失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// GenerateCheck 按仓库生成盘点单（对照 Java generateStockCheck）
// 为仓库所有库存物料生成明细，bookQty = 当前库存
func (h *WarehouseHandler) GenerateCheck(c *gin.Context) {
	type Req struct {
		WhID      int64  `json:"whId"`
		CheckType string `json:"checkType"` // 0全盘 1抽盘 2循环盘点
		Checker   string `json:"checker"`
	}
	var req Req
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhID == 0 {
		response.BadRequest(c, "请选择仓库")
		return
	}
	if req.CheckType == "" {
		req.CheckType = "0"
	}
	// 盘点人未填时默认当前登录人（中文昵称），避免列表/详情盘点人为空
	if strings.TrimSpace(req.Checker) == "" {
		req.Checker = h.currentDisplayName(c)
	}
	checkerID := userIDFromContext(c)

	// 租户归属：S 按 query tenantId，其他用户强制请求租户
	tid, enforce := tenant.FromRequest(c)
	if !enforce {
		tid = tenant.BodyTenantID(c, 0)
	}
	// 查询仓库名称（校验租户归属）
	var whName string
	h.db.Model(&wh.WhWarehouse{}).Select("warehouse_name").
		Where("id = ? AND is_delete = '0' AND tenant_id = ?", req.WhID, tid).Scan(&whName)
	if whName == "" {
		response.Error(c, 500, "仓库不存在或无权操作")
		return
	}

	// 查询该仓库所有库存物料。t_material_stock 只有 material_id，
	// 物料编码/名称/规格必须关联 t_material 才会带到盘点明细里（否则详情页物料、规格为空）
	var rows []struct {
		MaterialID   int64   `gorm:"column:material_id"`
		MaterialNo   string  `gorm:"column:material_no"`
		MaterialName string  `gorm:"column:material_name"`
		Spec         string  `gorm:"column:spec"`
		Unit         string  `gorm:"column:unit"`
		Quantity     float64 `gorm:"column:quantity"`
	}
	h.db.Table("t_material_stock AS s").
		Select("s.material_id, s.quantity, COALESCE(NULLIF(s.unit, ''), m.unit) AS unit, m.material_code AS material_no, m.material_name AS material_name, m.specification AS spec").
		Joins("LEFT JOIN t_material m ON m.id = s.material_id").
		Where("s.warehouse_id = ? AND s.tenant_id = ?", req.WhID, tid).
		Scan(&rows)
	if len(rows) == 0 {
		response.Error(c, 500, "该仓库没有库存物料")
		return
	}

	now := time.Now()
	check := wh.WhCheck{
		TenantID:    tid,
		CheckNo:     h.generateCheckNo(),
		WhID:        req.WhID,
		WhName:      whName,
		CheckType:   req.CheckType,
		CheckDate:   now,
		Status:      "0",
		CheckerID:   checkerID,
		CheckerName: req.Checker,
		CreateTime:  now,
	}
	for _, inv := range rows {
		check.DetailList = append(check.DetailList, wh.WhCheckDetail{
			MaterialID:   inv.MaterialID,
			MaterialNo:   inv.MaterialNo,
			MaterialName: inv.MaterialName,
			Spec:         inv.Spec,
			Unit:         inv.Unit,
			BookQty:      inv.Quantity,
			ActualQty:    inv.Quantity,
			DiffQty:      0,
			DiffType:     "0",
		})
	}
	h.fillCheckSummary(&check)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&check).Error; err != nil {
			return err
		}
		for i := range check.DetailList {
			check.DetailList[i].CheckID = check.ID
			check.DetailList[i].CheckNo = check.CheckNo
		}
		if err := tx.Create(&check.DetailList).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhCheckLog{
			CheckID:        check.ID,
			CheckNo:        check.CheckNo,
			OperateType:    "生成盘点单",
			OperateContent: fmt.Sprintf("从仓库[%s]生成盘点单，共%d种物料", whName, len(rows)),
			OldStatus:      "",
			NewStatus:      "0",
			OperatorName:   req.Checker,
			OperateTime:    now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "生成盘点单失败: "+err.Error())
		return
	}
	response.Success(c, gin.H{"id": check.ID, "checkNo": check.CheckNo, "warehouse": whName, "count": len(rows)})
}

// StartCheck 开始盘点（0→1）
func (h *WarehouseHandler) StartCheck(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var check wh.WhCheck
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&check).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, check.TenantID) {
		response.Forbidden(c, "无权操作该盘点单")
		return
	}
	if check.Status != "0" {
		response.Error(c, 500, "只有待盘点状态的盘点单才能开始盘点")
		return
	}

	// 获取操作人（支持 body 传入 checkerName，默认取盘点单盘点人）
	var req struct {
		CheckerName string `json:"checkerName"`
	}
	_ = c.ShouldBindJSON(&req)
	operator := req.CheckerName
	if operator == "" {
		operator = check.CheckerName
	}
	if operator == "" {
		operator = h.currentDisplayName(c)
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		updates := map[string]interface{}{
			"status": "1", "checker_name": operator, "check_start_time": now, "update_time": now,
		}
		if check.CheckerID == 0 {
			if uid := userIDFromContext(c); uid > 0 {
				updates["checker_id"] = uid
			}
		}
		if err := tx.Model(&wh.WhCheck{}).Where("id = ?", id).Updates(updates).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhCheckLog{
			CheckID: id, CheckNo: check.CheckNo,
			OperateType: "开始盘点", OperateContent: "开始盘点",
			OldStatus: "0", NewStatus: "1",
			OperatorName: operator, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "开始盘点失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// CompleteCheck 完成盘点（1→2），计算盘盈/盘亏
func (h *WarehouseHandler) CompleteCheck(c *gin.Context) {
	type Req struct {
		ID         int64              `json:"id"`
		DetailList []wh.WhCheckDetail `json:"detailList"`
		Operator   string             `json:"operator"` // PC 端操作人昵称（APP 未传时回退盘点人）
	}
	var req Req
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.ID == 0 {
		response.BadRequest(c, "缺少盘点单ID")
		return
	}

	var exist wh.WhCheck
	if err := h.db.Where("id = ? AND del_flag = '0'", req.ID).First(&exist).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该盘点单")
		return
	}
	if exist.Status != "1" {
		response.Error(c, 500, "只有盘点中状态的盘点单才能完成盘点")
		return
	}

	// 读取原明细：APP/PC 只回传 id + actualQty 时，物料名称、编码、规格、账面数量必须保留，
	// 否则重建明细会把账面数量写成 0、物料信息清空，差异也全部算错
	var existing []wh.WhCheckDetail
	if err := h.db.Where("check_id = ?", req.ID).Find(&existing).Error; err != nil {
		response.Error(c, 500, "读取盘点明细失败")
		return
	}
	byID := make(map[int64]*wh.WhCheckDetail, len(existing))
	for i := range existing {
		byID[existing[i].ID] = &existing[i]
	}
	merged := make([]wh.WhCheckDetail, 0, len(existing))
	seen := make(map[int64]bool, len(req.DetailList))
	for _, in := range req.DetailList {
		if in.ID == 0 || seen[in.ID] {
			continue
		}
		d, ok := byID[in.ID]
		if !ok {
			continue
		}
		seen[in.ID] = true
		d.ActualQty = in.ActualQty
		if in.DiffReason != "" {
			d.DiffReason = in.DiffReason
		}
		if in.Remark != "" {
			d.Remark = in.Remark
		}
		merged = append(merged, *d)
	}
	// 未回传的行保留原值（视为实盘=账面，不产生差异）
	for i := range existing {
		if !seen[existing[i].ID] {
			merged = append(merged, existing[i])
		}
	}

	// 计算差异
	check := wh.WhCheck{ID: req.ID, DetailList: merged}
	h.calcCheckDetailDiff(&check)

	operator := req.Operator
	if operator == "" {
		operator = exist.CheckerName
	}
	if operator == "" {
		operator = h.currentDisplayName(c)
	}
	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 重建明细（写回差异结果）
		if err := tx.Where("check_id = ?", req.ID).Delete(&wh.WhCheckDetail{}).Error; err != nil {
			return err
		}
		if len(check.DetailList) > 0 {
			for i := range check.DetailList {
				check.DetailList[i].CheckID = req.ID
				check.DetailList[i].CheckNo = exist.CheckNo
			}
			if err := tx.Create(&check.DetailList).Error; err != nil {
				return err
			}
		}
		updates := map[string]interface{}{
			"status": "2", "profit_items": check.ProfitItems, "loss_items": check.LossItems,
			"check_end_time": now, "update_time": now,
		}
		// 盘点人为空（APP 生成时未填）则记下完成人，保证列表/详情有盘点人
		if exist.CheckerName == "" && operator != "" {
			updates["checker_name"] = operator
			if exist.CheckerID == 0 {
				if uid := userIDFromContext(c); uid > 0 {
					updates["checker_id"] = uid
				}
			}
		}
		if err := tx.Model(&wh.WhCheck{}).Where("id = ?", req.ID).Updates(updates).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhCheckLog{
			CheckID: req.ID, CheckNo: exist.CheckNo,
			OperateType: "完成盘点", OperateContent: "完成盘点并提交结果",
			OldStatus: "1", NewStatus: "2",
			OperatorName: operator, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "完成盘点失败: "+err.Error())
		return
	}
	response.Success(c, gin.H{"profitItems": check.ProfitItems, "lossItems": check.LossItems})
}

// ReviewCheck 审核盘点单（2→3），审核通过后按差异调整库存
func (h *WarehouseHandler) ReviewCheck(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Remark   string `json:"remark"`
		Reviewer string `json:"reviewer"`
	}
	_ = c.ShouldBindJSON(&req)

	var check wh.WhCheck
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&check).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, check.TenantID) {
		response.Forbidden(c, "无权操作该盘点单")
		return
	}
	if check.Status != "2" {
		response.Error(c, 500, "只有待审核状态的盘点单才能审核")
		return
	}

	var detailList []wh.WhCheckDetail
	h.db.Where("check_id = ?", id).Find(&detailList)

	// 审核人未传（PC 旧版本/APP 未填）时默认当前登录人，避免审核人为空
	reviewer := strings.TrimSpace(req.Reviewer)
	if reviewer == "" {
		reviewer = h.currentDisplayName(c)
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 按差异调整库存
		for _, d := range detailList {
			if d.DiffQty == 0 {
				continue
			}
			if err := h.adjustInventory(tx, d.MaterialID, check.WhID, d.DiffQty, check.TenantID); err != nil {
				return err
			}
			// 写出入库记录
			recordType := "1" // 盘盈入库
			if d.DiffQty < 0 {
				recordType = "2" // 盘亏出库
			}
			tx.Create(&wh.WhStockRecord{
				RecordNo:     "SR" + now.Format("20060102150405"),
				RecordType:   recordType,
				MaterialID:   d.MaterialID,
				MaterialNo:   d.MaterialNo,
				MaterialName: d.MaterialName,
				Spec:         d.Spec,
				Unit:         d.Unit,
				WhID:         check.WhID,
				WhName:       check.WhName,
				Quantity:     d.DiffQty,
				SourceType:   "3",
				SourceNo:     check.CheckNo,
				Operator:     reviewer,
				Remark:       "盘点审核调整",
				CreateTime:   now,
			})
		}
		if err := tx.Model(&wh.WhCheck{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "3", "reviewer_name": reviewer, "review_time": now,
			"review_remark": req.Remark, "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhCheckLog{
			CheckID: id, CheckNo: check.CheckNo,
			OperateType: "审核通过", OperateContent: "审核通过并调整库存",
			OldStatus: "2", NewStatus: "3",
			OperatorName: reviewer, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "审核失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// CancelCheck 取消盘点单（→9）
func (h *WarehouseHandler) CancelCheck(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Reason   string `json:"reason"`
		Operator string `json:"operator"`
	}
	_ = c.ShouldBindJSON(&req)

	var check wh.WhCheck
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&check).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, check.TenantID) {
		response.Forbidden(c, "无权操作该盘点单")
		return
	}
	if check.Status == "3" || check.Status == "9" {
		response.Error(c, 500, "已完成或已取消的盘点单不能取消")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhCheck{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": "9", "remark": req.Reason, "update_time": now,
		}).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhCheckLog{
			CheckID: id, CheckNo: check.CheckNo,
			OperateType: "取消盘点单", OperateContent: "取消盘点单",
			OldStatus: check.Status, NewStatus: "9",
			OperatorName: req.Operator, OperateTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "取消失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// CheckLogs 盘点单操作日志
func (h *WarehouseHandler) CheckLogs(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var check wh.WhCheck
	if err := h.db.Select("tenant_id").First(&check, id).Error; err != nil {
		response.Error(c, 500, "盘点单不存在")
		return
	}
	if !tenant.TenantAccessible(c, check.TenantID) {
		response.Forbidden(c, "无权查看该盘点单")
		return
	}
	var logs []wh.WhCheckLog
	h.db.Where("check_id = ?", id).Order("operate_time ASC").Find(&logs)
	response.Success(c, logs)
}

// CheckStats 盘点统计（对照 Java statistics）
func (h *WarehouseHandler) CheckStats(c *gin.Context) {
	var total, pending, checking, pendingReview, completed int64
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&wh.WhCheck{}).Where("del_flag = '0'")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	baseQuery().Count(&total)
	baseQuery().Where("status = '0'").Count(&pending)
	baseQuery().Where("status = '1'").Count(&checking)
	baseQuery().Where("status = '2'").Count(&pendingReview)
	baseQuery().Where("status = '3'").Count(&completed)

	response.Success(c, gin.H{
		"total":         total,
		"pending":       pending,
		"checking":      checking,
		"pendingReview": pendingReview,
		"completed":     completed,
	})
}

// PendingCheck 待盘点任务（盘点中列表，对照 Java pending/check）
func (h *WarehouseHandler) PendingCheck(c *gin.Context) {
	var list []wh.WhCheck
	query := h.db.Where("status = '1' AND del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, list)
}

// ========== 内部工具方法 ==========

// generateCheckNo 生成盘点单号 SC+yyyyMMdd+4位序号
func (h *WarehouseHandler) generateCheckNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "SC" + dateStr
	var maxNo string
	h.db.Model(&wh.WhCheck{}).Where("check_no LIKE ?", prefix+"%").
		Order("check_no DESC").Limit(1).Pluck("check_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

// fillCheckSummary 汇总盘点单统计信息
func (h *WarehouseHandler) fillCheckSummary(check *wh.WhCheck) {
	check.MaterialTypes = len(check.DetailList)
	total := 0
	for _, d := range check.DetailList {
		total += int(d.BookQty)
	}
	check.TotalItems = total
}

// calcCheckDetailDiff 计算明细差异（盘盈/盘亏）
func (h *WarehouseHandler) calcCheckDetailDiff(check *wh.WhCheck) {
	profit, loss := 0, 0
	for i := range check.DetailList {
		d := &check.DetailList[i]
		d.DiffQty = d.ActualQty - d.BookQty
		if d.DiffQty > 0 {
			d.DiffType = "1"
			profit += int(d.DiffQty)
		} else if d.DiffQty < 0 {
			d.DiffType = "2"
			loss += int(-d.DiffQty)
		} else {
			d.DiffType = "0"
		}
		d.DiffAmount = d.DiffQty * d.UnitPrice
	}
	check.ProfitItems = profit
	check.LossItems = loss
}

// loadCheckDetails 加载盘点单明细与日志
func (h *WarehouseHandler) loadCheckDetails(check *wh.WhCheck) {
	var details []wh.WhCheckDetail
	h.db.Where("check_id = ?", check.ID).Find(&details)
	// 历史盘点单生成时未关联物料主表，明细的编码/名称/规格为空，
	// 读取时按 material_id 兜底补齐，保证详情页正常展示
	needIDs := make([]int64, 0, len(details))
	for _, d := range details {
		if d.MaterialID > 0 && (d.MaterialNo == "" || d.MaterialName == "" || d.Spec == "" || d.Unit == "") {
			needIDs = append(needIDs, d.MaterialID)
		}
	}
	if len(needIDs) > 0 {
		var mats []struct {
			ID            int64  `gorm:"column:id"`
			MaterialCode  string `gorm:"column:material_code"`
			MaterialName  string `gorm:"column:material_name"`
			Specification string `gorm:"column:specification"`
			Unit          string `gorm:"column:unit"`
		}
		h.db.Table("t_material").Select("id, material_code, material_name, specification, unit").
			Where("id IN ?", needIDs).Scan(&mats)
		byID := make(map[int64]int, len(mats))
		for i, m := range mats {
			byID[m.ID] = i
		}
		for i := range details {
			idx, ok := byID[details[i].MaterialID]
			if !ok {
				continue
			}
			m := mats[idx]
			if details[i].MaterialNo == "" {
				details[i].MaterialNo = m.MaterialCode
			}
			if details[i].MaterialName == "" {
				details[i].MaterialName = m.MaterialName
			}
			if details[i].Spec == "" {
				details[i].Spec = m.Specification
			}
			if details[i].Unit == "" {
				details[i].Unit = m.Unit
			}
		}
	}
	check.DetailList = details

	var logs []wh.WhCheckLog
	h.db.Where("check_id = ?", check.ID).Order("operate_time ASC").Find(&logs)
	check.LogList = logs
}

// currentDisplayName 当前登录人中文昵称：按 X-User-Id 回查 bff_user.nick_name，
// 查不到时用网关注入的 X-User-Nick / X-User-Name 兑底
func (h *WarehouseHandler) currentDisplayName(c *gin.Context) string {
	return h.operatorDisplayName(userIDFromContext(c), usernameFromContext(c))
}

// resolveCheckUserNames 历史盘点单可能生成/开始时就没记录盘点人、审核人，
// 读取时从操作日志（开始盘点 > 完成盘点 > 审核通过）回补，保证列表与详情能显示
func (h *WarehouseHandler) resolveCheckUserNames(checks ...*wh.WhCheck) {
	ids := make([]int64, 0, len(checks))
	for _, ck := range checks {
		if ck != nil && ck.ID > 0 && (ck.CheckerName == "" || ck.ReviewerName == "") {
			ids = append(ids, ck.ID)
		}
	}
	if len(ids) == 0 {
		return
	}
	var logs []wh.WhCheckLog
	h.db.Where("check_id IN ? AND operator_name <> ''", ids).Find(&logs)
	startOp := make(map[int64]string, len(ids))
	doneOp := make(map[int64]string, len(ids))
	reviewOp := make(map[int64]string, len(ids))
	for _, l := range logs {
		switch l.OperateType {
		case "开始盘点":
			startOp[l.CheckID] = l.OperatorName
		case "完成盘点":
			if doneOp[l.CheckID] == "" {
				doneOp[l.CheckID] = l.OperatorName
			}
		case "审核通过":
			reviewOp[l.CheckID] = l.OperatorName
		}
	}
	for _, ck := range checks {
		if ck == nil {
			continue
		}
		if ck.CheckerName == "" {
			if v := startOp[ck.ID]; v != "" {
				ck.CheckerName = v
			} else if v := doneOp[ck.ID]; v != "" {
				ck.CheckerName = v
			}
		}
		if ck.ReviewerName == "" {
			if v := reviewOp[ck.ID]; v != "" {
				ck.ReviewerName = v
			}
		}
	}
}

// adjustInventory 调整库存（delta 为正则增加，为负则减少），自动更新可用数量
func (h *WarehouseHandler) adjustInventory(tx *gorm.DB, materialID, whID int64, delta float64, tid int64) error {
	if materialID == 0 || whID == 0 || delta == 0 {
		return nil
	}
	var inv wh.WhInventory
	result := tx.Where("material_id = ? AND warehouse_id = ? AND tenant_id = ?", materialID, whID, tid).First(&inv)
	if result.Error != nil {
		// 库存不存在则创建
		now := time.Now()
		return tx.Create(&wh.WhInventory{
			TenantID: tid, MaterialID: materialID, WhID: whID,
			Quantity: delta, AvailableQuantity: delta,
			UpdateTime: now,
		}).Error
	}
	return tx.Model(&inv).Updates(map[string]interface{}{
		"quantity":           gorm.Expr("quantity + ?", delta),
		"available_quantity": gorm.Expr("available_quantity + ?", delta),
		"update_time":        time.Now(),
	}).Error
}
