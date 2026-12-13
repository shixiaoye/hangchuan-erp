package handler

import (
	"fmt"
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

// BomHandler BOM物料清单管理（对齐微信小程序 /wechat/bomList/* 接口）
type BomHandler struct {
	db *gorm.DB
}

func NewBomHandler(db *gorm.DB) *BomHandler {
	return &BomHandler{db: db}
}

func (h *BomHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/boms/pendingReview", h.PendingReview)
	rg.GET("/boms/statistics", h.Statistics)
	rg.GET("/boms", h.List)
	rg.GET("/boms/:id", h.Get)
	rg.POST("/boms/submitReview/:id", h.SubmitReview)
	rg.POST("/boms/review/:id", h.Review)
	rg.POST("/boms/approve/:id", h.Approve)
	rg.POST("/boms/reject/:id", h.Reject)
}

// ---------- 查询 ----------

// List BOM清单列表（bomNo/status/orderNo/searchValue 过滤）
func (h *BomHandler) List(c *gin.Context) {
	bomNo := c.Query("bomNo")
	status := c.Query("status")
	orderNo := c.Query("productionOrderNo")
	searchValue := c.Query("searchValue")

	query := h.db.Where("del_flag = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if bomNo != "" {
		query = query.Where("bom_no = ?", bomNo)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if orderNo != "" {
		query = query.Where("production_order_no = ?", orderNo)
	}
	if searchValue != "" {
		like := "%" + searchValue + "%"
		// 订单名称（t_production_order.product_name）不在 BOM 表，用子查询参与模糊匹配
		query = query.Where("(bom_no LIKE ? OR production_order_no LIKE ? OR technician_name LIKE ? OR drawing_no LIKE ? OR production_order_id IN (SELECT id FROM t_production_order WHERE product_name LIKE ?))",
			like, like, like, like, like)
	}
	var list []pm.BomList
	query.Order("create_time DESC").Find(&list)
	h.fillEffectiveState(list)
	h.fillBomListExtras(list)
	response.Success(c, list)
}

// fillEffectiveState 为列表填充「同订单份数 / 是否生效份」，让技术员在 PC 上一眼看到重复导入
// 份数>1 且非生效的那几行就是需要被驳回/清理的脏数据。共两条聚合查询，不随行数 N+1。
func (h *BomHandler) fillEffectiveState(list []pm.BomList) {
	if len(list) == 0 {
		return
	}
	orderIDs := make([]int64, 0, len(list))
	for _, b := range list {
		if b.ProductionOrderID > 0 {
			orderIDs = append(orderIDs, b.ProductionOrderID)
		}
	}
	if len(orderIDs) == 0 {
		return
	}
	var cntRows []struct {
		OrderID int64 `gorm:"column:production_order_id"`
		Cnt     int   `gorm:"column:c"`
	}
	h.db.Model(&pm.BomList{}).
		Select("production_order_id, COUNT(*) AS c").
		Where("production_order_id IN ? AND del_flag = '0'", orderIDs).
		Group("production_order_id").Scan(&cntRows)
	cnt := map[int64]int{}
	for _, r := range cntRows {
		cnt[r.OrderID] = r.Cnt
	}
	var effIDs []int64
	h.db.Table("t_bom_list b").Select("b.id").
		Where("b.production_order_id IN ? AND b.del_flag = '0'", orderIDs).
		Where("b.id = " + commonbom.EffectiveIDSQL("b.production_order_id")).
		Scan(&effIDs)
	eff := map[int64]bool{}
	for _, id := range effIDs {
		eff[id] = true
	}
	for i := range list {
		list[i].BomCountInOrder = cnt[list[i].ProductionOrderID]
		list[i].IsEffective = eff[list[i].ID]
	}
}

// fillBomListExtras 填充列表/详情展示字段：构件理论总重 + 技术员中文名。
// 总重只取构件行（detail_type 为空或 '1'），原料行不计入，避免构件/原料双计。
func (h *BomHandler) fillBomListExtras(list []pm.BomList) {
	if len(list) == 0 {
		return
	}
	ids := make([]int64, 0, len(list))
	orderIDs := make([]int64, 0, len(list))
	techIDs := make([]int64, 0, len(list))
	techNames := make([]string, 0, len(list))
	for _, b := range list {
		if b.ID > 0 {
			ids = append(ids, b.ID)
		}
		if b.ProductionOrderID > 0 {
			orderIDs = append(orderIDs, b.ProductionOrderID)
		}
		if b.TechnicianID > 0 {
			techIDs = append(techIDs, b.TechnicianID)
		}
		if b.TechnicianName != "" {
			techNames = append(techNames, b.TechnicianName)
		}
	}

	orderNames := map[int64]string{}
	if len(orderIDs) > 0 {
		var orders []struct {
			ID          int64  `gorm:"column:id"`
			ProductName string `gorm:"column:product_name"`
		}
		h.db.Table("t_production_order").Select("id, product_name").Where("id IN ?", orderIDs).Scan(&orders)
		for _, o := range orders {
			orderNames[o.ID] = o.ProductName
		}
	}

	weights := map[int64]float64{}
	if len(ids) > 0 {
		var rows []struct {
			BomID  int64   `gorm:"column:bom_id"`
			Weight float64 `gorm:"column:tw"`
		}
		h.db.Table("t_bom_detail").
			Select("bom_id, COALESCE(SUM(CASE WHEN IFNULL(detail_type,'') = '2' THEN 0 ELSE COALESCE(total_weight,0) END), 0) AS tw").
			Where("bom_id IN ?", ids).Group("bom_id").Scan(&rows)
		for _, r := range rows {
			weights[r.BomID] = r.Weight
		}
	}

	byID := map[int64]string{}
	byName := map[string]string{}
	if len(techIDs) > 0 || len(techNames) > 0 {
		var users []struct {
			ID       int64  `gorm:"column:id"`
			Username string `gorm:"column:username"`
			NickName string `gorm:"column:nick_name"`
		}
		q := h.db.Table("bff_user").Select("id, username, nick_name")
		switch {
		case len(techIDs) > 0 && len(techNames) > 0:
			q = q.Where("id IN ? OR username IN ?", techIDs, techNames)
		case len(techIDs) > 0:
			q = q.Where("id IN ?", techIDs)
		default:
			q = q.Where("username IN ?", techNames)
		}
		q.Scan(&users)
		for _, u := range users {
			if u.NickName == "" {
				continue
			}
			byID[u.ID] = u.NickName
			byName[u.Username] = u.NickName
		}
	}

	for i := range list {
		list[i].TotalWeight = weights[list[i].ID]
		list[i].ProductionOrderName = orderNames[list[i].ProductionOrderID]
		switch {
		case byID[list[i].TechnicianID] != "":
			list[i].TechnicianDisplayName = byID[list[i].TechnicianID]
		case byName[list[i].TechnicianName] != "":
			list[i].TechnicianDisplayName = byName[list[i].TechnicianName]
		default:
			list[i].TechnicianDisplayName = list[i].TechnicianName
		}
	}
}

// Get BOM清单详情（含明细）
func (h *BomHandler) Get(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var bom pm.BomList
	if err := h.db.First(&bom, id).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权访问该BOM清单")
		return
	}
	var details []pm.BomDetail
	h.db.Where("bom_id = ?", id).Order("sort_order ASC, id ASC").Find(&details)
	bom.Details = details
	// 是否已发起采购申请（存在未删除的采购申请单即视为已发起）
	var prCount int64
	h.db.Model(&pm.PurchaseRequest{}).Where("bom_id = ? AND del_flag = 0", id).Count(&prCount)
	bom.HasPurchaseRequest = prCount > 0
	items := []pm.BomList{bom}
	h.fillBomListExtras(items)
	response.Success(c, items[0])
}

// PendingReview 待审核BOM清单（status=1）
func (h *BomHandler) PendingReview(c *gin.Context) {
	var list []pm.BomList
	query := h.db.Where("del_flag = 0 AND status = ?", "1")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, list)
}

