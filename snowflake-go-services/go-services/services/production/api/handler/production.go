package handler

import (
	"log"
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

// ProductionHandler 生产订单管理（对齐微信小程序 /wechat/productionOrder/* 接口）
type ProductionHandler struct {
	db *gorm.DB
}

func NewProductionHandler(db *gorm.DB) *ProductionHandler {
	return &ProductionHandler{db: db}
}

func (h *ProductionHandler) RegisterRoutes(rg *gin.RouterGroup) {
	// 注意：静态路径必须注册在 /orders/:id 之前
	rg.GET("/orders/generateNo", h.GenerateOrderNo)
	rg.GET("/orders/statistics", h.Statistics)
	rg.GET("/orders/inProgress", h.InProgress)
	rg.GET("/orders/myOrders", h.MyOrders)
	rg.GET("/orders/pending/confirm", h.PendingConfirm)
	rg.GET("/orders/pending/production", h.PendingProduction)
	rg.GET("/orders", h.ListOrders)
	rg.GET("/orders/:id/related-outbounds", h.RelatedOutbounds)
	rg.GET("/orders/:id/components", h.Components)
	rg.GET("/orders/:id/bom-materials", h.BomMaterials)
	rg.GET("/orders/:id/bom-stats", h.OrderBomStats)
	rg.POST("/orders/:id/confirm", h.ConfirmOrder)
	rg.POST("/orders/:id/start", h.StartOrder)
	rg.POST("/orders/:id/complete", h.CompleteOrder)
	rg.POST("/orders/:id/cancel", h.CancelOrder)
	rg.POST("/orders/:id/progress", h.UpdateProgress)
	rg.GET("/orders/:id", h.GetOrder)
	rg.POST("/orders", h.CreateOrder)
	rg.PUT("/orders/:id", h.UpdateOrder)
	// 构件
	rg.GET("/orders/component/:detailId", h.ComponentDetail)
	rg.POST("/orders/component/:detailId/advance", h.AdvanceComponent)
	rg.POST("/orders/component/:detailId/rework", h.ReworkComponent)
}

// ---------- 用户上下文（网关注入） ----------

// currentUser 读取网关注入的用户上下文（X-User-Id / X-User-Name）
func currentUser(c *gin.Context) (int64, string) {
	uid, _ := strconv.ParseInt(c.GetHeader("X-User-Id"), 10, 64)
	return uid, c.GetHeader("X-User-Name")
}

// ---------- 查询 ----------

// ListOrders 生产订单列表（status / statusIn / searchValue / keyword 过滤 + 分页）
func (h *ProductionHandler) ListOrders(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	status := c.Query("status")
	statusIn := c.Query("statusIn")
	searchValue := c.Query("searchValue")
	keyword := c.Query("keyword")

	var total int64
	var orders []pm.ProductionOrder
	query := h.db.Where("del_flag = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	} else if statusIn != "" {
		query = query.Where("status IN ?", strings.Split(statusIn, ","))
	}
	if searchValue != "" {
		query = query.Where("(order_no LIKE ? OR product_name LIKE ? OR customer_name LIKE ?)",
			"%"+searchValue+"%", "%"+searchValue+"%", "%"+searchValue+"%")
	} else if keyword != "" {
		query = query.Where("(order_no LIKE ? OR product_name LIKE ?)", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Model(&pm.ProductionOrder{}).Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("create_time DESC").Find(&orders)
	h.fillOrderDisplayNames(orders)
	response.SuccessPage(c, orders, total, page, size)
}

// GetOrder 订单详情
func (h *ProductionHandler) GetOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order pm.ProductionOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}
	// 关联合同金额：BOM 清单页展示总金额用（一合同一生产订单）
	if order.ContractID > 0 {
		_ = h.db.Table("t_contract").Select("contract_amount").Where("id = ?", order.ContractID).Row().Scan(&order.ContractAmount)
	}
	// BOM 清单总金额：取生效份 BOM 的 total_amount（与 BOM 清单列表「金额」列同口径）
	_ = h.db.Table("t_bom_list").
		Select("COALESCE(total_amount, 0)").
		Where("production_order_id = ? AND del_flag = '0'", order.ID).
		Where("id = "+commonbom.EffectiveIDSQL("?"), order.ID).
		Row().Scan(&order.BomTotalAmount)
	// 切片是值拷贝，必须回写后返回 items[0]，否则中文名不会出现在详情响应里
	items := []pm.ProductionOrder{order}
	h.fillOrderDisplayNames(items)
	response.Success(c, items[0])
}

// fillOrderDisplayNames 填充展示用中文名（非表字段）：
// 创建人/审核人/技术员/生产负责人统一映射 bff_user.nick_name，避免前端直接露出 hc_admin 等账号。
// 优先级：ID 精确映射 > 账号映射 > 原值兜底（已写中文昵称的历史数据原样返回）。
func (h *ProductionHandler) fillOrderDisplayNames(orders []pm.ProductionOrder) {
	if len(orders) == 0 {
		return
	}
	ids := make([]int64, 0, len(orders)*3)
	names := make([]string, 0, len(orders)*4)
	for _, o := range orders {
		for _, id := range []int64{o.TechnicianID, o.ProductionManagerID, o.ReviewerID} {
			if id > 0 {
				ids = append(ids, id)
			}
		}
		for _, n := range []string{o.CreateBy, o.ReviewerName, o.TechnicianName, o.ProductionManagerName} {
			if n != "" {
				names = append(names, n)
			}
		}
	}
	byID, byName := h.userNicknames(ids, names)
	pick := func(id int64, name string) string {
		return nicknameOf(byID, byName, id, name)
	}
	for i := range orders {
		o := &orders[i]
		o.TechnicianDisplayName = pick(o.TechnicianID, o.TechnicianName)
		o.ProductionManagerDisplayName = pick(o.ProductionManagerID, o.ProductionManagerName)
		o.ReviewerDisplayName = pick(o.ReviewerID, o.ReviewerName)
		o.CreateByName = pick(0, o.CreateBy)
	}
}

// userNicknames 批量查 bff_user，返回「ID → 昵称」与「账号 → 昵称」两张映射表（无数据不报错）
func (h *ProductionHandler) userNicknames(ids []int64, names []string) (map[int64]string, map[string]string) {
	byID := make(map[int64]string, len(ids))
	byName := make(map[string]string, len(names))
	if len(ids) == 0 && len(names) == 0 {
		return byID, byName
	}
	var users []struct {
		ID       int64  `gorm:"column:id"`
		Username string `gorm:"column:username"`
		NickName string `gorm:"column:nick_name"`
	}
	q := h.db.Table("bff_user").Select("id, username, nick_name")
	switch {
	case len(ids) > 0 && len(names) > 0:
		q = q.Where("id IN ? OR username IN ?", ids, names)
	case len(ids) > 0:
		q = q.Where("id IN ?", ids)
	default:
		q = q.Where("username IN ?", names)
	}
	q.Find(&users)
	for _, u := range users {
		if u.NickName == "" {
			continue
		}
		byID[u.ID] = u.NickName
		byName[u.Username] = u.NickName
	}
	return byID, byName
}

// nicknameOf 按「ID > 账号 > 原值」取中文昵称，兼容 system 账号
func nicknameOf(byID map[int64]string, byName map[string]string, id int64, name string) string {
	if n := byID[id]; id > 0 && n != "" {
		return n
	}
	if n := byName[name]; name != "" && n != "" {
		return n
	}
	if strings.EqualFold(name, "system") {
		return "系统"
	}
	return name
}

// MyOrders 当前用户负责的订单（production_manager_id 过滤，默认 statusIn 3,4）
func (h *ProductionHandler) MyOrders(c *gin.Context) {
	uid, _ := currentUser(c)
	status := c.Query("status")
	searchValue := c.Query("searchValue")
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))

	var total int64
	var orders []pm.ProductionOrder
	query := h.db.Where("del_flag = 0 AND production_manager_id = ?", uid)
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	} else {
		query = query.Where("status IN ?", []string{"3", "4"})
	}
	if searchValue != "" {
		query = query.Where("(order_no LIKE ? OR product_name LIKE ?)", "%"+searchValue+"%", "%"+searchValue+"%")
	}
	query.Model(&pm.ProductionOrder{}).Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("create_time DESC").Find(&orders)
	h.fillOrderDisplayNames(orders)
	response.SuccessPage(c, orders, total, page, size)
}

