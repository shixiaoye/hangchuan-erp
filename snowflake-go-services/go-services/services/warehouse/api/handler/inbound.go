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

// ========== 入库单（对照 Java t_inbound_order / wechat ocr inbound） ==========
// 状态机：0待审核 → 1审核通过 → 2已入库；0状态可驳回/取消 → 9（已入库不可撤销）
// 类型：0采购入库 1退货入库 2调拨入库 3盘盈入库 4手动入库 5OCR入库 6生产入库（见 inbound_production.go）

// ListInbounds 入库单分页列表（type=5 即 OCR 识别入库单）
func (h *WarehouseHandler) ListInbounds(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	whID := c.Query("whId")
	status := c.Query("status")
	inboundType := c.Query("inboundType")
	keyword := c.Query("keyword")
	productionOrderID := c.Query("productionOrderId")

	var total int64
	var list []wh.WhInboundOrder
	query := h.db.Model(&wh.WhInboundOrder{}).Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if inboundType != "" {
		query = query.Where("inbound_type = ?", inboundType)
	}
	// PC 代录入生产入库时用来回显「累计已入库/剩余可入库」，与提交校验同一份数据
	if productionOrderID != "" {
		query = query.Where("production_order_id = ?", productionOrderID)
	}
	if keyword != "" {
		query = query.Where("inbound_no LIKE ? OR warehouse_name LIKE ? OR supplier_name LIKE ? OR purchase_order_no LIKE ?",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Count(&total)
	query.Order("create_time DESC").Offset((page - 1) * size).Limit(size).Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

// GetInbound 入库单详情（含明细）
func (h *WarehouseHandler) GetInbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order wh.WhInboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&order).Error; err != nil {
		response.Error(c, 500, "入库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该入库单")
		return
	}
	var details []wh.WhInboundDetail
	h.db.Where("inbound_order_id = ?", id).Find(&details)
	order.DetailList = details
	response.Success(c, order)
}

// CreateInbound 创建入库单（含 OCR 识别结果录入）
func (h *WarehouseHandler) CreateInbound(c *gin.Context) {
	var req wh.WhInboundOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhID == 0 {
		response.BadRequest(c, "请选择入库仓库")
		return
	}
	if len(req.DetailList) == 0 {
		response.BadRequest(c, "入库明细不能为空")
		return
	}

	now := time.Now()
	req.InboundNo = h.generateInboundNo()
	req.InboundDate = now
	if req.InboundType == "" {
		req.InboundType = "0"
	}
	if req.Status == "" {
		req.Status = "0"
	}
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	req.CreateTime = now
	h.fillInboundSummary(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].InboundID = req.ID
			req.DetailList[i].InboundNo = req.InboundNo
		}
		return tx.Create(&req.DetailList).Error
	})
	if err != nil {
		response.Error(c, 500, "创建入库单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{"id": req.ID, "inboundNo": req.InboundNo})
}

// ReviewInbound 审核入库单（0→1通过 / 0→9驳回）
func (h *WarehouseHandler) ReviewInbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Pass     bool   `json:"pass"`
		Reviewer string `json:"reviewer"`
		Remark   string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)
	// PC 端不传审核人，回退到网关注入的登录身份，保证审核留痕不丢
	reviewer := req.Reviewer
	if reviewer == "" {
		reviewer = usernameFromContext(c)
	}

	var exist wh.WhInboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "入库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该入库单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待审核状态的入库单才能审核")
		return
	}

	newStatus := "1"
	if !req.Pass {
		newStatus = "9"
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		updates := map[string]interface{}{
			"status": newStatus, "quality_inspector_name": reviewer,
			"quality_check_time": now, "update_time": now,
		}
		if req.Remark != "" {
			updates["quality_check_remark"] = req.Remark
		}
		if !req.Pass && req.Remark != "" {
			updates["cancel_reason"] = req.Remark
		}
		return tx.Model(&wh.WhInboundOrder{}).Where("id = ?", id).Updates(updates).Error
	})
	if err != nil {
		response.Error(c, 500, "审核失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ConfirmInbound 确认入库（1→2），增加库存并写出入库记录
func (h *WarehouseHandler) ConfirmInbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Keeper     string `json:"keeper"`
		KeeperName string `json:"keeperName"` // PC 与仓库端历史上发的就是这个字段名，做兼容
		Remark     string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhInboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "入库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该入库单")
		return
	}
	if exist.Status != "1" {
		response.Error(c, 500, "只有审核通过状态的入库单才能确认入库")
		return
	}
	// 仓管名为空时用网关注入的登录身份兜底：确认入库会写库存流水与生产订单联动，不能没有操作人
	keeper := req.Keeper
	if keeper == "" {
		keeper = req.KeeperName
	}
	if keeper == "" {
		keeper = usernameFromContext(c)
	}

	var details []wh.WhInboundDetail
	h.db.Where("inbound_order_id = ?", id).Find(&details)
	if len(details) == 0 {
		response.Error(c, 500, "入库单没有明细")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if exist.InboundType == "6" {
			// 生产入库：库存与流水只按主表吨数记一次。按构件提交的新口径下明细 quantity 是「支」，
			// 若仍逐行 addInventory 会把支数当吨加进成品库存（历史坑）。
			if err := h.addProductionInventoryOnce(tx, exist, details, keeper, now); err != nil {
				return err
			}
		} else {
			for _, d := range details {
				if d.Quantity <= 0 {
					continue
				}
				if err := h.addInventory(tx, d, exist.WhID, exist.WhName, now, exist.TenantID); err != nil {
					return err
				}
				// 写出入库记录
				if err := tx.Create(&wh.WhStockRecord{
					RecordNo:     "SR" + now.Format("20060102150405"),
					RecordType:   "1",
					MaterialID:   d.MaterialID,
					MaterialNo:   d.MaterialNo,
					MaterialName: d.MaterialName,
					Spec:         d.Spec,
					Unit:         d.Unit,
					WhID:         exist.WhID,
					WhName:       exist.WhName,
					Quantity:     d.Quantity,
					SourceType:   exist.InboundType,
					SourceNo:     exist.InboundNo,
					Operator:     keeper,
					Remark:       "入库单确认入库",
					CreateTime:   now,
				}).Error; err != nil {
					return err
				}
			}
		}
		// 生产入库联动：更新生产订单进度与构件状态
		if exist.InboundType == "6" && exist.ProductionOrderID > 0 {
			// 本单吨数直接取主表：构件明细的 quantity 是支数，逐行累加会把支数当吨
			selfQty := exist.TotalQuantity
			// 本单构件支数账；按吨旧单（PC 代录入）为空，联动自动回退到旧的吨口径
			selfItems := make(map[int64]float64, len(details))
			for _, d := range details {
				if d.BomDetailID > 0 {
					selfItems[d.BomDetailID] += d.Quantity
				}
			}
			if err := h.syncProductionOrderOnInbound(tx, exist.ProductionOrderID, selfQty, selfItems, now, keeper); err != nil {
				return err
			}
		}
		updates := map[string]interface{}{
			"status": "2", "warehouse_keeper_name": keeper,
			"inbound_time": now, "update_time": now,
		}
		// 确认环节的备注追加在创建备注之后，避免把代录入时写的说明顶掉
		if req.Remark != "" {
			if exist.Remark == "" {
				updates["remark"] = req.Remark
			} else {
				updates["remark"] = exist.Remark + " | " + req.Remark
			}
		}
		return tx.Model(&wh.WhInboundOrder{}).Where("id = ?", id).Updates(updates).Error
	})
	if err != nil {
		response.Error(c, 500, "确认入库失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ManualInbound 手工代录入库（对照 Java /ocr/manualInbound）
// 直接创建并完成入库（status=2），立即增加库存；支持 手动(4)/退货(1)/盘盈(3) 三类
func (h *WarehouseHandler) ManualInbound(c *gin.Context) {
	var req wh.WhInboundOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhID == 0 {
		response.BadRequest(c, "请选择入库仓库")
		return
	}
	if len(req.DetailList) == 0 {
		response.BadRequest(c, "入库明细不能为空")
		return
	}

	// 入库类型：不传按手动入库；PC 代录同时支持退货入库(1)/盘盈入库(3)——三者都是
	// 「无上游单据、直接加库存」的语义。调拨入库(2) 必须与调拨出库配对写，本接口是
	// 单边写入会让库存凭空增加，故一律拒绝，避免 PC 图快把账做花。
	if req.InboundType == "" {
		req.InboundType = "4"
	}
	switch req.InboundType {
	case "1", "3", "4":
	default:
		response.BadRequest(c, "手工录入仅支持手动入库/退货入库/盘盈入库，调拨入库请走调拨出库流程")
		return
	}
	typeLabel := "手动入库"
	switch req.InboundType {
	case "1":
		typeLabel = "退货入库"
	case "3":
		typeLabel = "盘盈入库"
	}

	// 手工入库跳过审核直接写库存流水，仓管名为空时取网关注入的登录身份，否则流水无人可追
	if req.KeeperName == "" {
		req.KeeperName = usernameFromContext(c)
	}

	// 手工入库无上游单据可依据（生产入库跟生产订单，这里只能跟仓库）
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
	req.InboundNo = h.generateInboundNo()
	req.InboundDate = now
	req.Status = "2" // 直接入库完成
	req.CreateTime = now
	req.InboundTime = &now
	h.fillInboundSummary(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].InboundID = req.ID
			req.DetailList[i].InboundNo = req.InboundNo
			if err := h.addInventory(tx, req.DetailList[i], req.WhID, req.WhName, now, req.TenantID); err != nil {
				return err
			}
			if err := tx.Create(&wh.WhStockRecord{
				RecordNo:     "SR" + now.Format("20060102150405"),
				RecordType:   "1",
				MaterialID:   req.DetailList[i].MaterialID,
				MaterialNo:   req.DetailList[i].MaterialNo,
				MaterialName: req.DetailList[i].MaterialName,
				Spec:         req.DetailList[i].Spec,
				Unit:         req.DetailList[i].Unit,
				WhID:         req.WhID,
				WhName:       req.WhName,
				Quantity:     req.DetailList[i].Quantity,
				SourceType:   "4",
				SourceNo:     req.InboundNo,
				Operator:     req.KeeperName,
				Remark:       typeLabel,
				CreateTime:   now,
			}).Error; err != nil {
				return err
			}
		}
		return tx.Create(&req.DetailList).Error
	})
	if err != nil {
		response.Error(c, 500, "手动入库失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "入库成功", gin.H{"id": req.ID, "inboundNo": req.InboundNo})
}

// CancelInbound 取消入库单（→9）
func (h *WarehouseHandler) CancelInbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Reason   string `json:"reason"`
		Operator string `json:"operator"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhInboundOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "入库单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该入库单")
		return
	}
	if exist.Status == "2" || exist.Status == "9" {
		response.Error(c, 500, "已入库或已取消的入库单不能取消")
		return
	}

	now := time.Now()
	if err := h.db.Model(&wh.WhInboundOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": "9", "cancel_reason": req.Reason, "update_time": now,
	}).Error; err != nil {
		response.Error(c, 500, "取消失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// InboundStats 入库单统计
func (h *WarehouseHandler) InboundStats(c *gin.Context) {
	var total, pendingReview, approved, inbound int64
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&wh.WhInboundOrder{}).Where("del_flag = '0'")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	baseQuery().Count(&total)
	baseQuery().Where("status = '0'").Count(&pendingReview)
	baseQuery().Where("status = '1'").Count(&approved)
	baseQuery().Where("status = '2'").Count(&inbound)

	response.Success(c, gin.H{
		"total":         total,
		"pendingReview": pendingReview,
		"approved":      approved,
		"inbound":       inbound,
	})
}

// PendingInbounds 待审核入库单列表（OCR 识别结果待审核）
func (h *WarehouseHandler) PendingInbounds(c *gin.Context) {
	var list []wh.WhInboundOrder
	query := h.db.Where("status = '0' AND del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, list)
}

// ========== 内部工具方法 ==========

// generateInboundNo 生成入库单号 IB+yyyyMMdd+4位序号
func (h *WarehouseHandler) generateInboundNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "IB" + dateStr
	var maxNo string
	h.db.Model(&wh.WhInboundOrder{}).Where("inbound_no LIKE ?", prefix+"%").
		Order("inbound_no DESC").Limit(1).Pluck("inbound_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

// fillInboundSummary 汇总入库单统计信息
func (h *WarehouseHandler) fillInboundSummary(order *wh.WhInboundOrder) {
	order.TotalVariety = len(order.DetailList)
	total := 0.0
	for _, d := range order.DetailList {
		total += d.Quantity
	}
	order.TotalQuantity = total
}

// warehouseTenantOf 取仓库归属租户 —— PC 代录类接口（手工入库/领料单/送货单）用它定租户。
//
// 为什么不用 BodyTenantID：超管不显式传 tenantId 时它会回落到默认租户 1，而库存唯一键
// uk_warehouse_material 只有 (warehouse_id, material_id)，于是「按租户 1 查不到库存 →
// 插一条 → 撞唯一键」直接 500；即使侥幸插进去，库存/领料也记到了别的租户账上，
// 后续确认领料按租户扣减还会报「库存不足」。
// 非超管仍受 TenantAccessible 约束：拿不到别家的仓库，防止把出入库写进他人账本。
// 返回的 msg 非空即为失败原因，由调用方原样回给前端。
func (h *WarehouseHandler) warehouseTenantOf(c *gin.Context, whID int64) (tid int64, name string, msg string) {
	if whID <= 0 {
		return 0, "", "请选择仓库"
	}
	var row struct {
		TenantID int64  `gorm:"column:tenant_id"`
		Name     string `gorm:"column:warehouse_name"`
	}
	if err := h.db.Table("t_warehouse").Where("id = ? AND is_delete = '0'", whID).Take(&row).Error; err != nil {
		return 0, "", "仓库不存在"
	}
	if !tenant.TenantAccessible(c, row.TenantID) {
		return 0, "", "该仓库不属于当前租户，请先切换到对应租户"
	}
	return row.TenantID, row.Name, ""
}

// addInventory 入库加库存（不存在则创建）
func (h *WarehouseHandler) addInventory(tx *gorm.DB, d wh.WhInboundDetail, whID int64, whName string, now time.Time, tid int64) error {
	var inv wh.WhInventory
	result := tx.Where("material_id = ? AND warehouse_id = ? AND tenant_id = ?", d.MaterialID, whID, tid).First(&inv)
	if result.Error != nil {
		return tx.Create(&wh.WhInventory{
			TenantID:          tid,
			MaterialID:        d.MaterialID,
			MaterialNo:        d.MaterialNo,
			MaterialName:      d.MaterialName,
			WhID:              whID,
			WhName:            whName,
			Quantity:          d.Quantity,
			AvailableQuantity: d.Quantity,
			Spec:              d.Spec,
			Unit:              d.Unit,
			LastInboundTime:   &now,
			UpdateTime:        now,
		}).Error
	}
	return tx.Model(&inv).Updates(map[string]interface{}{
		"quantity":           gorm.Expr("quantity + ?", d.Quantity),
		"available_quantity": gorm.Expr("available_quantity + ?", d.Quantity),
		"last_inbound_time":  now,
		"update_time":        now,
	}).Error
}