// Statistics 按状态统计（0草稿 1待审核 2已审核 3已驳回）
func (h *BomHandler) Statistics(c *gin.Context) {
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&pm.BomList{}).Where("del_flag = 0")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	var draft, pending, approved, rejected int64
	baseQuery().Where("status = ?", "0").Count(&draft)
	baseQuery().Where("status = ?", "1").Count(&pending)
	baseQuery().Where("status = ?", "2").Count(&approved)
	baseQuery().Where("status = ?", "3").Count(&rejected)
	response.Success(c, gin.H{
		"draftCount":         draft,
		"pendingReviewCount": pending,
		"approvedCount":      approved,
		"rejectedCount":      rejected,
		"total":              draft + pending + approved + rejected,
	})
}

// ---------- 审核流转 ----------

// SubmitReview 提交审核（草稿 -> 待审核）
func (h *BomHandler) SubmitReview(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var bom pm.BomList
	if err := h.db.First(&bom, id).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权操作该BOM清单")
		return
	}
	if bom.Status == "1" {
		response.Error(c, 500, "该BOM已提交审核")
		return
	}
	if bom.Status == "2" {
		response.Error(c, 500, "该BOM已审核通过，无需重复提交")
		return
	}
	now := time.Now()
	h.db.Model(&pm.BomList{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":      "1",
		"update_time": now,
	})
	response.SuccessMsg(c, "提交审核成功", gin.H{
		"id":         id,
		"newStatus":  "1",
		"statusText": "待审核",
	})
}