// Statistics 统计（0待传BOM清单 4生产中 5已完成）
func (h *ProductionHandler) Statistics(c *gin.Context) {
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&pm.ProductionOrder{}).Where("del_flag = 0")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	var pending, inProgress, completed int64
	baseQuery().Where("status = ?", "0").Count(&pending)
	baseQuery().Where("status = ?", "4").Count(&inProgress)
	baseQuery().Where("status = ?", "5").Count(&completed)
	response.Success(c, gin.H{
		"pendingProductionCount": pending,
		"inProgressCount":        inProgress,
		"completedCount":         completed,
		"total":                  pending + inProgress + completed,
	})
}

// InProgress 生产中订单
func (h *ProductionHandler) InProgress(c *gin.Context) {
	var orders []pm.ProductionOrder
	query := h.db.Where("del_flag = 0 AND status = ?", "4")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&orders)
	h.fillOrderDisplayNames(orders)
	response.Success(c, orders)
}

// PendingConfirm 待确认订单（status=2 已审核待生产）
func (h *ProductionHandler) PendingConfirm(c *gin.Context) {
	var orders []pm.ProductionOrder
	query := h.db.Where("del_flag = 0 AND status = ?", "2")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&orders)
	h.fillOrderDisplayNames(orders)
	response.Success(c, orders)
}

