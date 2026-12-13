package handler

import (
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	pur "github.com/snowflake/erp/services/purchase/model"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

// PurchaseHandler 采购管理（对齐微信小程序 /wechat/purchaseOrder|purchaseRequest|supplier 接口）
type PurchaseHandler struct {
	db *gorm.DB
}

func NewPurchaseHandler(db *gorm.DB) *PurchaseHandler {
	return &PurchaseHandler{db: db}
}

func (h *PurchaseHandler) RegisterRoutes(rg *gin.RouterGroup) {
	// 采购订单（注意：静态路径必须在 /orders/:id 之前注册）
	rg.GET("/orders/statistics", h.OrderStatistics)
	rg.GET("/orders/generateNo", h.GenerateOrderNo)
	rg.GET("/orders", h.ListOrders)
	rg.GET("/orders/:id/logs", h.OrderLogs)
	rg.GET("/orders/:id", h.GetOrder)
	rg.POST("/orders", h.CreateOrder)
	rg.PUT("/orders/:id", h.UpdateOrder)
	rg.DELETE("/orders/:id", h.DeleteOrder)
	rg.PUT("/orders/:id/approve", h.ApproveOrder)
	rg.PUT("/orders/:id/reject", h.RejectOrder)
	rg.PUT("/orders/:id/confirm", h.ConfirmOrder)
	rg.PUT("/orders/:id/cancel", h.CancelOrder)
	// 供应商
	rg.GET("/suppliers/statistics", h.SupplierStatistics)
	rg.GET("/suppliers/options", h.SupplierOptions)
	rg.GET("/suppliers", h.ListSuppliers)
	rg.GET("/suppliers/:id", h.GetSupplier)
	rg.POST("/suppliers", h.CreateSupplier)
	rg.PUT("/suppliers/:id", h.UpdateSupplier)
	rg.PUT("/suppliers/:id/reset-password", h.ResetSupplierPassword)
	rg.DELETE("/suppliers/:id", h.DeleteSupplier)
	// 采购申请
	rg.GET("/requests/statistics", h.RequestStatistics)
	rg.GET("/requests/generateNo", h.GenerateRequestNo)
	rg.GET("/requests", h.ListRequests)
	rg.GET("/requests/:id", h.GetRequest)
	rg.POST("/requests", h.CreateRequest)
	rg.PUT("/requests/:id/approve", h.ApproveRequest)
	// 拆单（缺料→申请→自动拆单→订单下发供应商）
	h.RegisterSplitRoutes(rg)
	// 物料-供应商映射（拆单自动分配的数据基础）
	h.RegisterMaterialSupplierRoutes(rg)
}

// RegisterRootRoutes 注册顶层路由（兼容 APP 端无 /api/purchase 前缀的 /suppliers 调用，
// 网关将 /suppliers 前缀转发到本服务时路径保持不变）
func (h *PurchaseHandler) RegisterRootRoutes(r *gin.Engine) {
	suppliers := r.Group("/suppliers")
	suppliers.GET("/statistics", h.SupplierStatistics)
	suppliers.GET("/options", h.SupplierOptions)
	suppliers.GET("", h.ListSuppliers)
	suppliers.GET("/:id", h.GetSupplier)
	suppliers.POST("", h.CreateSupplier)
	suppliers.PUT("/:id", h.UpdateSupplier)
	suppliers.PUT("/:id/reset-password", h.ResetSupplierPassword)
	suppliers.DELETE("/:id", h.DeleteSupplier)
}

// ---------- 用户上下文（网关注入） ----------

func currentUser(c *gin.Context) (int64, string) {
	uid, _ := strconv.ParseInt(c.GetHeader("X-User-Id"), 10, 64)
	return uid, c.GetHeader("X-User-Name")
}

// resolveRequestUserNames 申请人/审核人统一映射 bff_user.nick_name。
// 历史单据存的是登录账号（如 hc_admin），列表与详情直接展示会露出英文账号；
// 按 ID 优先、账号次之的顺序取中文昵称，查不到时保留原值。
func (h *PurchaseHandler) resolveRequestUserNames(reqs ...*pur.PurchaseRequest) {
	if len(reqs) == 0 {
		return
	}
	ids := make([]int64, 0, len(reqs)*2)
	usernames := make([]string, 0, len(reqs)*2)
	for _, r := range reqs {
		if r.ApplicantID != nil && *r.ApplicantID > 0 {
			ids = append(ids, *r.ApplicantID)
		}
		if r.ReviewerID != nil && *r.ReviewerID > 0 {
			ids = append(ids, *r.ReviewerID)
		}
		if r.ApplicantName != "" {
			usernames = append(usernames, r.ApplicantName)
		}
		if r.ReviewerName != "" {
			usernames = append(usernames, r.ReviewerName)
		}
	}
	type userName struct {
		ID       int64  `gorm:"column:id"`
		Username string `gorm:"column:username"`
		NickName string `gorm:"column:nick_name"`
	}
	var rows []userName
	q := h.db.Table("bff_user").Select("id, username, nick_name")
	switch {
	case len(ids) > 0 && len(usernames) > 0:
		q = q.Where("id IN ? OR username IN ?", ids, usernames)
	case len(ids) > 0:
		q = q.Where("id IN ?", ids)
	default:
		q = q.Where("username IN ?", usernames)
	}
	q.Scan(&rows)
	byID := make(map[int64]string, len(rows))
	byName := make(map[string]string, len(rows))
	for _, u := range rows {
		if u.NickName == "" {
			continue
		}
		byID[u.ID] = u.NickName
		byName[u.Username] = u.NickName
	}
	nameOf := func(id *int64, fallback string) string {
		if id != nil {
			if n := byID[*id]; n != "" {
				return n
			}
		}
		if n := byName[fallback]; n != "" {
			return n
		}
		return fallback
	}
	for _, r := range reqs {
		r.ApplicantName = nameOf(r.ApplicantID, r.ApplicantName)
		r.ReviewerName = nameOf(r.ReviewerID, r.ReviewerName)
	}
}

// displayName 当前操作人的中文昵称，查不到时回落到网关注入的账号名。
// 订单 reviewer_name / 日志 operator_name 存的都是展示名，避免再写入 hc_admin 这类英文账号。
func (h *PurchaseHandler) displayName(c *gin.Context) string {
	uid, uname := currentUser(c)
	var nick string
	if uid > 0 {
		h.db.Table("bff_user").Select("nick_name").Where("id = ?", uid).Scan(&nick)
	}
	if nick == "" && uname != "" {
		h.db.Table("bff_user").Select("nick_name").Where("username = ?", uname).Scan(&nick)
	}
	if nick != "" {
		return nick
	}
	return uname
}

// resolveOrderUserNames 订单审核人/取消人/创建人 + 操作日志记录人统一映射 bff_user.nick_name。
// 历史单据与日志存的是登录账号（如 hc_purchase），直接展示会露出英文账号；
// 按 ID 优先、账号次之取中文昵称，查不到时保留原值。
func (h *PurchaseHandler) resolveOrderUserNames(orders ...*pur.PurchaseOrder) {
	if len(orders) == 0 {
		return
	}
	ids := make([]int64, 0, len(orders)*4)
	usernames := make([]string, 0, len(orders)*4)
	for _, o := range orders {
		if o.ReviewerID != nil && *o.ReviewerID > 0 {
			ids = append(ids, *o.ReviewerID)
		}
		if o.ReviewerName != "" {
			usernames = append(usernames, o.ReviewerName)
		}
		if o.CancelBy != "" {
			usernames = append(usernames, o.CancelBy)
		}
		if o.CreateBy != "" {
			usernames = append(usernames, o.CreateBy)
		}
		for _, l := range o.Logs {
			if l.OperatorID != nil && *l.OperatorID > 0 {
				ids = append(ids, *l.OperatorID)
			}
			if l.OperatorName != "" {
				usernames = append(usernames, l.OperatorName)
			}
		}
	}
	if len(ids) == 0 && len(usernames) == 0 {
		return
	}
	type userName struct {
		ID       int64  `gorm:"column:id"`
		Username string `gorm:"column:username"`
		NickName string `gorm:"column:nick_name"`
	}
	var rows []userName
	q := h.db.Table("bff_user").Select("id, username, nick_name")
	switch {
	case len(ids) > 0 && len(usernames) > 0:
		q = q.Where("id IN ? OR username IN ?", ids, usernames)
	case len(ids) > 0:
		q = q.Where("id IN ?", ids)
	default:
		q = q.Where("username IN ?", usernames)
	}
	q.Scan(&rows)
	byID := make(map[int64]string, len(rows))
	byName := make(map[string]string, len(rows))
	for _, u := range rows {
		if u.NickName == "" {
			continue
		}
		byID[u.ID] = u.NickName
		byName[u.Username] = u.NickName
	}
	// 供应商端账号（如 hc_supplier）不在 bff_user，落 t_supplier 显示供应商名称
	if len(usernames) > 0 {
		var suppliers []struct {
			Account      string `gorm:"column:account"`
			SupplierName string `gorm:"column:supplier_name"`
		}
		h.db.Table("t_supplier").Select("account, supplier_name").Where("account IN ?", usernames).Scan(&suppliers)
		for _, s := range suppliers {
			if s.Account != "" && s.SupplierName != "" && byName[s.Account] == "" {
				byName[s.Account] = s.SupplierName
			}
		}
	}
	nameOf := func(id *int64, fallback string) string {
		if id != nil {
			if n := byID[*id]; n != "" {
				return n
			}
		}
		if n := byName[fallback]; n != "" {
			return n
		}
		return fallback
	}
	for _, o := range orders {
		o.ReviewerName = nameOf(o.ReviewerID, o.ReviewerName)
		o.CancelBy = nameOf(nil, o.CancelBy)
		o.CreateBy = nameOf(nil, o.CreateBy)
		for i := range o.Logs {
			o.Logs[i].OperatorName = nameOf(o.Logs[i].OperatorID, o.Logs[i].OperatorName)
		}
	}
}

// docTenantID PC 代录类建单的租户归属。
//
// BodyTenantID 在超管不传 tenantId 时回落到默认租户 1，而物料/供应商/仓库这些主数据
// 全挂在具体租户下：单据落进租户 1，本租户的列表看不到，后续送货、入库、对账整条链
// 都接不上。所以超管没显式选租户时按业务锚点（供应商 / 生产订单 / 物料）定租户。
// 普通用户由 BodyTenantID 强制本租户，锚点不参与，写不进别人的账。
func docTenantID(c *gin.Context, bodyTenantID int64, anchors ...int64) int64 {
	if bodyTenantID > 0 {
		return tenant.BodyTenantID(c, bodyTenantID)
	}
	tid := tenant.BodyTenantID(c, 0)
	if _, enforce := tenant.FromRequest(c); enforce {
		return tid
	}
	for _, a := range anchors {
		if a > 0 {
			return a
		}
	}
	return tid
}

// pluckTenantOf 取一行业务锚点的归属租户（查不到返回 0，表示该锚点不可用）
func pluckTenantOf(db *gorm.DB, table string, where string, args ...interface{}) int64 {
	var tid int64
	db.Table(table).Where(where, args...).Limit(1).Pluck("tenant_id", &tid)
	return tid
}

// ---------- 采购订单 ----------

// ListOrders 采购订单列表（status 过滤 + keyword 搜索 + 分页）
func (h *PurchaseHandler) ListOrders(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	status := c.Query("status")
	keyword := c.Query("keyword")
	searchValue := c.Query("searchValue")

	var total int64
	var list []pur.PurchaseOrder
	query := h.db.Where("del_flag = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if keyword != "" {
		query = query.Where("(order_no LIKE ? OR supplier_name LIKE ?)", "%"+keyword+"%", "%"+keyword+"%")
	} else if searchValue != "" {
		query = query.Where("(order_no LIKE ? OR supplier_name LIKE ?)", "%"+searchValue+"%", "%"+searchValue+"%")
	}
	query.Model(&pur.PurchaseOrder{}).Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("create_time DESC").Find(&list)
	ptrs := make([]*pur.PurchaseOrder, 0, len(list))
	for i := range list {
		ptrs = append(ptrs, &list[i])
	}
	h.resolveOrderUserNames(ptrs...)
	response.SuccessPage(c, list, total, page, size)
}

// GetOrder 采购订单详情（含明细 + 日志）
func (h *PurchaseHandler) GetOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order pur.PurchaseOrder
	if err := h.db.Where("del_flag = 0").First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}
	var items []pur.PurchaseOrderItem
	h.db.Where("order_id = ?", id).Order("id ASC").Find(&items)
	var logs []pur.PurchaseOrderLog
	h.db.Where("order_id = ?", id).Order("operation_time DESC").Find(&logs)
	order.DetailList = items
	order.Logs = logs
	// 审核人/操作日志记录人统一显示中文昵称（历史数据存的是登录账号）
	h.resolveOrderUserNames(&order)
	response.Success(c, order)
}