// Review 审核（status 2通过 3驳回）
func (h *BomHandler) Review(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var req struct {
		Status       string `json:"status"`
		ReviewRemark string `json:"reviewRemark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.Status != "2" && req.Status != "3" {
		response.BadRequest(c, "审核状态只能为2（通过）或3（驳回）")
		return
	}
	var bom pm.BomList
	if err := h.db.First(&bom, id).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权操作该BOM清单")
		return
	}
	if bom.Status == "2" {
		response.Error(c, 500, "该BOM已审核通过")
		return
	}
	if msg := h.effectiveConflict(id, bom.ProductionOrderID, req.Status); msg != "" {
		response.Error(c, 409, msg)
		return
	}
	now := time.Now()
	h.db.Model(&pm.BomList{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":        req.Status,
		"reviewer_id":   uid,
		"reviewer_name": name,
		"review_time":   now,
		"review_remark": req.ReviewRemark,
		"update_time":   now,
	})
	statusText := "已审核"
	if req.Status == "3" {
		statusText = "已驳回"
	}
	// 按订单下 BOM 集合同步订单状态（通过→已审核3 / 驳回→回退待审核2或待传BOM清单0）
	syncOrderBomState(h.db, bom.ProductionOrderID)
	response.SuccessMsg(c, "审核成功", gin.H{
		"id":         id,
		"newStatus":  req.Status,
		"statusText": statusText,
	})
}

// Approve 审核通过（-> 2）
func (h *BomHandler) Approve(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var req struct {
		ReviewRemark string `json:"reviewRemark"`
	}
	c.ShouldBindJSON(&req)
	var bom pm.BomList
	if err := h.db.First(&bom, id).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权操作该BOM清单")
		return
	}
	if bom.Status == "2" {
		response.Error(c, 500, "该BOM已审核通过")
		return
	}
	if msg := h.effectiveConflict(id, bom.ProductionOrderID, "2"); msg != "" {
		response.Error(c, 409, msg)
		return
	}
	now := time.Now()
	h.db.Model(&pm.BomList{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":        "2",
		"reviewer_id":   uid,
		"reviewer_name": name,
		"review_time":   now,
		"review_remark": req.ReviewRemark,
		"update_time":   now,
	})
	// 审核通过：订单联动为已审核（3），可开始生产
	syncOrderBomState(h.db, bom.ProductionOrderID)
	response.SuccessMsg(c, "审核通过", gin.H{
		"id":         id,
		"newStatus":  "2",
		"statusText": "已审核",
	})
}

// effectiveConflict 生效份唯一性校验：审核通过（status='2'）时，同一生产订单下不得存在其他已审核 BOM。
// 返回非空字符串即为拒给理由。历史事故：订单 115 挂 2 份 BOM → 装车清单 224 行（真实 112 支）、
// 理论吨翻倍、库存预检需求翻倍，报给甲方的数据与采购量全部失真。
// 拒而不自动替换，是因为“旧清单已发过部分货”时自动降级会让已发货构件失去基准，
// 必须人工确认是先驳回旧单还是以补单方式登记变更。
func (h *BomHandler) effectiveConflict(id, orderID int64, targetStatus string) string {
	if targetStatus != "2" || orderID <= 0 {
		return ""
	}
	var siblings []pm.BomList
	h.db.Where("production_order_id = ? AND id <> ? AND status = '2' AND del_flag = '0'", orderID, id).
		Order("id ASC").Find(&siblings)
	if len(siblings) == 0 {
		return ""
	}
	names := make([]string, 0, len(siblings))
	for _, s := range siblings {
		names = append(names, fmt.Sprintf("%s(#%d)", s.BomNo, s.ID))
	}
	return "该订单已存在生效清单 " + strings.Join(names, "、") +
		"，同一生产订单只允许一份生效 BOM（多份会让构件数与理论总重翻倍）。请先驳回或删除旧清单后再审核新清单。"
}

// Reject 驳回（-> 3）
func (h *BomHandler) Reject(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var req struct {
		ReviewRemark string `json:"reviewRemark"`
	}
	c.ShouldBindJSON(&req)
	if strings.TrimSpace(req.ReviewRemark) == "" {
		response.BadRequest(c, "驳回必须填写原因")
		return
	}
	var bom pm.BomList
	if err := h.db.First(&bom, id).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权操作该BOM清单")
		return
	}
	now := time.Now()
	h.db.Model(&pm.BomList{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":        "3",
		"reviewer_id":   uid,
		"reviewer_name": name,
		"review_time":   now,
		"review_remark": req.ReviewRemark,
		"update_time":   now,
	})
	// 驳回后按订单下剩余 BOM 集合同步订单状态，允许重新导入（待传BOM清单）
	syncOrderBomState(h.db, bom.ProductionOrderID)
	response.SuccessMsg(c, "已驳回", gin.H{
		"id":         id,
		"newStatus":  "3",
		"statusText": "已驳回",
	})
}

// syncOrderBomState 按订单下 BOM 清单集合同步订单状态与 has_bom：
//   - 无有效 BOM（含全部被驳回）：has_bom=0、status=0 待传BOM清单（允许重新导入）
//   - 仅草稿/待审核 BOM：has_bom=1、status=2 待审核
//   - 已有审核通过 BOM：has_bom=2、status=3 已审核（可开始生产）
//
// 订单已进入生产/完成/取消（4/5/9）时只同步 has_bom，不回退 status。
// 生产数量同步：有生效 BOM 时以构件理论总重（吨）回写 product_quantity/unit，
// 保证详情页、进度分母、装车/入库口径一致（Excel 导入的总重才是真实产量）。
func syncOrderBomState(db *gorm.DB, orderID int64) {
	if orderID <= 0 {
		return
	}
	var order pm.ProductionOrder
	if err := db.First(&order, orderID).Error; err != nil {
		return
	}
	var activeCount, approvedCount int64
	db.Model(&pm.BomList{}).
		Where("production_order_id = ? AND del_flag = 0 AND status IN ('0','1','2')", orderID).
		Count(&activeCount)
	db.Model(&pm.BomList{}).
		Where("production_order_id = ? AND del_flag = 0 AND status = '2'", orderID).
		Count(&approvedCount)

	updates := map[string]interface{}{}
	if approvedCount > 0 {
		updates["has_bom"] = "2"
		// 审核人同步：取订单下最新审核通过的 BOM 审核人，保证详情页有据可查
		var latest pm.BomList
		db.Where("production_order_id = ? AND del_flag = 0 AND status = '2'", orderID).
			Order("review_time DESC, id DESC").First(&latest)
		if latest.ID > 0 && latest.ReviewerName != "" {
			updates["reviewer_id"] = latest.ReviewerID
			updates["reviewer_name"] = latest.ReviewerName
			updates["review_time"] = latest.ReviewTime
		}
		// 生产数量 = 生效 BOM 构件理论总重（吨），与进度/入库同口径；无构件重量时保留原计划数量
		var weightKg float64
		db.Table("t_bom_detail d").
			Joins("JOIN t_bom_list b ON d.bom_id = b.id AND b.del_flag = '0'").
			Where("b.production_order_id = ? AND d.detail_type = '1'", orderID).
			Where("b.id = "+commonbom.EffectiveIDSQL("?"), orderID).
			Select("COALESCE(SUM(d.total_weight), 0)").Row().Scan(&weightKg)
		if weightKg > 0 {
			// 保留 2 位小数（吨），与 t_production_order.product_quantity decimal(10,2) 及进度口径一致
			updates["product_quantity"] = math.Round(weightKg/1000*100) / 100
			updates["unit"] = "吨"
		}
	} else if activeCount > 0 {
		updates["has_bom"] = "1"
	} else {
		updates["has_bom"] = "0"
	}
	// 仅前置阶段（待传BOM清单/设计中/待审核/已审核）随 BOM 状态联动，生产后不回退
	if order.Status == "0" || order.Status == "1" || order.Status == "2" || order.Status == "3" {
		if approvedCount > 0 {
			updates["status"] = "3"
		} else if activeCount > 0 {
			updates["status"] = "2"
		} else {
			updates["status"] = "0"
		}
	}
	if len(updates) > 0 {
		db.Model(&pm.ProductionOrder{}).Where("id = ?", orderID).Updates(updates)
	}
}