// PendingProduction 待传BOM清单订单（status=0）
func (h *ProductionHandler) PendingProduction(c *gin.Context) {
	var orders []pm.ProductionOrder
	query := h.db.Where("del_flag = 0 AND status = ?", "0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&orders)
	h.fillOrderDisplayNames(orders)
	response.Success(c, orders)
}

// RelatedOutbounds 关联出库单
func (h *ProductionHandler) RelatedOutbounds(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order pm.ProductionOrder
	if err := h.db.Select("tenant_id").First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}
	var list []pm.OutboundOrder
	query := h.db.Where("production_order_id = ? AND del_flag = 0", id)
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, list)
}

// GenerateOrderNo 生成订单号（MO-yyyyMMdd-0001）
func (h *ProductionHandler) GenerateOrderNo(c *gin.Context) {
	dateStr := time.Now().Format("20060102")
	prefix := "MO-" + dateStr + "-"
	var maxSeq int
	var no string
	row := h.db.Model(&pm.ProductionOrder{}).
		Where("order_no LIKE ?", prefix+"%").
		Select("MAX(order_no)").
		Row()
	if row != nil {
		row.Scan(&no)
		if no != "" {
			if idx := strings.LastIndex(no, "-"); idx >= 0 {
				if n, err := strconv.Atoi(no[idx+1:]); err == nil {
					maxSeq = n
				}
			}
		}
	}
	orderNo := prefix + strconv.Itoa(maxSeq+1)
	response.Success(c, gin.H{"orderNo": orderNo})
}

// ---------- 写操作 ----------

// CreateOrder 创建订单（contractId / intentId 二选一必填）
func (h *ProductionHandler) CreateOrder(c *gin.Context) {
	var req pm.ProductionOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	hasContract := req.ContractID > 0
	hasIntent := req.IntentID > 0
	if !hasContract && !hasIntent {
		response.BadRequest(c, "请先关联合同或意向单（二选一必填）")
		return
	}
	if hasIntent && req.BizFlowID == "" {
		response.BadRequest(c, "意向单缺少业务流水号，无法关联")
		return
	}
	if req.OrderNo == "" {
		req.OrderNo = h.genOrderNo()
	}
	_, uname := currentUser(c)
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	req.CreateBy = uname
	req.Status = "0"
	req.DelFlag = "0"
	req.CompletionRate = 0
	req.CompletedQuantity = 0
	req.CreateTime = time.Now()
	req.UpdateTime = time.Now()
	if err := h.db.Create(&req).Error; err != nil {
		response.ServerError(c, "创建失败")
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{
		"id":              req.ID,
		"orderNo":         req.OrderNo,
		"bizFlowId":       req.BizFlowID,
		"pendingContract": hasIntent && !hasContract,
	})
}