// OrderStatistics 采购订单统计
func (h *PurchaseHandler) OrderStatistics(c *gin.Context) {
	var total, pending, approved, rejected, processing, partial, completed, cancelled int64
	base := func() *gorm.DB {
		q := h.db.Model(&pur.PurchaseOrder{}).Where("del_flag = 0")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	base().Count(&total)
	base().Where("status = ?", "0").Count(&pending)
	base().Where("status = ?", "1").Count(&approved)
	base().Where("status = ?", "2").Count(&rejected)
	base().Where("status IN ?", []string{"3", "4", "5"}).Count(&processing)
	base().Where("status = ?", "4").Count(&partial)
	base().Where("status = ?", "6").Count(&completed)
	base().Where("status = ?", "9").Count(&cancelled)
	response.Success(c, gin.H{
		"total": total, "pending": pending, "approved": approved, "rejected": rejected,
		"processing": processing, "partialReceived": partial, "completed": completed, "cancelled": cancelled,
	})
}

// OrderLogs 采购订单操作日志
func (h *PurchaseHandler) OrderLogs(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order pur.PurchaseOrder
	if err := h.db.Select("tenant_id").First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}
	var logs []pur.PurchaseOrderLog
	h.db.Where("order_id = ?", id).Order("operation_time DESC").Find(&logs)
	order.Logs = logs
	h.resolveOrderUserNames(&order)
	response.Success(c, logs)
}