func (h *ProductionHandler) genOrderNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "MO-" + dateStr + "-"
	var no string
	h.db.Model(&pm.ProductionOrder{}).
		Where("order_no LIKE ?", prefix+"%").
		Select("MAX(order_no)").Scan(&no)
	maxSeq := 0
	if no != "" {
		if idx := strings.LastIndex(no, "-"); idx >= 0 {
			if n, err := strconv.Atoi(no[idx+1:]); err == nil {
				maxSeq = n
			}
		}
	}
	return prefix + strconv.Itoa(maxSeq+1)
}

// UpdateOrder 更新订单
func (h *ProductionHandler) UpdateOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req pm.ProductionOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur pm.ProductionOrder
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	updates := map[string]interface{}{
		"contract_id":             req.ContractID,
		"contract_no":             req.ContractNo,
		"intent_id":               req.IntentID,
		"customer_name":           req.CustomerName,
		"product_name":            req.ProductName,
		"product_spec":            req.ProductSpec,
		"product_quantity":        req.ProductQuantity,
		"unit":                    req.Unit,
		"plan_start_date":         req.PlanStartDate,
		"plan_end_date":           req.PlanEndDate,
		"delivery_date":           req.DeliveryDate,
		"technician_id":           req.TechnicianID,
		"technician_name":         req.TechnicianName,
		"production_manager_id":   req.ProductionManagerID,
		"production_manager_name": req.ProductionManagerName,
		"remark":                  req.Remark,
		"update_time":             time.Now(),
	}
	if err := h.db.Model(&pm.ProductionOrder{}).Where("id = ?", id).Updates(updates).Error; err != nil {
		response.ServerError(c, "更新失败")
		return
	}
	response.Success(c, nil)
}

// ConfirmOrder 确认接收订单（status -> 2 待生产已审核）
func (h *ProductionHandler) ConfirmOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var order pm.ProductionOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	now := time.Now()
	h.db.Model(&pm.ProductionOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":        "2",
		"reviewer_id":   uid,
		"reviewer_name": name,
		"review_time":   now,
		"update_time":   now,
	})
	h.writeStatusLog(order, order.Status, "2", "订单确认", uid, name)
	response.Success(c, nil)
}

// StartOrder 开始生产（0/3 -> 4）
func (h *ProductionHandler) StartOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var order pm.ProductionOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	now := time.Now()
	h.db.Model(&pm.ProductionOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":            "4",
		"actual_start_date": now,
		"update_time":       now,
	})
	h.writeStatusLog(order, order.Status, "4", "开始生产", uid, name)
	response.Success(c, nil)
}

// CompleteOrder 完成生产（4 -> 5）
func (h *ProductionHandler) CompleteOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var order pm.ProductionOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	now := time.Now()
	h.db.Model(&pm.ProductionOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":             "5",
		"completion_rate":    100,
		"completed_quantity": order.ProductQuantity,
		"actual_end_date":    now,
		"update_time":        now,
	})
	h.writeStatusLog(order, order.Status, "5", "生产完成", uid, name)
	response.Success(c, nil)
}

// CancelOrder 取消订单（-> 9）
func (h *ProductionHandler) CancelOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, name := currentUser(c)
	var req struct {
		Remark string `json:"remark"`
	}
	c.ShouldBindJSON(&req)
	var order pm.ProductionOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	now := time.Now()
	h.db.Model(&pm.ProductionOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":      "9",
		"remark":      req.Remark,
		"update_time": now,
	})
	h.writeStatusLog(order, order.Status, "9", "取消订单: "+req.Remark, uid, name)
	response.Success(c, nil)
}

// UpdateProgress 更新生产进度（completedQuantity -> completionRate）
func (h *ProductionHandler) UpdateProgress(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		CompletedQuantity float64 `json:"completedQuantity"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var order pm.ProductionOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "生产订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	if req.CompletedQuantity < 0 {
		response.BadRequest(c, "完成数量不能小于0")
		return
	}
	// 完成上限/进度阈值 = BOM 构件理论总重（吨）；无构件数据时回退订单计划数量
	limitQty := order.ProductQuantity
	if ton := h.orderComponentWeightTon(id); ton > 0 {
		limitQty = ton
	}
	if limitQty <= 0 {
		response.BadRequest(c, "生产数量无效")
		return
	}
	if req.CompletedQuantity > limitQty {
		response.BadRequest(c, "完成数量不能超过构件总量")
		return
	}
	rate := req.CompletedQuantity * 100 / limitQty
	h.db.Model(&pm.ProductionOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"completion_rate":    rate,
		"completed_quantity": req.CompletedQuantity,
		"update_time":        time.Now(),
	})
	response.SuccessMsg(c, "更新成功", gin.H{
		"completedQuantity": req.CompletedQuantity,
		"completionRate":    rate,
	})
}

// ---------- 构件 ----------

// OrderBomStats 订单 BOM 构件汇总（构件行数/总件数/理论总重），生产数量与进度口径来源
func (h *ProductionHandler) OrderBomStats(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order pm.ProductionOrder
	if err := h.db.Select("tenant_id").First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}
	var rows int64
	var qty float64
	var weightKg float64
	if err := h.db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id AND b.del_flag = '0'").
		Where("b.production_order_id = ? AND d.detail_type = '1'", id).
		Where("b.id = "+commonbom.EffectiveIDSQL("?"), id).
		Select("COUNT(*), COALESCE(SUM(d.required_quantity), 0), COALESCE(SUM(d.total_weight), 0)").
		Row().Scan(&rows, &qty, &weightKg); err != nil {
		log.Printf("[OrderBomStats] 构件汇总查询失败 orderID=%d err=%v", id, err)
		response.Error(c, 500, "构件汇总查询失败")
		return
	}
	response.Success(c, gin.H{
		"componentRows":      rows,
		"componentQty":       qty,
		"componentWeightKg":  weightKg,
		"componentWeightTon": weightKg / 1000,
	})
}

// orderComponentWeightTon 订单 BOM 构件理论总重（吨），进度口径辅助（无构件数据返回 0）
// 只取生效份，避免多份 BOM 时分母翻倍。
// 保留 2 位小数：t_production_order.product_quantity 为 decimal(10,2)，
// 若这里返回 3 位小数，前端按展示值（如 410.47）提交进度会被后端以 410.465 判超量而拒绝。
func (h *ProductionHandler) orderComponentWeightTon(orderID int64) float64 {
	var ton float64
	h.db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id AND b.del_flag = '0'").
		Where("b.production_order_id = ? AND d.detail_type = '1'", orderID).
		Where("b.id = "+commonbom.EffectiveIDSQL("?"), orderID).
		Select("COALESCE(SUM(d.total_weight), 0) / 1000").Row().Scan(&ton)
	return math.Round(ton*100) / 100
}

// Components 订单构件列表（statusFilter: ALL/NOT_INBOUND/WAREHOUSED/SHIPPED 等，keyword 模糊搜索）
// 仅返回构件行（detail_type IS NULL/”/'1'），原料行（detail_type='2'）不在此展示
func (h *ProductionHandler) Components(c *gin.Context) {
	orderID, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	statusFilter := c.DefaultQuery("statusFilter", "UNFINISHED")
	keyword := c.Query("keyword")

	var order pm.ProductionOrder
	if err := h.db.Select("tenant_id").First(&order, orderID).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}

	query := h.db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id").
		Where("b.production_order_id = ? AND b.del_flag = 0", orderID).
		// 只展生效份：重复导入会让工人接单列表同一构件出现两行，勾选装车时易重复计数
		Where("b.id = "+commonbom.EffectiveIDSQL("?"), orderID).
		Where("(d.detail_type IS NULL OR d.detail_type = '' OR d.detail_type = '1')")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("b.tenant_id = ?", tid)
	}
	switch statusFilter {
	case "NOT_INBOUND":
		// 未入库：待生产/中间态/返工均在内
		query = query.Where("(d.construction_status IS NULL OR d.construction_status = '' OR d.construction_status NOT IN ('WAREHOUSED','SHIPPED'))")
	case "UNFINISHED":
		query = query.Where("(d.construction_status IS NULL OR d.construction_status = '' OR d.construction_status != 'SHIPPED')")
	case "ALL":
		// 不过滤
	default:
		query = query.Where("d.construction_status = ?", statusFilter)
	}
	if keyword != "" {
		query = query.Where("(d.product_name LIKE ? OR d.material_code LIKE ?)", "%"+keyword+"%", "%"+keyword+"%")
	}
	var details []pm.BomDetail
	query.Order("d.sort_order ASC, d.id ASC").Find(&details)
	fillComponentInboundQty(h.db, details)
	h.fillComponentOperatorNames(details)
	response.Success(c, details)
}

// fillComponentOperatorNames 把构件当前操作员映射成中文昵称（只改响应值，不回写库）
func (h *ProductionHandler) fillComponentOperatorNames(details []pm.BomDetail) {
	if len(details) == 0 {
		return
	}
	ids := make([]int64, 0, len(details))
	names := make([]string, 0, len(details))
	for _, d := range details {
		if d.CurrentOperatorID > 0 {
			ids = append(ids, d.CurrentOperatorID)
		}
		if d.CurrentOperatorName != "" {
			names = append(names, d.CurrentOperatorName)
		}
	}
	byID, byName := h.userNicknames(ids, names)
	for i := range details {
		details[i].CurrentOperatorName = nicknameOf(byID, byName, details[i].CurrentOperatorID, details[i].CurrentOperatorName)
	}
}

// personName 单个用户中文昵称（写流转记录用，查不到回退账号）
func (h *ProductionHandler) personName(uid int64, name string) string {
	byID, byName := h.userNicknames([]int64{uid}, []string{name})
	return nicknameOf(byID, byName, uid, name)
}

// BomMaterials 订单生效 BOM 的原料行（detail_type='2'），与构件表配套展示 Excel 导入的提料单数据
func (h *ProductionHandler) BomMaterials(c *gin.Context) {
	orderID, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	keyword := c.Query("keyword")

	var order pm.ProductionOrder
	if err := h.db.Select("tenant_id").First(&order, orderID).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}

	query := h.db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id").
		Where("b.production_order_id = ? AND b.del_flag = 0", orderID).
		// 只展生效份，避免重复导入时同一原料出现两行
		Where("b.id = "+commonbom.EffectiveIDSQL("?"), orderID).
		Where("d.detail_type = '2'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("b.tenant_id = ?", tid)
	}
	if keyword != "" {
		query = query.Where("(d.product_name LIKE ? OR d.material_code LIKE ? OR d.specification LIKE ?)",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	var details []pm.BomDetail
	query.Order("d.sort_order ASC, d.id ASC").Find(&details)
	response.Success(c, details)
}

// fillComponentInboundQty 给构件行填充生产入库支数账（入库页据此显示「已入 x / 需求 y 支」与可入剩余）。
//
// 口径与 warehouse 侧 componentInboundQty 完全一致：「明细即账」，从 t_inbound_order_detail 按
// bom_detail_id 实时聚合，不在 t_bom_detail 上读冗余列；一次查询同时拿到两个口径：
//
//	reserved 已占用（入库单 status!=9，含待审核/待确认）—— 防止同一批构件重复提交超量
//	confirmed 已确认（入库单 status=2）—— 驱动构件置位与订单进度
//
// 只计 bom_detail_id>0 的按构件明细，所以 PC 代录入的旧吨单与领料用的原料行都不会混进来。
func fillComponentInboundQty(db *gorm.DB, details []pm.BomDetail) {
	if len(details) == 0 {
		return
	}
	ids := make([]int64, 0, len(details))
	for _, d := range details {
		ids = append(ids, d.ID)
	}
	var rows []struct {
		BomDetailID int64   `gorm:"column:bom_detail_id"`
		Reserved    float64 `gorm:"column:reserved"`
		Confirmed   float64 `gorm:"column:confirmed"`
	}
	if err := db.Table("t_inbound_order_detail d").
		Joins("JOIN t_inbound_order o ON o.id = d.inbound_order_id").
		Where("d.bom_detail_id IN ? AND o.inbound_type = '6' AND o.status != '9' AND o.del_flag = '0'", ids).
		Select("d.bom_detail_id, COALESCE(SUM(d.inbound_quantity), 0) AS reserved, " +
			"COALESCE(SUM(CASE WHEN o.status = '2' THEN d.inbound_quantity ELSE 0 END), 0) AS confirmed").
		Group("d.bom_detail_id").Scan(&rows).Error; err != nil {
		return
	}
	reserved := make(map[int64]float64, len(rows))
	confirmed := make(map[int64]float64, len(rows))
	for _, r := range rows {
		reserved[r.BomDetailID] = r.Reserved
		confirmed[r.BomDetailID] = r.Confirmed
	}
	for i := range details {
		details[i].InboundQuantity = confirmed[details[i].ID]
		details[i].ReservedQuantity = reserved[details[i].ID]
		left := details[i].RequiredQuantity - details[i].ReservedQuantity
		if left < 0 {
			left = 0 // 异常超量不报负数剩余，避免前端 +/- 控件报错
		}
		details[i].RemainingQuantity = left
	}
}

// ComponentDetail 构件详情 + 流转历史
func (h *ProductionHandler) ComponentDetail(c *gin.Context) {
	detailID, _ := strconv.ParseInt(c.Param("detailId"), 10, 64)
	detail, ok := h.loadComponent(c, detailID)
	if !ok {
		response.Error(c, 500, "构件不存在或无权访问")
		return
	}
	var history []pm.BomDetailProgress
	h.db.Where("bom_detail_id = ?", detailID).Order("operate_time DESC").Find(&history)
	// 流转记录里的操作员也映射成中文昵称（历史数据可能存的是账号）
	ids := make([]int64, 0, len(history))
	names := make([]string, 0, len(history))
	for _, p := range history {
		if p.OperatorID > 0 {
			ids = append(ids, p.OperatorID)
		}
		if p.OperatorName != "" {
			names = append(names, p.OperatorName)
		}
	}
	byID, byName := h.userNicknames(ids, names)
	for i := range history {
		history[i].OperatorName = nicknameOf(byID, byName, history[i].OperatorID, history[i].OperatorName)
	}
	response.Success(c, gin.H{
		"detail":  detail,
		"history": history,
	})
}

// 主流水线状态机：PENDING → CUTTING → ASSEMBLING → WELDING → PAINTING → WAREHOUSED → SHIPPED；REWORK 从切割重新来
var nextComponentStatus = map[string]string{
	"PENDING":    "CUTTING",
	"CUTTING":    "ASSEMBLING",
	"ASSEMBLING": "WELDING",
	"WELDING":    "PAINTING",
	"PAINTING":   "WAREHOUSED",
	"WAREHOUSED": "SHIPPED",
	"REWORK":     "CUTTING",
}

// AdvanceComponent 推进构件状态至下一阶段
func (h *ProductionHandler) AdvanceComponent(c *gin.Context) {
	detailID, _ := strconv.ParseInt(c.Param("detailId"), 10, 64)
	uid, name := currentUser(c)
	var req struct {
		Remark string `json:"remark"`
	}
	c.ShouldBindJSON(&req)

	detail, ok := h.loadComponent(c, detailID)
	if !ok {
		response.Error(c, 500, "构件不存在或无权访问")
		return
	}
	curStatus := detail.ConstructionStatus
	if curStatus == "" {
		curStatus = "PENDING"
	}
	if curStatus == "SHIPPED" {
		response.BadRequest(c, "该构件已出库完成，无法再推进")
		return
	}
	nextStatus, ok := nextComponentStatus[curStatus]
	if !ok {
		response.BadRequest(c, "当前状态「"+curStatus+"」不支持推进")
		return
	}
	now := time.Now()
	// 操作员落中文昵称，避免 App/PC 流转历史直接露出账号
	displayName := h.personName(uid, name)
	// 1. 写流转记录
	h.db.Create(&pm.BomDetailProgress{
		BomDetailID:  detailID,
		FromStatus:   curStatus,
		ToStatus:     nextStatus,
		OperatorID:   uid,
		OperatorName: displayName,
		OperateTime:  now,
		Remark:       req.Remark,
	})
	// 2. 更新构件状态
	h.db.Model(&pm.BomDetail{}).Where("id = ?", detailID).Updates(map[string]interface{}{
		"construction_status":   nextStatus,
		"current_operator_id":   uid,
		"current_operator_name": displayName,
		"last_progress_time":    now,
	})
	// 3. 返回最新详情
	var latest pm.BomDetail
	h.db.First(&latest, detailID)
	response.SuccessMsg(c, "推进成功", gin.H{
		"detail":     latest,
		"fromStatus": curStatus,
		"toStatus":   nextStatus,
	})
}

// ReworkComponent 构件返工登记（-> REWORK，rework_count+1）
func (h *ProductionHandler) ReworkComponent(c *gin.Context) {
	detailID, _ := strconv.ParseInt(c.Param("detailId"), 10, 64)
	uid, name := currentUser(c)
	var req struct {
		Remark string `json:"remark"`
	}
	c.ShouldBindJSON(&req)
	if strings.TrimSpace(req.Remark) == "" {
		response.BadRequest(c, "请填写返工原因")
		return
	}

	detail, ok := h.loadComponent(c, detailID)
	if !ok {
		response.Error(c, 500, "构件不存在或无权访问")
		return
	}
	curStatus := detail.ConstructionStatus
	if curStatus == "" {
		curStatus = "PENDING"
	}
	if curStatus == "PENDING" {
		response.BadRequest(c, "该构件尚未开工，无需返工")
		return
	}
	if curStatus == "REWORK" {
		response.BadRequest(c, "该构件已处于返工状态")
		return
	}
	now := time.Now()
	// 操作员落中文昵称，避免 App/PC 流转历史直接露出账号
	displayName := h.personName(uid, name)
	// 1. 写流转记录
	h.db.Create(&pm.BomDetailProgress{
		BomDetailID:  detailID,
		FromStatus:   curStatus,
		ToStatus:     "REWORK",
		OperatorID:   uid,
		OperatorName: displayName,
		OperateTime:  now,
		Remark:       req.Remark,
	})
	// 2. 更新构件状态（rework_count+1）
	h.db.Model(&pm.BomDetail{}).Where("id = ?", detailID).Updates(map[string]interface{}{
		"construction_status":   "REWORK",
		"current_operator_id":   uid,
		"current_operator_name": displayName,
		"last_progress_time":    now,
		"rework_count":          gorm.Expr("rework_count + 1"),
	})
	var latest pm.BomDetail
	h.db.First(&latest, detailID)
	response.SuccessMsg(c, "返工登记成功", gin.H{
		"detail":     latest,
		"fromStatus": curStatus,
		"toStatus":   "REWORK",
	})
}

// ---------- 构件租户校验 ----------

// loadComponent 加载构件并校验所属 BOM 的租户归属（不存在或越权返回 false）
func (h *ProductionHandler) loadComponent(c *gin.Context, detailID int64) (pm.BomDetail, bool) {
	var detail pm.BomDetail
	if err := h.db.First(&detail, detailID).Error; err != nil {
		return detail, false
	}
	var bom pm.BomList
	if err := h.db.Select("tenant_id").First(&bom, detail.BomID).Error; err != nil {
		return detail, false
	}
	return detail, tenant.TenantAccessible(c, bom.TenantID)
}

// ---------- 状态日志 ----------

func (h *ProductionHandler) writeStatusLog(order pm.ProductionOrder, oldStatus, newStatus, remark string, uid int64, name string) {
	_ = h.db.Create(&pm.ProductionOrderStatusLog{
		ProductionOrderID: order.ID,
		OrderNo:           order.OrderNo,
		OldStatus:         oldStatus,
		NewStatus:         newStatus,
		OperatorID:        uid,
		OperatorName:      name,
		OperationTime:     time.Now(),
		OperationRemark:   remark,
	}).Error
}