// GenerateOrderNo 生成订单编号 PO-YYYYMMDD-XXX
func (h *PurchaseHandler) GenerateOrderNo(c *gin.Context) {
	date := time.Now().Format("20060102")
	var count int64
	h.db.Model(&pur.PurchaseOrder{}).Where("order_no LIKE ?", "PO-"+date+"-%").Count(&count)
	response.Success(c, "PO-"+date+"-"+padNum(count+1))
}

// CreateOrder 创建采购订单（含明细）
func (h *PurchaseHandler) CreateOrder(c *gin.Context) {
	var req struct {
		OrderNo              string                  `json:"orderNo"`
		TenantID             int64                   `json:"tenantId"` // PC 代录：超管显式指定归属租户
		PurchaseRequestID    *int64                  `json:"purchaseRequestId"`
		SupplierID           int64                   `json:"supplierId"`
		SupplierName         string                  `json:"supplierName"`
		OrderDate            *time.Time              `json:"orderDate"`
		ExpectedDeliveryDate *time.Time              `json:"expectedDeliveryDate"`
		TotalAmount          float64                 `json:"totalAmount"`
		PaymentMethod        string                  `json:"paymentMethod"`
		PaymentTerms         string                  `json:"paymentTerms"`
		DeliveryAddress      string                  `json:"deliveryAddress"`
		ContactPerson        string                  `json:"contactPerson"`
		ContactPhone         string                  `json:"contactPhone"`
		Remark               string                  `json:"remark"`
		DetailList           []pur.PurchaseOrderItem `json:"detailList"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.OrderNo == "" {
		req.OrderNo = "PO-" + time.Now().Format("20060102") + "-" + padNum(nowCount(h.db, "t_purchase_order", "PO-")+1)
	}
	uid, uname := currentUser(c)
	now := time.Now()
	// 租户锚点：供应商归属租户。超管没选租户时靠它落对账，否则订单会建到默认租户 1 上
	supTenant := pluckTenantOf(h.db, "t_supplier", "id = ? AND del_flag = 0", req.SupplierID)
	order := pur.PurchaseOrder{
		TenantID: docTenantID(c, req.TenantID, supTenant),
		OrderNo:  req.OrderNo, PurchaseRequestID: req.PurchaseRequestID,
		SupplierID: req.SupplierID, SupplierName: req.SupplierName,
		OrderDate: req.OrderDate, ExpectedDeliveryDate: req.ExpectedDeliveryDate,
		TotalAmount: req.TotalAmount, PaymentMethod: req.PaymentMethod, PaymentTerms: req.PaymentTerms,
		DeliveryAddress: req.DeliveryAddress, ContactPerson: req.ContactPerson, ContactPhone: req.ContactPhone,
		Remark: req.Remark, Status: "0", DelFlag: "0",
		CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
	}
	items := make([]pur.PurchaseOrderItem, 0, len(req.DetailList))
	var total float64
	for _, it := range req.DetailList {
		amount := it.UnitPrice * it.OrderQuantity
		total += amount
		items = append(items, pur.PurchaseOrderItem{
			MaterialID: it.MaterialID, MaterialName: it.MaterialName, Specification: it.Specification,
			Unit: it.Unit, OrderQuantity: it.OrderQuantity, UnitPrice: it.UnitPrice,
			UnitWeight: it.UnitWeight, TotalWeight: it.TotalWeight,
			Amount: amount, DeliveryStatus: "0", CreateTime: now, UpdateTime: now, Remark: it.Remark,
			PendingQuantity: it.OrderQuantity, // 待发数量初始=订单数量，发货时逐步扣减
		})
	}
	if req.TotalAmount > 0 {
		order.TotalAmount = req.TotalAmount
	} else {
		order.TotalAmount = total
	}
	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&order).Error; err != nil {
			return err
		}
		for i := range items {
			items[i].OrderID = order.ID
		}
		if len(items) > 0 {
			if err := tx.Create(&items).Error; err != nil {
				return err
			}
		}
		// 记录创建日志
		if uname != "" {
			tx.Create(&pur.PurchaseOrderLog{
				OrderID: order.ID, OrderNo: order.OrderNo,
				OperationType: "CREATE", OperationContent: "创建采购订单",
				OldStatus: "-", NewStatus: "0", OperatorID: &uid, OperatorName: uname, OperationTime: now,
			})
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "创建失败: "+err.Error())
		return
	}
	response.Success(c, order)
}

// UpdateOrder 更新采购订单
func (h *PurchaseHandler) UpdateOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req pur.PurchaseOrder
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur pur.PurchaseOrder
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	_, uname := currentUser(c)
	updates := map[string]interface{}{
		"supplier_id": req.SupplierID, "supplier_name": req.SupplierName,
		"total_amount": req.TotalAmount, "payment_method": req.PaymentMethod,
		"payment_terms": req.PaymentTerms, "delivery_address": req.DeliveryAddress,
		"contact_person": req.ContactPerson, "contact_phone": req.ContactPhone,
		"expected_delivery_date": req.ExpectedDeliveryDate,
		"remark":                 req.Remark, "update_by": uname, "update_time": time.Now(),
	}
	h.db.Model(&pur.PurchaseOrder{}).Where("id = ?", id).Updates(updates)
	response.Success(c, nil)
}

// DeleteOrder 删除采购订单（逻辑删除）
func (h *PurchaseHandler) DeleteOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur pur.PurchaseOrder
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	h.db.Model(&pur.PurchaseOrder{}).Where("id = ?", id).Update("del_flag", "1")
	response.Success(c, nil)
}

// ApproveOrder 审核通过
func (h *PurchaseHandler) ApproveOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uid, _ := currentUser(c)
	uname := h.displayName(c)
	now := time.Now()
	var order pur.PurchaseOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	// 仅待审核订单可审核通过（前端旧入口/直接调接口都防，避免把已到货订单改回已审核）
	if order.Status != "0" {
		response.BadRequest(c, "当前订单状态不可审核")
		return
	}
	h.db.Model(&pur.PurchaseOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": "1", "reviewer_id": uid, "reviewer_name": uname, "review_time": now,
	})
	h.addLog(c, id, order.OrderNo, "REVIEW", "审核通过", order.Status, "1", uname)
	response.Success(c, nil)
}

// RejectOrder 审核驳回
func (h *PurchaseHandler) RejectOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Remark string `json:"remark"`
	}
	c.ShouldBindJSON(&req)
	uid, _ := currentUser(c)
	uname := h.displayName(c)
	now := time.Now()
	var order pur.PurchaseOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	if order.Status != "0" {
		response.BadRequest(c, "当前订单状态不可驳回")
		return
	}
	h.db.Model(&pur.PurchaseOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": "2", "reviewer_id": uid, "reviewer_name": uname, "review_time": now, "review_remark": req.Remark,
	})
	h.addLog(c, id, order.OrderNo, "REJECT", "审核驳回: "+req.Remark, order.Status, "2", uname)
	response.Success(c, nil)
}

// ConfirmOrder 确认订单（已审核 → 执行中）
func (h *PurchaseHandler) ConfirmOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	uname := h.displayName(c)
	var order pur.PurchaseOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	// 仅「1 已审核」可进入执行中。4 部分到货 / 5 全部到货 是入库推进后的状态，
	// 再次确认执行会把到货进度回退成执行中，必须拦截（前端旧入口 + 直接调接口都防）
	if order.Status != "1" {
		response.BadRequest(c, "当前订单状态不可确认执行")
		return
	}
	h.db.Model(&pur.PurchaseOrder{}).Where("id = ?", id).Update("status", "3")
	h.addLog(c, id, order.OrderNo, "CONFIRM", "确认订单，开始执行", order.Status, "3", uname)
	response.Success(c, nil)
}

// CancelOrder 取消订单
func (h *PurchaseHandler) CancelOrder(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Reason string `json:"reason"`
	}
	c.ShouldBindJSON(&req)
	uname := h.displayName(c)
	now := time.Now()
	var order pur.PurchaseOrder
	if err := h.db.First(&order, id).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权操作该订单")
		return
	}
	// 可取消：0 待审核 / 1 已审核 / 3 执行中。4 部分到货 / 5 全部到货 已有入库数据，
	// 6 已完成 / 9 已取消 为终态，均不允许再取消（前端隐藏入口 + 接口拦截）
	if order.Status != "0" && order.Status != "1" && order.Status != "3" {
		response.BadRequest(c, "当前订单状态不可取消")
		return
	}
	h.db.Model(&pur.PurchaseOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": "9", "cancel_reason": req.Reason, "cancel_by": uname, "cancel_time": now,
	})
	h.addLog(c, id, order.OrderNo, "CANCEL", "取消订单: "+req.Reason, order.Status, "9", uname)
	response.Success(c, nil)
}

func (h *PurchaseHandler) addLog(c *gin.Context, orderID int64, orderNo, opType, content, oldStatus, newStatus, operator string) {
	var uid int64
	if id := c.GetHeader("X-User-Id"); id != "" {
		uid, _ = strconv.ParseInt(id, 10, 64)
	}
	h.db.Create(&pur.PurchaseOrderLog{
		OrderID: orderID, OrderNo: orderNo, OperationType: opType, OperationContent: content,
		OldStatus: oldStatus, NewStatus: newStatus, OperatorID: &uid, OperatorName: operator,
		OperationTime: time.Now(),
	})
}

// ---------- 供应商 ----------

// ListSuppliers 供应商列表（status 过滤 + keyword 搜索 + 分页）
func (h *PurchaseHandler) ListSuppliers(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	status := c.Query("status")
	keyword := c.Query("keyword")
	searchValue := c.Query("searchValue")

	var total int64
	var list []pur.Supplier
	query := h.db.Where("del_flag = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if keyword != "" {
		query = query.Where("(supplier_name LIKE ? OR contact_person LIKE ? OR contact_phone LIKE ?)",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	} else if searchValue != "" {
		query = query.Where("(supplier_name LIKE ? OR contact_person LIKE ? OR contact_phone LIKE ?)",
			"%"+searchValue+"%", "%"+searchValue+"%", "%"+searchValue+"%")
	}
	query.Model(&pur.Supplier{}).Count(&total)
	// 合作中（status=1）的靠前显示，其余按创建时间倒序
	query.Offset((page - 1) * size).Limit(size).Order("(status = '1') DESC, create_time DESC").Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

// GetSupplier 供应商详情
func (h *PurchaseHandler) GetSupplier(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var supplier pur.Supplier
	if err := h.db.Where("del_flag = 0").First(&supplier, id).Error; err != nil {
		response.Error(c, 500, "供应商不存在")
		return
	}
	if !tenant.TenantAccessible(c, supplier.TenantID) {
		response.Forbidden(c, "无权访问该供应商")
		return
	}
	response.Success(c, supplier)
}

// SupplierStatistics 供应商统计
func (h *PurchaseHandler) SupplierStatistics(c *gin.Context) {
	var total, active, inactive int64
	base := func() *gorm.DB {
		q := h.db.Model(&pur.Supplier{}).Where("del_flag = 0")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	base().Count(&total)
	base().Where("status = ?", "1").Count(&active)
	base().Where("status = ?", "0").Count(&inactive)
	response.Success(c, gin.H{"total": total, "active": active, "inactive": inactive})
}

// SupplierOptions 供应商选项（下拉用）
func (h *PurchaseHandler) SupplierOptions(c *gin.Context) {
	var list []pur.Supplier
	query := h.db.Where("del_flag = 0 AND status = '1'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("sort_order ASC").Find(&list)
	options := make([]gin.H, 0, len(list))
	for _, s := range list {
		options = append(options, gin.H{"id": s.ID, "supplierName": s.SupplierName, "contactPerson": s.ContactPerson, "contactPhone": s.ContactPhone, "tenantId": s.TenantID})
	}
	response.Success(c, options)
}

// CreateSupplier 新增供应商
func (h *PurchaseHandler) CreateSupplier(c *gin.Context) {
	var req pur.Supplier
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	_, uname := currentUser(c)
	now := time.Now()
	// 登录账号查重（供应商门户登录按 account 精确匹配）
	if req.Account != "" {
		var cnt int64
		h.db.Model(&pur.Supplier{}).Where("account = ?", req.Account).Count(&cnt)
		if cnt > 0 {
			response.BadRequest(c, "登录账号已存在")
			return
		}
	}
	if req.SupplierCode == "" {
		req.SupplierCode = "SUP-" + time.Now().Format("20060102") + "-" + padNum(nowCount(h.db, "t_supplier", "SUP-")+1)
	}
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	req.Status = "1"
	req.DelFlag = "0"
	req.CreateBy = uname
	req.CreateTime = now
	req.UpdateBy = uname
	req.UpdateTime = now
	h.db.Create(&req)
	response.Success(c, req)
}

// UpdateSupplier 修改供应商
func (h *PurchaseHandler) UpdateSupplier(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req pur.Supplier
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur pur.Supplier
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "供应商不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该供应商")
		return
	}
	_, uname := currentUser(c)
	req.UpdateBy = uname
	req.UpdateTime = time.Now()
	updates := map[string]interface{}{
		"supplier_name": req.SupplierName, "contact_person": req.ContactPerson,
		"contact_phone": req.ContactPhone, "contact_mobile": req.ContactMobile,
		"contact_email": req.ContactEmail, "contact_address": req.ContactAddress,
		"province": req.Province, "city": req.City, "district": req.District,
		"main_products": req.MainProducts, "payment_terms": req.PaymentTerms,
		"delivery_cycle": req.DeliveryCycle, "settlement_method": req.SettlementMethod,
		"credit_score": req.CreditScore, "credit_level": req.CreditLevel,
		"status": req.Status, "remark": req.Remark,
		"update_by": uname, "update_time": time.Now(),
	}
	// 登录账号仅在非空时更新，避免覆盖已有账号
	if req.Account != "" {
		var cnt int64
		h.db.Model(&pur.Supplier{}).Where("account = ? AND id != ?", req.Account, id).Count(&cnt)
		if cnt > 0 {
			response.BadRequest(c, "登录账号已存在")
			return
		}
		updates["account"] = req.Account
	}
	h.db.Model(&pur.Supplier{}).Where("id = ?", id).Updates(updates)
	response.Success(c, nil)
}

// ResetSupplierPassword 设置/重置供应商登录账号与密码（供应商门户 /supplier/login 使用）
func (h *PurchaseHandler) ResetSupplierPassword(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var body struct {
		Account  string `json:"account"`
		Password string `json:"password"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur pur.Supplier
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "供应商不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该供应商")
		return
	}
	account := strings.TrimSpace(body.Account)
	if account == "" {
		response.BadRequest(c, "登录账号不能为空")
		return
	}
	if len([]rune(account)) < 2 || len([]rune(account)) > 50 {
		response.BadRequest(c, "账号长度必须在2到50个字符之间")
		return
	}
	if len([]rune(body.Password)) < 6 || len([]rune(body.Password)) > 20 {
		response.BadRequest(c, "密码长度必须在6到20个字符之间")
		return
	}
	// 账号查重（排除自身）
	var cnt int64
	h.db.Model(&pur.Supplier{}).Where("account = ? AND id != ?", account, id).Count(&cnt)
	if cnt > 0 {
		response.BadRequest(c, "登录账号已存在")
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(body.Password), bcrypt.DefaultCost)
	if err != nil {
		response.Error(c, 500, "系统繁忙，请稍后再试")
		return
	}
	now := time.Now()
	// 同时解锁账户（account_status 归 0）并记录密码更新时间
	if err := h.db.Model(&pur.Supplier{}).Where("id = ?", id).Updates(map[string]interface{}{
		"account":         account,
		"password":        string(hash),
		"account_status":  "0",
		"pwd_update_date": now,
		"update_time":     now,
	}).Error; err != nil {
		response.Error(c, 500, "操作失败，请稍后再试")
		return
	}
	response.Success(c, nil)
}

// DeleteSupplier 删除供应商（逻辑删除）
func (h *PurchaseHandler) DeleteSupplier(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur pur.Supplier
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "供应商不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该供应商")
		return
	}
	h.db.Model(&pur.Supplier{}).Where("id = ?", id).Update("del_flag", "1")
	response.Success(c, nil)
}

// ---------- 采购申请 ----------

// ListRequests 采购申请列表（status 过滤 + 分页）
func (h *PurchaseHandler) ListRequests(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	status := c.Query("status")
	keyword := c.Query("keyword")

	var total int64
	var list []pur.PurchaseRequest
	query := h.db.Where("del_flag = 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if keyword != "" {
		query = query.Where("(request_no LIKE ? OR production_order_no LIKE ? OR applicant_name LIKE ? OR applicant_id IN (SELECT id FROM bff_user WHERE nick_name LIKE ?))",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Model(&pur.PurchaseRequest{}).Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("create_time DESC").Find(&list)
	ptrs := make([]*pur.PurchaseRequest, len(list))
	for i := range list {
		ptrs[i] = &list[i]
	}
	h.resolveRequestUserNames(ptrs...)
	response.SuccessPage(c, list, total, page, size)
}

// GetRequest 采购申请详情（含明细）
func (h *PurchaseHandler) GetRequest(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req pur.PurchaseRequest
	if err := h.db.Where("del_flag = 0").First(&req, id).Error; err != nil {
		response.Error(c, 500, "采购申请不存在")
		return
	}
	if !tenant.TenantAccessible(c, req.TenantID) {
		response.Forbidden(c, "无权访问该采购申请")
		return
	}
	var items []pur.PurchaseRequestItem
	h.db.Where("request_id = ?", id).Order("sort_order ASC, id ASC").Find(&items)
	req.DetailList = items
	h.resolveRequestUserNames(&req)
	response.Success(c, req)
}

// RequestStatistics 采购申请统计
func (h *PurchaseHandler) RequestStatistics(c *gin.Context) {
	var total, pending, approved, rejected, converted int64
	base := func() *gorm.DB {
		q := h.db.Model(&pur.PurchaseRequest{}).Where("del_flag = 0")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	base().Count(&total)
	base().Where("status = ?", "0").Count(&pending)
	base().Where("status = ?", "1").Count(&approved)
	base().Where("status = ?", "2").Count(&rejected)
	base().Where("status = ?", "3").Count(&converted)
	response.Success(c, gin.H{
		"total": total, "pending": pending, "approved": approved,
		"rejected": rejected, "converted": converted,
	})
}

// GenerateRequestNo 生成申请编号 PR-YYYYMMDD-XXX
func (h *PurchaseHandler) GenerateRequestNo(c *gin.Context) {
	date := time.Now().Format("20060102")
	var count int64
	h.db.Model(&pur.PurchaseRequest{}).Where("request_no LIKE ?", "PR-"+date+"-%").Count(&count)
	response.Success(c, "PR-"+date+"-"+padNum(count+1))
}

// CreateRequest 创建采购申请（含明细）
func (h *PurchaseHandler) CreateRequest(c *gin.Context) {
	var req struct {
		ProductionOrderNo string                    `json:"productionOrderNo"`
		TenantID          int64                     `json:"tenantId"` // PC 代录：超管显式指定归属租户
		Priority          string                    `json:"priority"`
		EstimatedAmount   float64                   `json:"estimatedAmount"`
		Remark            string                    `json:"remark"`
		DetailList        []pur.PurchaseRequestItem `json:"detailList"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.Priority == "" {
		req.Priority = "0"
	}
	uid, uname := currentUser(c)
	now := time.Now()
	requestNo := "PR-" + now.Format("20060102") + "-" + padNum(nowCount(h.db, "t_purchase_request", "PR-")+1)

	// 租户锚点：优先关联的生产订单，没有就按第一条能查到的物料；都不识别时回落调用方租户
	anchor := pluckTenantOf(h.db, "t_production_order", "order_no = ? AND del_flag = '0'", req.ProductionOrderNo)
	if anchor == 0 {
		for _, it := range req.DetailList {
			if it.MaterialID == nil || *it.MaterialID <= 0 {
				continue
			}
			if mt := pluckTenantOf(h.db, "t_material", "id = ?", *it.MaterialID); mt > 0 {
				anchor = mt
				break
			}
		}
	}

	request := pur.PurchaseRequest{
		TenantID:  docTenantID(c, req.TenantID, anchor),
		RequestNo: requestNo, ProductionOrderNo: req.ProductionOrderNo,
		RequestType: "2", // 手动申请：列表「来源」列按中文展示，不能沿用默认值 1（自动生成）
		Priority:    req.Priority, EstimatedAmount: req.EstimatedAmount, Remark: req.Remark,
		Status: "0", DelFlag: "0",
		ApplicantID: &uid, ApplicantName: uname, ApplicationDate: &now,
		CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
	}
	items := make([]pur.PurchaseRequestItem, 0, len(req.DetailList))
	var totalQty float64
	for i, it := range req.DetailList {
		amount := it.EstimatedPrice * it.RequiredQuantity
		if it.EstimatedAmount > 0 {
			amount = it.EstimatedAmount
		}
		totalQty += it.RequiredQuantity
		items = append(items, pur.PurchaseRequestItem{
			RequestNo: requestNo, MaterialID: it.MaterialID, MaterialName: it.MaterialName, MaterialCode: it.MaterialCode,
			Specification: it.Specification, Unit: it.Unit, RequiredQuantity: it.RequiredQuantity,
			EstimatedPrice: it.EstimatedPrice, EstimatedAmount: amount, Status: "0",
			SortOrder: i + 1, Remark: it.Remark,
		})
	}
	request.TotalItems = len(items)
	request.TotalQuantity = totalQty

	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&request).Error; err != nil {
			return err
		}
		for i := range items {
			items[i].RequestID = request.ID
		}
		if len(items) > 0 {
			if err := tx.Create(&items).Error; err != nil {
				return err
			}
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "创建失败: "+err.Error())
		return
	}
	response.Success(c, request)
}

// ApproveRequest 审核采购申请
func (h *PurchaseHandler) ApproveRequest(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Status string `json:"status"`
		Remark string `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.Status == "" {
		req.Status = "1"
	}
	_, uname := currentUser(c)
	now := time.Now()
	var cur pur.PurchaseRequest
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "采购申请不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该采购申请")
		return
	}
	h.db.Model(&pur.PurchaseRequest{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": req.Status, "reviewer_name": uname, "review_time": now, "review_remark": req.Remark,
	})
	response.Success(c, nil)
}

// ---------- 工具 ----------

func padNum(n int64) string {
	s := strconv.FormatInt(n, 10)
	for len(s) < 3 {
		s = "0" + s
	}
	return s
}

func nowCount(db *gorm.DB, table, prefix string) int64 {
	date := time.Now().Format("20060102")
	var count int64
	var field string
	switch table {
	case "t_purchase_order":
		field = "order_no"
	case "t_purchase_request":
		field = "request_no"
	default:
		field = "supplier_code"
	}
	db.Table(table).Where(field+" LIKE ?", prefix+date+"-%").Count(&count)
	return count
}

var _ = strings.TrimSpace
