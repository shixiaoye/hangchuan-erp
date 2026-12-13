package handler

import (
	"encoding/json"
	"fmt"
	"math"
	"math/rand"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	biz "github.com/snowflake/erp/services/business/model"
	"gorm.io/gorm"
)

// DashboardStats 仪表盘统计数据
// 业务统计口径：合同/客户/跟进/生产订单（生产订单状态与 production 服务 Statistics 一致：0=待生产 4=生产中 5=已完成）
type DashboardStats struct {
	FollowUpCount          int64   `json:"followUpCount"`
	TodayFollowUpCount     int64   `json:"todayFollowUpCount"`
	ContractCount          int64   `json:"contractCount"`
	ContractAmount         float64 `json:"contractAmount"`
	IntentCount            int64   `json:"intentCount"`
	CustomerCount          int64   `json:"customerCount"`
	ProductionOrderCount   int64   `json:"productionOrderCount"`
	PendingProductionCount int64   `json:"pendingProductionCount"`
	InProgressCount        int64   `json:"inProgressCount"`
	CompletedCount         int64   `json:"completedCount"`
}

// StatusCount 跟进状态计数
type StatusCount struct {
	FollowUp  int64 `json:"followUp"`
	Intention int64 `json:"intention"`
	Success   int64 `json:"success"`
	Total     int64 `json:"total"`
}

type BusinessHandler struct {
	db *gorm.DB
}

func NewBusinessHandler(db *gorm.DB) *BusinessHandler {
	return &BusinessHandler{db: db}
}

// requestUserID 从网关注入的请求头获取当前用户 ID
func requestUserID(c *gin.Context) int64 {
	uid, _ := strconv.ParseInt(c.GetHeader("X-User-Id"), 10, 64)
	return uid
}

// isReviewer 判断当前用户是否为合同审核人（管理员）
// 超管：角色键 admin（APP）/ S（PC）；租户管理员：tenant_admin 或 tenant_* 自定义角色
func isReviewer(c *gin.Context) bool {
	rolesRaw := c.GetHeader("X-User-Roles")
	if rolesRaw == "" {
		return false
	}
	var roles []string
	if err := json.Unmarshal([]byte(rolesRaw), &roles); err != nil {
		return false
	}
	for _, r := range roles {
		if r == "admin" || r == "S" || r == "tenant_admin" || strings.HasPrefix(r, "tenant_") {
			return true
		}
	}
	return false
}

// canLoginApp 判断用户是否能登录指定端：allowed_apps 含该端，或持有管理员角色
// （admin / tenant_*）。口径与 auth.isAllowedApp 一致，用于限定跟进转移/指派人。
func (h *BusinessHandler) canLoginApp(userID int64, app string) bool {
	var u struct {
		RoleIDs     string `gorm:"column:role_ids"`
		AllowedApps string `gorm:"column:allowed_apps"`
	}
	err := h.db.Table("bff_user").
		Select("COALESCE(role_ids,'') AS role_ids, COALESCE(allowed_apps,'') AS allowed_apps").
		Where("id = ?", userID).Scan(&u).Error
	if err != nil {
		return false
	}
	for _, a := range strings.Split(u.AllowedApps, ",") {
		if strings.TrimSpace(a) == app {
			return true
		}
	}
	var ids []int64
	for _, s := range strings.Split(u.RoleIDs, ",") {
		if id, err := strconv.ParseInt(strings.TrimSpace(s), 10, 64); err == nil {
			ids = append(ids, id)
		}
	}
	if len(ids) == 0 {
		return false
	}
	var cnt int64
	h.db.Table("bff_role").Where("id IN ? AND (role_key = 'admin' OR role_key LIKE 'tenant_%')", ids).Count(&cnt)
	return cnt > 0
}

func (h *BusinessHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/customers", h.ListCustomers)
	rg.GET("/customers/all", h.ListAllCustomers)
	rg.GET("/customers/:id", h.GetCustomer)
	rg.POST("/customers", h.CreateCustomer)
	rg.PUT("/customers/:id", h.UpdateCustomer)
	rg.DELETE("/customers/:id", h.DeleteCustomer)
	rg.GET("/customers/key-companies", h.ListKeyCompanies)
	rg.GET("/contracts", h.ListContracts)
	rg.GET("/contracts/:id", h.GetContract)
	rg.POST("/contracts", h.CreateContract)
	rg.PUT("/contracts/:id", h.UpdateContract)
	rg.DELETE("/contracts/:id", h.DeleteContract)
	rg.POST("/contracts/:id/review", h.ReviewContract)
	rg.POST("/contracts/:id/files", h.CreateContractFile)
	rg.GET("/contracts/:id/payments", h.ListContractPayments)
	rg.POST("/contracts/:id/payments", h.CreateContractPayment)
	rg.DELETE("/payments/:paymentId", h.DeleteContractPayment)
	rg.GET("/follow-ups", h.ListFollowUps)
	rg.POST("/follow-ups", h.CreateFollowUp)
	rg.POST("/follow-ups/:id/contents", h.AddFollowContent)
	rg.PUT("/follow-ups/:id", h.UpdateFollowUp)
	rg.DELETE("/follow-ups/:id", h.DeleteFollowUp)
	rg.GET("/follow-ups/today", h.ListTodayFollowUps)
	rg.GET("/follow-ups/status-count", h.GetFollowUpStatusCount)
	rg.GET("/follow-ups/:id", h.GetFollowUp)
	rg.GET("/follow-ups/:id/users", h.GetFollowUpUsers)
	rg.POST("/follow-ups/assign", h.SaveFollowUser)
	rg.PUT("/follow-ups/:id/transfer", h.TransferFollowOwner)
	rg.POST("/follow-ups/amount", h.UpdateFollowAmount)
	rg.GET("/follow-ups/:id/amount-history", h.GetAmountHistory)
	rg.GET("/finance/stats", h.GetFinanceStats)
	rg.GET("/users", h.ListUsers)
	rg.GET("/intents", h.ListIntents)
	rg.POST("/intents/list", h.ListIntentsPage)
	rg.GET("/intents/pending-count", h.GetIntentPendingCount)
	rg.GET("/intents/:id", h.GetIntent)
	rg.POST("/intents", h.CreateIntent)
	rg.PUT("/intents/:id", h.UpdateIntent)
	rg.GET("/dashboard/stats", h.GetDashboardStats)
	rg.GET("/dashboard/day-task", h.GetDayTask)
	rg.GET("/dashboard/mon-performance", h.GetMonPerformance)
	rg.GET("/dashboard/performance", h.GetPerformance)
}

// ========== 客户管理 ==========

// ListCustomers 客户列表：临近生日优先（按距生日天数升序），其余按创建时间降序
func (h *BusinessHandler) ListCustomers(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	keyword := c.Query("keyword")
	var total int64
	var list []biz.BizCustomer
	query := h.db.Where("is_delete = 0")
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if keyword != "" {
		query = query.Where("company_name LIKE ? OR company_contact LIKE ? OR contact_mobile LIKE ?",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Model(&biz.BizCustomer{}).Count(&total)
	// 距下一个生日天数（兼容 2004-12-12 / 12-16 / datetime 三种格式；无效或缺失按 9999 排最后）
	birthdayOrder := "COALESCE(DATEDIFF(IF(STR_TO_DATE(CONCAT(YEAR(CURDATE()), '-', RIGHT(SUBSTRING_INDEX(contact_birthday, ' ', 1), 5)), '%Y-%m-%d') < CURDATE(), DATE_ADD(STR_TO_DATE(CONCAT(YEAR(CURDATE()), '-', RIGHT(SUBSTRING_INDEX(contact_birthday, ' ', 1), 5)), '%Y-%m-%d'), INTERVAL 1 YEAR), STR_TO_DATE(CONCAT(YEAR(CURDATE()), '-', RIGHT(SUBSTRING_INDEX(contact_birthday, ' ', 1), 5)), '%Y-%m-%d')), CURDATE()), 9999)"
	query.Offset((page - 1) * size).Limit(size).Order(birthdayOrder + " ASC, create_time DESC").Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

// ListAllCustomers 获取所有客户（用于下拉选择）
func (h *BusinessHandler) ListAllCustomers(c *gin.Context) {
	var list []biz.BizCustomer
	query := h.db.Where("is_delete = 0")
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("company_type DESC, create_time DESC").Find(&list)
	response.Success(c, list)
}

func (h *BusinessHandler) GetCustomer(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cus biz.BizCustomer
	if err := h.db.First(&cus, id).Error; err != nil {
		response.Error(c, 500, "客户不存在")
		return
	}
	// 租户数据隔离：非超级管理员只能查看本租户客户
	if !tenant.TenantAccessible(c, cus.TenantID) {
		response.Forbidden(c, "无权限查看该客户")
		return
	}
	response.Success(c, cus)
}

func (h *BusinessHandler) CreateCustomer(c *gin.Context) {
	var req biz.BizCustomer
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}
	// 必填校验：APP 新增/编辑客户都带全量字段，空值会写出 name/phone 为空的脏数据
	if strings.TrimSpace(req.CustomerName) == "" {
		response.BadRequest(c, "客户名称不能为空")
		return
	}
	if strings.TrimSpace(req.Contact) == "" {
		response.BadRequest(c, "联系人不能为空")
		return
	}
	if strings.TrimSpace(req.Phone) == "" {
		response.BadRequest(c, "联系电话不能为空")
		return
	}
	now := time.Now()
	req.CreateTime = now
	req.IsDelete = 0
	// 租户归属：超级管理员可指定，其他用户强制请求租户
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	// 从请求头获取用户 ID
	if uidStr := c.GetHeader("X-User-Id"); uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			req.UserID = uid
		}
	}
	if err := h.db.Create(&req).Error; err != nil {
		response.Error(c, 500, "客户创建失败: "+err.Error())
		return
	}
	response.Success(c, req)
}

func (h *BusinessHandler) UpdateCustomer(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur biz.BizCustomer
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "客户不存在")
		return
	}
	// 租户数据隔离：只能修改本租户客户
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权限修改该客户")
		return
	}
	// 全部用指针区分“未传”与“传空值”：APP 编辑页会提交全量字段，但接口层必须允许部分更新，
	// 否则一次只改地址的 PUT 会把发票/收货/财务信息全部清空
	var req struct {
		CustomerName     *string `json:"customerName"`
		Contact          *string `json:"contact"`
		Phone            *string `json:"phone"`
		Address          *string `json:"address"`
		CompanyType      *int    `json:"companyType"`
		CompanyEmail     *string `json:"companyEmail"`
		ContactBirthday  *string `json:"contactBirthday"`
		ContactHobby     *string `json:"contactHobby"`
		ContactTags      *string `json:"contactTags"`
		InvoiceCompany   *string `json:"invoiceCompany"`
		InvoiceNumber    *string `json:"invoiceNumber"`
		InvoiceBank      *string `json:"invoiceBank"`
		InvoiceBankNum   *string `json:"invoiceBankNum"`
		InvoiceMobile    *string `json:"invoiceMobile"`
		InvoiceAddress   *string `json:"invoiceAddress"`
		ReceivingPerson  *string `json:"receivingPerson"`
		ReceivingMobile  *string `json:"receivingMobile"`
		ReceivingAddress *string `json:"receivingAddress"`
		FinancialPerson  *string `json:"financialPerson"`
		FinancialMobile  *string `json:"financialMobile"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}

	updates := map[string]interface{}{"update_time": time.Now()}
	put := func(col string, v *string) {
		if v != nil {
			updates[col] = strings.TrimSpace(*v)
		}
	}
	put("company_name", req.CustomerName)
	put("company_contact", req.Contact)
	put("contact_mobile", req.Phone)
	put("company_address", req.Address)
	put("company_email", req.CompanyEmail)
	put("contact_birthday", req.ContactBirthday)
	put("contact_hobby", req.ContactHobby)
	put("contact_tags", req.ContactTags)
	put("invoice_company", req.InvoiceCompany)
	put("invoice_number", req.InvoiceNumber)
	put("invoice_bank", req.InvoiceBank)
	put("invoice_bank_num", req.InvoiceBankNum)
	put("invoice_mobile", req.InvoiceMobile)
	put("invoice_address", req.InvoiceAddress)
	put("receiving_person", req.ReceivingPerson)
	put("receiving_mobile", req.ReceivingMobile)
	put("receiving_address", req.ReceivingAddress)
	put("financial_person", req.FinancialPerson)
	put("financial_mobile", req.FinancialMobile)
	if req.CompanyType != nil {
		updates["company_type"] = *req.CompanyType
	}

	// 只对“显式传了”的必填字段做非空校验，部分更新不会被误拦
	for _, check := range []struct {
		col string
		msg string
	}{
		{"company_name", "客户名称不能为空"},
		{"company_contact", "联系人不能为空"},
		{"contact_mobile", "联系电话不能为空"},
	} {
		if v, ok := updates[check.col]; ok && strings.TrimSpace(v.(string)) == "" {
			response.BadRequest(c, check.msg)
			return
		}
	}

	if err := h.db.Model(&biz.BizCustomer{}).Where("id = ?", id).Updates(updates).Error; err != nil {
		response.Error(c, 500, "客户修改失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

func (h *BusinessHandler) DeleteCustomer(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur biz.BizCustomer
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "客户不存在")
		return
	}
	// 租户数据隔离：只能删除本租户客户
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权限删除该客户")
		return
	}
	now := time.Now()
	h.db.Model(&biz.BizCustomer{}).Where("id = ?", id).Updates(map[string]interface{}{
		"is_delete":   1,
		"delete_time": now,
	})
	response.Success(c, nil)
}

// ContractListRow 合同列表查询结果行
type ContractListRow struct {
	ID             int64      `json:"id"`
	TenantID       int64      `json:"tenantId"`
	ContractNo     string     `json:"contractNo"`
	ContractName   string     `json:"contractName"`
	CustomerID     int64      `json:"customerId"`
	CustomerName   string     `json:"customerName"`
	Amount         float64    `json:"amount"`
	ContractDate   *time.Time `json:"contractDate"`
	StartDate      *time.Time `json:"startDate"`
	EndDate        *time.Time `json:"endDate"`
	DeliveryDate   *time.Time `json:"deliveryDate"`
	ContactName    string     `json:"contactName"`
	ContactMobile  string     `json:"contactMobile"`
	Status         int        `json:"status"`
	Remark         string     `json:"remark"`
	CreateTime     time.Time  `json:"createTime"`
	FollowUserName string     `json:"followUserName"`
	CompanyName    string     `json:"companyName"`
	FileCount      int        `json:"fileCount"`
	IsLocked       int        `json:"isLocked"`
}

// ContractFile 合同文件
type ContractFile struct {
	ID         int64  `gorm:"column:id" json:"id"`
	FileName   string `gorm:"column:file_name" json:"fileName"`
	FilePath   string `gorm:"column:file_path" json:"filePath"`
	ContractID int    `gorm:"column:contract_id" json:"contractId"`
}

func (ContractFile) TableName() string {
	return "t_contract_file"
}

// ContractDetail 合同详情（含跟进人、文件列表）
type ContractDetail struct {
	ID              int64          `json:"id"`
	ContractNo      string         `json:"contractNo"`
	ContractName    string         `json:"contractName"`
	CustomerID      int64          `json:"customerId"`
	CustomerName    string         `json:"customerName"`
	CompanyName     string         `json:"companyName"`
	Amount          float64        `json:"amount"`
	PaidAmount      float64        `json:"paidAmount"`
	UnpaidAmount    float64        `json:"unpaidAmount"`
	ContractDate    *time.Time     `json:"contractDate"`
	StartDate       *time.Time     `json:"startDate"`
	EndDate         *time.Time     `json:"endDate"`
	DeliveryDate    *time.Time     `json:"deliveryDate"`
	DeliveryAddress string         `json:"deliveryAddress"`
	ContactName     string         `json:"contactName"`
	ContactMobile   string         `json:"contactMobile"`
	Status          int            `json:"status"`
	Remark          string         `json:"remark"`
	ReviewRemark    string         `json:"reviewRemark"`
	FollowTitle     string         `json:"followTitle"`
	FollowUserName  string         `json:"followUserName"`
	FollowUserID    int64          `json:"followUserId"`
	FollowID        int64          `json:"followId"`
	IsLocked        int            `json:"isLocked"`
	CreateTime      time.Time      `json:"createTime"`
	Files           []ContractFile `json:"files"`
}

// ========== 合同管理 ==========

func (h *BusinessHandler) ListContracts(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	queryStr := c.Query("query")
	statusStr := c.Query("status")
	customerID := c.Query("customerId")

	var total int64
	var list []ContractListRow

	// 构建筛选条件（在独立的查询链上应用，避免 Count 的 Statement 副作用影 响列表查询）
	applyFilters := func(tx *gorm.DB) *gorm.DB {
		if queryStr != "" {
			like := "%" + queryStr + "%"
			tx = tx.Where("(c.contract_name LIKE ? OR c.contact_name LIKE ? OR c.contract_no LIKE ?)", like, like, like)
		}
		if statusStr != "" {
			status, _ := strconv.Atoi(statusStr)
			// status=0（待审核）是合法筛选值，不能跳过
			if status >= 0 {
				tx = tx.Where("c.status = ?", status)
			}
		}
		if customerID != "" {
			tx = tx.Where("c.customer_id = ?", customerID)
		}
		// 租户数据隔离：超级管理员可看全部（或按 query tenantId），其他用户强制本租户
		if tid, enforce := tenant.FromRequest(c); enforce {
			tx = tx.Where("c.tenant_id = ?", tid)
		}
		// 租户隔离：非审核人只能看到自己名下的合同
		if !isReviewer(c) {
			tx = tx.Where("c.follow_user_id = ?", requestUserID(c))
		}
		return tx
	}

	// 计数（独立查询链，无需 Select 和 Joins）
	countTx := applyFilters(h.db.Table("t_contract c").Where("c.is_delete = 0"))
	countTx.Count(&total)

	// 列表查询（完全独立的查询链）
	listTx := h.db.Table("t_contract c").
		Select(`c.id, c.tenant_id, c.contract_no, c.contract_name, c.customer_id, COALESCE(NULLIF(c.customer_name, ''), co.company_name, '') AS customer_name,
			c.contract_amount AS amount, c.contract_date, c.start_date, c.end_date, c.delivery_date,
			COALESCE(c.contact_name,'') AS contact_name,
			COALESCE(c.contact_mobile,'') AS contact_mobile, c.status, COALESCE(c.remark,'') AS remark,
			c.create_time, c.is_locked,
			COALESCE(u.nick_name,'') AS follow_user_name,
			COALESCE(co.company_name,'') AS company_name,
			(SELECT COUNT(*) FROM t_contract_file cf WHERE cf.contract_id = c.id) AS file_count`).
		Joins("LEFT JOIN bff_user u ON c.follow_user_id = u.id").
		Joins("LEFT JOIN t_company co ON c.customer_id = co.id").
		Where("c.is_delete = 0")
	listTx = applyFilters(listTx)

	listTx.Offset((page - 1) * size).Limit(size).Order("c.create_time DESC").Scan(&list)
	if list == nil {
		list = []ContractListRow{}
	}
	response.SuccessPage(c, list, total, page, size)
}

func (h *BusinessHandler) GetContract(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)

	var ct biz.BizContract
	if err := h.db.First(&ct, id).Error; err != nil {
		response.Error(c, 500, "合同不存在")
		return
	}
	// 租户数据隔离：非超级管理员只能查看本租户合同
	if !tenant.TenantAccessible(c, ct.TenantID) {
		response.Forbidden(c, "无权限查看该合同")
		return
	}
	// 租户隔离：非审核人只能查看自己名下的合同
	if !isReviewer(c) && ct.FollowUserID != requestUserID(c) {
		response.Forbidden(c, "无权限查看该合同")
		return
	}

	// 查询跟进人信息
	var followUserName string
	var followUserID int64
	var followID int64
	h.db.Table("bff_user").Where("id = ?", ct.FollowUserID).Select("nick_name").Take(&followUserName)
	followUserID = ct.FollowUserID

	// 客户名称：合同表未冗余存储时从公司表兜底查询
	customerName := ct.CustomerName
	companyName := ct.CompanyName
	if customerName == "" || companyName == "" {
		var cn string
		h.db.Table("t_company").Where("id = ?", ct.CustomerID).Select("company_name").Take(&cn)
		if customerName == "" {
			customerName = cn
		}
		if companyName == "" {
			companyName = cn
		}
	}

	// 获取合同关联的跟进记录ID（优先从合同字段获取，兜底查询最新跟进）
	if ct.FollowID > 0 {
		followID = ct.FollowID
	} else {
		h.db.Table("t_follow").Where("company_id = ? AND is_delete = 0", ct.CustomerID).
			Order("create_time DESC").Limit(1).Select("id").Take(&followID)
	}

	// 查询跟进标题（合同字段为空时从t_follow表获取）
	followTitle := ct.FollowTitle
	if followTitle == "" && followID > 0 {
		h.db.Table("t_follow").Where("id = ?", followID).Select("title").Take(&followTitle)
	}

	// 查询合同文件列表
	var files []ContractFile
	{
		allRows := []map[string]interface{}{}
		h.db.Table("t_contract_file").Where("contract_id = ?", ct.ID).Select("id, file_name, file_path, contract_id").Find(&allRows)
		for _, r := range allRows {
			var f ContractFile
			if v, ok := r["id"]; ok {
				f.ID = v.(int64)
			}
			if v, ok := r["file_name"]; ok {
				f.FileName = v.(string)
			}
			if v, ok := r["file_path"]; ok {
				f.FilePath = v.(string)
			}
			if v, ok := r["contract_id"]; ok {
				if vi, ok2 := v.(int64); ok2 {
					f.ContractID = int(vi)
				}
			}
			files = append(files, f)
		}
	}
	if files == nil {
		files = []ContractFile{}
	}

	// 组装详情
	var contractDate *time.Time
	if !ct.ContractDate.IsZero() {
		contractDate = &ct.ContractDate
	}

	// 未收金额按「合同金额 - 已收金额」计算（unpaid_amount 为预留列，无收款流水时需计算兜底）
	unpaidAmount := ct.Amount - ct.PaidAmount

	detail := ContractDetail{
		ID:              ct.ID,
		ContractNo:      ct.ContractNo,
		ContractName:    ct.ContractName,
		CustomerID:      ct.CustomerID,
		CustomerName:    customerName,
		CompanyName:     companyName,
		Amount:          ct.Amount,
		PaidAmount:      ct.PaidAmount,
		UnpaidAmount:    unpaidAmount,
		ContractDate:    contractDate,
		StartDate:       ct.StartDate,
		EndDate:         ct.EndDate,
		DeliveryDate:    ct.DeliveryDate,
		DeliveryAddress: ct.DeliveryAddress,
		ContactName:     ct.ContactName,
		ContactMobile:   ct.ContactMobile,
		Status:          ct.Status,
		Remark:          ct.Remark,
		ReviewRemark:    ct.ReviewRemark,
		FollowTitle:     followTitle,
		FollowUserName:  followUserName,
		FollowUserID:    followUserID,
		FollowID:        followID,
		IsLocked:        ct.IsLocked,
		CreateTime:      ct.CreateTime,
		Files:           files,
	}

	response.Success(c, detail)
}

func (h *BusinessHandler) CreateContract(c *gin.Context) {
	var req biz.BizContract
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	now := time.Now()
	req.CreateTime = now
	req.IsDelete = 0
	// 租户归属：超级管理员可指定，其他用户强制请求租户
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	// 新建合同一律待审核，由管理员审核后生效
	req.Status = 0
	// 归属业务员缺省取提交人：“我的合同”列表按 follow_user_id 过滤，不兜底会导致
	// 业务员提交的合同从自己列表里消失，审核结果也无从回送
	if req.FollowUserID == 0 {
		req.FollowUserID = requestUserID(c)
	}
	// 合同编号为空时自动生成（HT+日期+4位序号），避免唯一索引冲突
	if req.ContractNo == "" {
		req.ContractNo = h.generateContractNo()
	}

	if err := h.db.Transaction(func(tx *gorm.DB) error {
		// 创建合同
		if err := tx.Create(&req).Error; err != nil {
			return err
		}

		// 如果有关联意向单，更新意向单的状态和合同ID
		if req.IntentID > 0 {
			if err := tx.Model(&biz.BizSalesIntent{}).Where("id = ?", req.IntentID).Updates(map[string]interface{}{
				"contract_id": req.ID,
				"status":      "1",
				"update_time": now,
			}).Error; err != nil {
				return err
			}
		}

		return nil
	}); err != nil {
		response.Error(c, 500, "合同创建失败: "+err.Error())
		return
	}
	// 提醒审核人处理待办（异步，不影响建合同的结果）
	h.notifyContractSubmitted(c, &req)
	response.Success(c, req)
}

func (h *BusinessHandler) UpdateContract(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var curTenant biz.BizContract
	if err := h.db.Select("tenant_id").First(&curTenant, id).Error; err != nil {
		response.Error(c, 500, "合同不存在")
		return
	}
	// 租户数据隔离：只能修改本租户合同
	if !tenant.TenantAccessible(c, curTenant.TenantID) {
		response.Forbidden(c, "无权限修改该合同")
		return
	}
	var req struct {
		biz.BizContract
		// 状态使用指针以区分"未传"与"传 0"（0=待审核 是合法值）
		Status *int `json:"status"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}
	now := time.Now()
	updates := map[string]interface{}{
		"contract_name":    req.ContractName,
		"contract_amount":  req.Amount,
		"contact_name":     req.ContactName,
		"contact_mobile":   req.ContactMobile,
		"contract_date":    req.ContractDate,
		"customer_id":      req.CustomerID,
		"remark":           req.Remark,
		"follow_title":     req.FollowTitle,
		"follow_id":        req.FollowID,
		"follow_user_id":   req.FollowUserID,
		"start_date":       req.StartDate,
		"end_date":         req.EndDate,
		"delivery_date":    req.DeliveryDate,
		"delivery_address": req.DeliveryAddress,
		"company_name":     req.CompanyName,
		"update_time":      now,
	}
	// 移除零值字段，避免覆盖已有数据
	shouldUpdate := false
	if req.ContractName == "" {
		delete(updates, "contract_name")
	} else {
		shouldUpdate = true
	}
	if req.ContactName == "" {
		delete(updates, "contact_name")
	} else {
		shouldUpdate = true
	}
	if req.ContactMobile == "" {
		delete(updates, "contact_mobile")
	} else {
		shouldUpdate = true
	}
	if req.ContractDate.IsZero() {
		delete(updates, "contract_date")
	} else {
		shouldUpdate = true
	}
	if req.CustomerID == 0 {
		delete(updates, "customer_id")
	} else {
		shouldUpdate = true
	}
	if req.FollowUserID == 0 {
		delete(updates, "follow_user_id")
	} else {
		shouldUpdate = true
	}
	if req.FollowID == 0 {
		delete(updates, "follow_id")
	} else {
		shouldUpdate = true
	}
	if req.FollowTitle == "" {
		delete(updates, "follow_title")
	} else {
		shouldUpdate = true
	}
	// 状态权限：status 传值时校验
	if req.Status != nil {
		if isReviewer(c) {
			// 审核人：可设置任意状态（含 0=待审核）
			updates["status"] = *req.Status
			shouldUpdate = true
		} else {
			// 非审核人：仅允许在 待审核(0)/已驳回(2)/失败签约(3) 之间修改；已生效(1) 不可自行变更
			var cur biz.BizContract
			h.db.Select("status").First(&cur, id)
			if (cur.Status == 0 || cur.Status == 2 || cur.Status == 3) && (*req.Status == 0 || *req.Status == 3) {
				updates["status"] = *req.Status
				shouldUpdate = true
			}
		}
	}
	if req.Amount > 0 {
		shouldUpdate = true
	} else {
		delete(updates, "contract_amount")
	}
	// 起止/交付日期是可空指针：未传保持原值，避免把已填日期清成 NULL
	if req.StartDate == nil {
		delete(updates, "start_date")
	} else {
		shouldUpdate = true
	}
	if req.EndDate == nil {
		delete(updates, "end_date")
	} else {
		shouldUpdate = true
	}
	if req.DeliveryDate == nil {
		delete(updates, "delivery_date")
	} else {
		shouldUpdate = true
	}
	if req.DeliveryAddress == "" {
		delete(updates, "delivery_address")
	} else {
		shouldUpdate = true
	}
	if req.CompanyName == "" {
		delete(updates, "company_name")
	} else {
		shouldUpdate = true
	}
	if req.Remark != "" {
		shouldUpdate = true
	} else {
		delete(updates, "remark")
	}
	if !shouldUpdate {
		response.Error(c, 500, "没有需要更新的字段")
		return
	}
	if err := h.db.Model(&biz.BizContract{}).Where("id = ?", id).Updates(updates).Error; err != nil {
		response.Error(c, 500, "更新失败: "+err.Error())
		return
	}
	// 金额变化时同步未收金额（保持 stats/看板口径与收款流水一致）
	if req.Amount > 0 {
		h.db.Model(&biz.BizContract{}).Where("id = ?", id).Update("unpaid_amount", gorm.Expr("contract_amount - paid_amount"))
	}
	// 审核人将合同置为已生效时，联动关联跟进记录为完成跟进（follow_status=6）
	if req.Status != nil && isReviewer(c) && *req.Status == 1 {
		var updated biz.BizContract
		if err := h.db.Select("follow_id").First(&updated, id).Error; err == nil && updated.FollowID > 0 {
			h.db.Model(&biz.BizFollowUp{}).Where("id = ? AND is_delete = 0", updated.FollowID).Updates(map[string]interface{}{
				"follow_status": 6,
				"update_time":   time.Now(),
			})
		}
	}
	response.Success(c, nil)
}

func (h *BusinessHandler) DeleteContract(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur biz.BizContract
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "合同不存在")
		return
	}
	// 租户数据隔离：只能删除本租户合同
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权限删除该合同")
		return
	}
	now := time.Now()
	h.db.Model(&biz.BizContract{}).Where("id = ?", id).Updates(map[string]interface{}{
		"is_delete":   1,
		"delete_time": now,
	})
	response.Success(c, nil)
}

// ListContractPayments 合同收款流水（按合同，近到远）
func (h *BusinessHandler) ListContractPayments(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	if id <= 0 {
		response.BadRequest(c, "合同ID无效")
		return
	}
	var rows []biz.ContractPayment
	query := h.db.Where("contract_id = ?", id)
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("pay_date DESC, id DESC").Find(&rows)
	if rows == nil {
		rows = []biz.ContractPayment{}
	}
	response.Success(c, rows)
}

// CreateContractPayment 登记收款（事务：插入流水 + 重算回写合同已收/未收）
func (h *BusinessHandler) CreateContractPayment(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Amount    float64 `json:"amount"`
		PayDate   string  `json:"payDate"`
		PayMethod string  `json:"payMethod"`
		Remark    string  `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.Amount <= 0 {
		response.BadRequest(c, "收款金额必须大于 0")
		return
	}
	payDate, err := time.Parse("2006-01-02", req.PayDate)
	if err != nil {
		response.BadRequest(c, "收款日期格式错误，应为 YYYY-MM-DD")
		return
	}
	err = h.db.Transaction(func(tx *gorm.DB) error {
		var cur biz.BizContract
		if err := tx.Select("id, tenant_id, contract_amount").First(&cur, id).Error; err != nil {
			return fmt.Errorf("合同不存在")
		}
		// 租户数据隔离：只能登记本租户合同的收款
		if !tenant.TenantAccessible(c, cur.TenantID) {
			return fmt.Errorf("无权限登记该合同收款")
		}
		// 防超收：累计收款不能超过合同金额
		var already float64
		tx.Model(&biz.ContractPayment{}).
			Where("contract_id = ?", id).
			Select("IFNULL(SUM(amount),0)").
			Scan(&already)
		if already+req.Amount > cur.Amount {
			return fmt.Errorf("收款后累计金额(%.2f)超过合同金额(%.2f)", already+req.Amount, cur.Amount)
		}
		payment := biz.ContractPayment{
			TenantID:   cur.TenantID,
			ContractID: id,
			Amount:     req.Amount,
			PayDate:    payDate,
			PayMethod:  req.PayMethod,
			Remark:     req.Remark,
			CreateBy:   requestUserID(c),
			CreateTime: time.Now(),
		}
		if err := tx.Create(&payment).Error; err != nil {
			return err
		}
		return syncContractPaid(tx, id)
	})
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	response.Success(c, nil)
}

// DeleteContractPayment 删除收款记录（事务：删流水 + 重算回写）
func (h *BusinessHandler) DeleteContractPayment(c *gin.Context) {
	payID, _ := strconv.ParseInt(c.Param("paymentId"), 10, 64)
	err := h.db.Transaction(func(tx *gorm.DB) error {
		var p biz.ContractPayment
		if err := tx.First(&p, payID).Error; err != nil {
			return fmt.Errorf("收款记录不存在")
		}
		// 租户数据隔离
		if !tenant.TenantAccessible(c, p.TenantID) {
			return fmt.Errorf("无权限删除该收款记录")
		}
		if err := tx.Delete(&p).Error; err != nil {
			return err
		}
		return syncContractPaid(tx, p.ContractID)
	})
	if err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	response.Success(c, nil)
}

// syncContractPaid 按收款流水重算合同已收/未收（未收 = 合同金额 - 累计已收）
func syncContractPaid(tx *gorm.DB, contractID int64) error {
	var paid float64
	if err := tx.Model(&biz.ContractPayment{}).
		Where("contract_id = ?", contractID).
		Select("IFNULL(SUM(amount),0)").
		Scan(&paid).Error; err != nil {
		return err
	}
	return tx.Model(&biz.BizContract{}).Where("id = ?", contractID).Updates(map[string]interface{}{
		"paid_amount":   paid,
		"unpaid_amount": gorm.Expr("contract_amount - ?", paid),
	}).Error
}

// ReviewContract 审核合同（仅管理员）：approve → 已生效(1)，reject → 已驳回(2)
func (h *BusinessHandler) ReviewContract(c *gin.Context) {
	if !isReviewer(c) {
		response.Forbidden(c, "无审核权限")
		return
	}
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Action string `json:"action"`
		Remark string `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.Action != "approve" && req.Action != "reject" {
		response.BadRequest(c, "action 必须为 approve 或 reject")
		return
	}
	// 驳回必须填写原因，便于业务员修改重提
	if req.Action == "reject" && strings.TrimSpace(req.Remark) == "" {
		response.BadRequest(c, "驳回必须填写原因")
		return
	}
	var ct biz.BizContract
	if err := h.db.First(&ct, id).Error; err != nil || ct.IsDelete != 0 {
		response.Error(c, 500, "合同不存在")
		return
	}
	// 租户数据隔离：只能审核本租户合同
	if !tenant.TenantAccessible(c, ct.TenantID) {
		response.Forbidden(c, "无权限审核该合同")
		return
	}
	if ct.Status != 0 {
		response.Error(c, 500, "仅待审核的合同可以审核")
		return
	}
	target := 1
	if req.Action == "reject" {
		target = 2
	}
	creator := operatorName(c)
	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&biz.BizContract{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status":        target,
			"review_remark": req.Remark,
			"update_time":   time.Now(),
		}).Error; err != nil {
			return err
		}
		// 审核通过（合同生效）时，将关联跟进记录置为完成跟进（follow_status=6）
		if target == 1 && ct.FollowID > 0 {
			if err := tx.Model(&biz.BizFollowUp{}).Where("id = ? AND is_delete = 0", ct.FollowID).Updates(map[string]interface{}{
				"follow_status": 6,
				"update_time":   time.Now(),
			}).Error; err != nil {
				return err
			}
		}
		// 合同生效即生成「待传BOM清单」生产订单，避免技术员漏建导致后续 BOM/采购流程断点
		if target == 1 {
			if err := h.ensureContractProductionOrder(tx, &ct, creator); err != nil {
				return err
			}
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "审核失败: "+err.Error())
		return
	}
	// 把审核结果回送给合同归属业务员
	h.notifyContractReviewed(c, &ct, target == 1, req.Remark)
	response.Success(c, nil)
}

// ensureContractProductionOrder 合同生效时自动生成「待传BOM清单」生产订单（幂等：同一合同只建一张）。
//
// 合同只承载金额/客户/交期，产品与数量要等构件清单（BOM）导入后才明确，
// 因此这里建的是 status=0 的空单：产品名称取合同名称，数量记 0；
// BOM 导入/审核后由 production 服务的 syncOrderBomState 推进到待审核/已审核。
func (h *BusinessHandler) ensureContractProductionOrder(tx *gorm.DB, ct *biz.BizContract, creator string) error {
	var exists int64
	if err := tx.Table("t_production_order").
		Where("contract_id = ? AND del_flag = '0'", ct.ID).
		Count(&exists).Error; err != nil {
		return err
	}
	if exists > 0 {
		return nil
	}

	now := time.Now()
	prefix := "MO-" + now.Format("20060102") + "-"
	var maxNo string
	tx.Table("t_production_order").
		Where("order_no LIKE ?", prefix+"%").
		Select("MAX(order_no)").Scan(&maxNo)
	seq := 0
	if idx := strings.LastIndex(maxNo, "-"); idx >= 0 {
		if n, err := strconv.Atoi(maxNo[idx+1:]); err == nil {
			seq = n
		}
	}

	productName := strings.TrimSpace(ct.ContractName)
	if productName == "" {
		productName = strings.TrimSpace(ct.FollowTitle)
	}
	if productName == "" {
		productName = "合同 " + ct.ContractNo
	}
	customerName := strings.TrimSpace(ct.CustomerName)
	if customerName == "" {
		customerName = strings.TrimSpace(ct.CompanyName)
	}

	order := map[string]interface{}{
		"tenant_id":          ct.TenantID,
		"order_no":           prefix + strconv.Itoa(seq+1),
		"contract_id":        ct.ID,
		"contract_no":        ct.ContractNo,
		"intent_id":          ct.IntentID,
		"customer_name":      customerName,
		"product_name":       productName,
		"product_quantity":   0,
		"unit":               "吨",
		"status":             "0",
		"completion_rate":    0,
		"completed_quantity": 0,
		"has_bom":            "0",
		"remark":             "合同生效自动生成，待导入构件清单",
		"create_by":          creator,
		"create_time":        now,
		"update_time":        now,
		"del_flag":           "0",
	}
	if ct.StartDate != nil {
		order["plan_start_date"] = ct.StartDate
	}
	if ct.EndDate != nil {
		order["plan_end_date"] = ct.EndDate
	}
	if ct.DeliveryDate != nil {
		order["delivery_date"] = ct.DeliveryDate
	}
	return tx.Table("t_production_order").Create(order).Error
}

// generateContractNo 生成合同编号 HT+yyyyMMdd+4位序号（参照仓库端 generateInboundNo 模式）
func (h *BusinessHandler) generateContractNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "HT" + dateStr
	var maxNo string
	h.db.Model(&biz.BizContract{}).Where("contract_no LIKE ?", prefix+"%").
		Order("contract_no DESC").Limit(1).Pluck("contract_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

func (h *BusinessHandler) CreateContractFile(c *gin.Context) {
	contractID, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		FileName string `json:"fileName"`
		FilePath string `json:"filePath"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}
	if req.FileName == "" || req.FilePath == "" {
		response.BadRequest(c, "文件名和文件路径不能为空")
		return
	}
	// 租户数据隔离：只能为本租户合同上传文件
	var cur biz.BizContract
	if err := h.db.Select("tenant_id").First(&cur, contractID).Error; err != nil {
		response.Error(c, 500, "合同不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权限修改该合同")
		return
	}
	cf := ContractFile{
		FileName:   req.FileName,
		FilePath:   req.FilePath,
		ContractID: int(contractID),
	}
	if err := h.db.Create(&cf).Error; err != nil {
		response.Error(c, 500, "文件保存失败: "+err.Error())
		return
	}
	response.Success(c, cf)
}

// ========== 跟进管理 ==========

func (h *BusinessHandler) ListFollowUps(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "20"))
	customerID := c.Query("customerId")
	keyword := c.Query("keyword")
	status := c.Query("status")
	var total int64
	var list []biz.FollowUpRow
	query := h.db.Table("t_follow").
		Select(`t_follow.*, COALESCE(u.nick_name,'') AS handler, COALESCE(t_company.company_name,'') AS customer_name,
			(SELECT next_follow_time FROM t_follow_content WHERE follow_id = t_follow.id AND next_follow_time IS NOT NULL ORDER BY id DESC LIMIT 1) AS next_follow_time,
			(SELECT next_follow_desc FROM t_follow_content WHERE follow_id = t_follow.id AND next_follow_desc IS NOT NULL AND next_follow_desc != '' ORDER BY id DESC LIMIT 1) AS next_follow_desc`).
		Joins("LEFT JOIN bff_user u ON t_follow.user_id = u.id").
		Joins("LEFT JOIN t_company ON t_follow.company_id = t_company.id").
		Where("t_follow.is_delete = 0")
	if customerID != "" {
		query = query.Where("t_follow.company_id = ?", customerID)
	}
	if ownerUserID := c.Query("ownerUserId"); ownerUserID != "" {
		query = query.Where("t_follow.user_id = ?", ownerUserID)
	}
	if keyword != "" {
		like := "%" + keyword + "%"
		query = query.Where("(t_follow.title LIKE ? OR t_follow.contact_name LIKE ? OR t_follow.company_id IN (SELECT id FROM t_company WHERE company_name LIKE ?))",
			like, like, like)
	}
	if status != "" {
		query = query.Where("t_follow.follow_status = ?", status)
	}
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("t_follow.tenant_id = ?", tid)
	}
	// 数据范围收敛：管理员/审核人可见全租户，普通业务员仅可见自己负责或被指派的跟进
	if !isReviewer(c) {
		if uid := requestUserID(c); uid > 0 {
			query = query.Where("t_follow.user_id = ? OR EXISTS (SELECT 1 FROM t_follow_user fu WHERE fu.follow_id = t_follow.id AND fu.user_id = ?)", uid, uid)
		}
	}
	query.Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("t_follow.create_time DESC").Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

func (h *BusinessHandler) CreateFollowUp(c *gin.Context) {
	var req struct {
		biz.BizFollowUp
		Remark         string   `json:"remark"`
		NextFollowDesc string   `json:"nextFollowDesc"`
		Images         []string `json:"images"`
		Voices         []struct {
			VoicePath     string `json:"voicePath"`
			VoiceDuration int    `json:"voiceDuration"`
		} `json:"voices"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	// 从 Gateway 透传的请求头中获取用户 ID
	if uidStr := c.GetHeader("X-User-Id"); uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			req.BizFollowUp.UserID = uid
		}
	}

	now := time.Now()
	req.BizFollowUp.CreateTime = now
	req.BizFollowUp.IsDelete = 0
	// 租户归属：超级管理员可指定，其他用户强制请求租户
	req.BizFollowUp.TenantID = tenant.BodyTenantID(c, req.BizFollowUp.TenantID)

	// 如果未设置下次跟进时间，用创建时间兜底（up_follow_time 列 NOT NULL）
	if req.BizFollowUp.UpFollowTime.IsZero() {
		req.BizFollowUp.UpFollowTime = now
	}

	if err := h.db.Create(&req.BizFollowUp).Error; err != nil {
		response.Error(c, 500, "跟进记录创建失败: "+err.Error())
		return
	}

	// 创建跟进内容记录（事务保护：内容+图片+语音 需全部成功或全部回滚）
	if req.Remark != "" || req.NextFollowDesc != "" || len(req.Images) > 0 || len(req.Voices) > 0 {
		content := biz.BizFollowUpContent{
			FollowID:       req.BizFollowUp.ID,
			FollowDesc:     req.Remark,
			NextFollowDesc: req.NextFollowDesc,
			// 记录人：不填则详情时间线首条没有作者（追加记录走 AddFollowContent 会填）
			UserID:     req.BizFollowUp.UserID,
			CreateTime: time.Now(),
		}
		if !req.BizFollowUp.UpFollowTime.IsZero() {
			content.NextFollowTime = &req.BizFollowUp.UpFollowTime
		}

		if err := h.db.Transaction(func(tx *gorm.DB) error {
			if err := tx.Create(&content).Error; err != nil {
				return err
			}

			for _, img := range req.Images {
				if err := tx.Create(&biz.BizFollowUpImage{
					FollowContentID: content.ID,
					ImagePath:       img,
				}).Error; err != nil {
					return err
				}
			}

			for _, v := range req.Voices {
				if err := tx.Create(&biz.BizFollowUpVoice{
					FollowContentID: content.ID,
					VoicePath:       v.VoicePath,
					VoiceDuration:   v.VoiceDuration,
				}).Error; err != nil {
					return err
				}
			}
			return nil
		}); err != nil {
			response.Error(c, 500, "跟进内容保存失败: "+err.Error())
			return
		}
	}

	response.Success(c, req.BizFollowUp)
}

// AddFollowContent 追加一条跟进沟通记录（写 t_follow_content，不新建跟进主记录）
func (h *BusinessHandler) AddFollowContent(c *gin.Context) {
	followID, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil || followID <= 0 {
		response.BadRequest(c, "跟进ID不合法")
		return
	}
	var req struct {
		FollowDesc     string     `json:"followDesc"`
		NextFollowDesc string     `json:"nextFollowDesc"`
		UpFollowTime   *time.Time `json:"upFollowTime"`
		Images         []string   `json:"images"`
		Voices         []struct {
			VoicePath     string `json:"voicePath"`
			VoiceDuration int    `json:"voiceDuration"`
		} `json:"voices"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	req.FollowDesc = strings.TrimSpace(req.FollowDesc)
	req.NextFollowDesc = strings.TrimSpace(req.NextFollowDesc)
	if req.FollowDesc == "" && req.NextFollowDesc == "" && len(req.Images) == 0 && len(req.Voices) == 0 {
		response.BadRequest(c, "请填写跟进内容")
		return
	}

	// 主记录必须存在且在当前租户内，避免给其它租户的跟进追加内容
	q := h.db.Where("id = ? AND is_delete = 0", followID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("tenant_id = ?", tid)
	}
	var follow biz.BizFollowUp
	if err := q.First(&follow).Error; err != nil {
		response.Error(c, 404, "跟进记录不存在")
		return
	}

	var uid int64
	if uidStr := c.GetHeader("X-User-Id"); uidStr != "" {
		if v, e := strconv.ParseInt(uidStr, 10, 64); e == nil && v > 0 {
			uid = v
		}
	}
	if uid == 0 {
		uid = follow.UserID
	}

	content := biz.BizFollowUpContent{
		FollowID:       followID,
		FollowDesc:     req.FollowDesc,
		UserID:         uid,
		CreateTime:     time.Now(),
		NextFollowDesc: req.NextFollowDesc,
		NextFollowTime: req.UpFollowTime,
	}

	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&content).Error; err != nil {
			return err
		}
		for _, img := range req.Images {
			if err := tx.Create(&biz.BizFollowUpImage{
				FollowContentID: content.ID,
				ImagePath:       img,
			}).Error; err != nil {
				return err
			}
		}
		for _, v := range req.Voices {
			if err := tx.Create(&biz.BizFollowUpVoice{
				FollowContentID: content.ID,
				VoicePath:       v.VoicePath,
				VoiceDuration:   v.VoiceDuration,
			}).Error; err != nil {
				return err
			}
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "跟进记录保存失败: "+err.Error())
		return
	}

	// 同步主记录的最近跟进时间，列表按该字段展示
	if req.UpFollowTime != nil {
		h.db.Model(&biz.BizFollowUp{}).Where("id = ?", followID).
			Update("up_follow_time", *req.UpFollowTime)
	}

	response.Success(c, content)
}

// UpdateFollowUp 修改跟进主记录（标题/联系人/电话/报价/状态/下次跟进时间），字段为 nil 表示不修改
func (h *BusinessHandler) UpdateFollowUp(c *gin.Context) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil || id <= 0 {
		response.BadRequest(c, "跟进ID不合法")
		return
	}
	var req struct {
		Content       *string    `json:"content"`
		ContactName   *string    `json:"contact"`
		ContactMobile *string    `json:"contactMobile"`
		ContactAmount *float64   `json:"contactAmount"`
		FollowStatus  *int       `json:"followStatus"`
		UpFollowTime  *time.Time `json:"upFollowTime"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	q := h.db.Where("id = ? AND is_delete = 0", id)
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("tenant_id = ?", tid)
	}
	var follow biz.BizFollowUp
	if err := q.First(&follow).Error; err != nil {
		response.Error(c, 404, "跟进记录不存在")
		return
	}

	updates := map[string]interface{}{}
	if req.Content != nil {
		title := strings.TrimSpace(*req.Content)
		if title == "" {
			response.BadRequest(c, "跟进标题不能为空")
			return
		}
		if len([]rune(title)) > 20 {
			response.BadRequest(c, "跟进标题不能超过20个字")
			return
		}
		updates["title"] = title
	}
	if req.ContactName != nil {
		updates["contact_name"] = strings.TrimSpace(*req.ContactName)
	}
	if req.ContactMobile != nil {
		updates["contact_mobile"] = strings.TrimSpace(*req.ContactMobile)
	}
	if req.ContactAmount != nil {
		if *req.ContactAmount < 0 {
			response.BadRequest(c, "报价不能为负数")
			return
		}
		updates["contact_amount"] = *req.ContactAmount
	}
	if req.FollowStatus != nil {
		if *req.FollowStatus < 1 || *req.FollowStatus > 7 {
			response.BadRequest(c, "跟进状态不合法")
			return
		}
		updates["follow_status"] = *req.FollowStatus
	}
	if req.UpFollowTime != nil {
		updates["up_follow_time"] = *req.UpFollowTime
	}
	if len(updates) == 0 {
		response.BadRequest(c, "没有需要修改的内容")
		return
	}
	updates["update_time"] = time.Now()

	if err := h.db.Model(&biz.BizFollowUp{}).Where("id = ?", id).Updates(updates).Error; err != nil {
		response.Error(c, 500, "保存失败: "+err.Error())
		return
	}
	response.Success(c, gin.H{"id": id})
}

// DeleteFollowUp 软删除跟进主记录（时间线内容保留，便于排查与恢复）
func (h *BusinessHandler) DeleteFollowUp(c *gin.Context) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil || id <= 0 {
		response.BadRequest(c, "跟进ID不合法")
		return
	}

	q := h.db.Where("id = ? AND is_delete = 0", id)
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("tenant_id = ?", tid)
	}
	var follow biz.BizFollowUp
	if err := q.First(&follow).Error; err != nil {
		response.Error(c, 404, "跟进记录不存在")
		return
	}

	now := time.Now()
	if err := h.db.Model(&biz.BizFollowUp{}).Where("id = ?", id).
		Updates(map[string]interface{}{"is_delete": 1, "delete_time": now, "update_time": now}).Error; err != nil {
		response.Error(c, 500, "删除失败: "+err.Error())
		return
	}
	response.Success(c, gin.H{"id": id})
}

// ========== 意向管理 ==========

func (h *BusinessHandler) ListIntents(c *gin.Context) {
	customerID := c.Query("customerId")
	var list []biz.BizSalesIntent
	query := h.db.Where("del_flag = 0")
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if customerID != "" {
		query = query.Where("company_id = ?", customerID)
	}
	query.Order("create_time DESC").Find(&list)
	for i := range list {
		h.fillIntentHandler(&list[i])
	}
	response.Success(c, list)
}

func (h *BusinessHandler) ListIntentsPage(c *gin.Context) {
	type pageReq struct {
		PageNum  int    `json:"pageNum"`
		PageSize int    `json:"pageSize"`
		Status   string `json:"status"`
		Keyword  string `json:"keyword"`
	}
	var req pageReq
	if err := c.ShouldBindJSON(&req); err != nil {
		req.PageNum = 1
		req.PageSize = 20
	}
	if req.PageNum < 1 {
		req.PageNum = 1
	}
	if req.PageSize < 1 || req.PageSize > 50 {
		req.PageSize = 20
	}
	uidStr := c.GetHeader("X-User-Id")
	var total int64
	var list []biz.BizSalesIntent
	query := h.db.Model(&biz.BizSalesIntent{}).Where("del_flag = 0")
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			query = query.Where("creator_id = ?", uid)
		}
	}
	if req.Status != "" {
		query = query.Where("status = ?", req.Status)
	}
	if req.Keyword != "" {
		like := "%" + req.Keyword + "%"
		query = query.Where("(product_name LIKE ? OR company_name LIKE ?)", like, like)
	}
	query.Count(&total)
	query.Order("create_time DESC").Offset((req.PageNum - 1) * req.PageSize).Limit(req.PageSize).Find(&list)
	for i := range list {
		h.fillIntentHandler(&list[i])
	}
	response.SuccessPage(c, list, total, req.PageNum, req.PageSize)
}

func (h *BusinessHandler) CreateIntent(c *gin.Context) {
	var req biz.BizSalesIntent
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}

	// 必填字段校验
	if req.CompanyID == 0 {
		response.BadRequest(c, "客户不能为空")
		return
	}
	if req.ProductName == "" {
		response.BadRequest(c, "产品名称不能为空")
		return
	}

	now := time.Now()
	req.CreateTime = now
	req.DelFlag = "0"
	// 租户归属：超级管理员可指定，其他用户强制请求租户
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)

	// 从请求头获取用户 ID
	if uidStr := c.GetHeader("X-User-Id"); uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			req.CreatorID = uid
		}
	}
	// 处理人昵称：优先取网关注入的昵称头，避免详情/列表处理人显示空
	req.CreatorName = strings.TrimSpace(c.GetHeader("X-User-Nick"))
	if req.CreatorName == "" && req.CreatorID > 0 {
		var nick string
		h.db.Table("bff_user").Select("nick_name").Where("id = ?", req.CreatorID).Row().Scan(&nick)
		req.CreatorName = nick
	}

	// 生成意向单号：INT-YYYYMMDDHHMM-xxx
	req.IntentNo = fmt.Sprintf("INT-%s-%03d", now.Format("200601021504"), rand.Intn(1000))

	// 生成业务流水号：BF-时间戳-随机数（贯穿意向→合同→生产/采购→入库/出库）
	req.BizFlowID = fmt.Sprintf("BF-%d-%03d", now.UnixMilli(), rand.Intn(1000))

	if err := h.db.Create(&req).Error; err != nil {
		response.Error(c, 500, "意向单创建失败: "+err.Error())
		return
	}
	response.Success(c, req)
}

func (h *BusinessHandler) UpdateIntent(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur biz.BizSalesIntent
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "意向单不存在")
		return
	}
	// 租户数据隔离：只能修改本租户意向单
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权限修改该意向单")
		return
	}
	var req struct {
		ProductName  *string    `json:"productName"`
		ProductSpec  *string    `json:"productSpec"`
		Amount       *float64   `json:"amount"`
		Unit         *string    `json:"unit"`
		ExpectedDate *time.Time `json:"expectedDate"`
		Deadline     *time.Time `json:"deadline"`
		Status       *string    `json:"status"`
		Remark       *string    `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	// 只更新请求中出现的字段，避免未传的字段被零值覆盖
	updates := map[string]interface{}{"update_time": time.Now()}
	if req.ProductName != nil {
		updates["product_name"] = *req.ProductName
	}
	if req.ProductSpec != nil {
		updates["product_spec"] = *req.ProductSpec
	}
	if req.Amount != nil {
		updates["product_quantity"] = *req.Amount
	}
	if req.Unit != nil {
		updates["unit"] = *req.Unit
	}
	if req.ExpectedDate != nil {
		updates["expected_date"] = *req.ExpectedDate
	}
	if req.Deadline != nil {
		updates["deadline"] = *req.Deadline
	}
	if req.Status != nil {
		updates["status"] = *req.Status
	}
	if req.Remark != nil {
		updates["remark"] = *req.Remark
	}

	if err := h.db.Model(&biz.BizSalesIntent{}).Where("id = ?", id).
		Updates(updates).Error; err != nil {
		response.Error(c, 500, "更新失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// GetIntent 意向详情
func (h *BusinessHandler) GetIntent(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var row biz.BizSalesIntent
	err := h.db.Where("id = ? AND del_flag = 0", id).Take(&row).Error
	if err != nil {
		response.Error(c, 500, "意向单不存在")
		return
	}
	// 租户数据隔离：非超级管理员只能查看本租户意向单
	if !tenant.TenantAccessible(c, row.TenantID) {
		response.Forbidden(c, "无权限查看该意向单")
		return
	}
	h.fillIntentHandler(&row)
	response.Success(c, row)
}

// fillIntentHandler 处理人兜底：历史数据 creator_name 为空时按 creator_id 查昵称
func (h *BusinessHandler) fillIntentHandler(row *biz.BizSalesIntent) {
	if row.CreatorName != "" || row.CreatorID <= 0 {
		return
	}
	var nick string
	h.db.Table("bff_user").Select("nick_name").Where("id = ?", row.CreatorID).Row().Scan(&nick)
	row.CreatorName = nick
}

// GetIntentPendingCount 待补合同的意向单数量（红点）
func (h *BusinessHandler) GetIntentPendingCount(c *gin.Context) {
	uidStr := c.GetHeader("X-User-Id")
	var count int64
	query := h.db.Model(&biz.BizSalesIntent{}).Where("del_flag = 0 AND contract_id IS NULL")
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			query = query.Where("creator_id = ?", uid)
		}
	}
	query.Count(&count)
	response.Success(c, count)
}

// ========== 仪表盘 ==========

// GetDashboardStats 仪表盘统计
func (h *BusinessHandler) GetDashboardStats(c *gin.Context) {
	var stats DashboardStats
	// 租户数据隔离：非超级管理员只看本租户数据
	tid, enforce := tenant.FromRequest(c)
	query := h.db.Model(&biz.BizFollowUp{}).Where("is_delete = 0")
	if enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Select("COUNT(*)").Scan(&stats.FollowUpCount)
	query2 := h.db.Model(&biz.BizFollowUp{}).Where("is_delete = 0 AND DATE(create_time) = CURDATE()")
	if enforce {
		query2 = query2.Where("tenant_id = ?", tid)
	}
	query2.Select("COUNT(*)").Scan(&stats.TodayFollowUpCount)
	query3 := h.db.Model(&biz.BizContract{}).Where("is_delete = 0")
	if enforce {
		query3 = query3.Where("tenant_id = ?", tid)
	}
	query3.Select("COUNT(*)").Scan(&stats.ContractCount)
	query4 := h.db.Model(&biz.BizSalesIntent{}).Where("del_flag = 0")
	if enforce {
		query4 = query4.Where("tenant_id = ?", tid)
	}
	query4.Select("COUNT(*)").Scan(&stats.IntentCount)

	// 客户总数
	query5 := h.db.Model(&biz.BizCustomer{}).Where("is_delete = 0")
	if enforce {
		query5 = query5.Where("tenant_id = ?", tid)
	}
	query5.Select("COUNT(*)").Scan(&stats.CustomerCount)

	// 合同金额合计
	query6 := h.db.Model(&biz.BizContract{}).Where("is_delete = 0")
	if enforce {
		query6 = query6.Where("tenant_id = ?", tid)
	}
	query6.Select("IFNULL(SUM(contract_amount),0)").Scan(&stats.ContractAmount)

	// 生产订单统计（t_production_order 属 production 域，此处同库直查）
	prodQ := func() *gorm.DB {
		q := h.db.Table("t_production_order").Where("del_flag = 0")
		if enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	var pending, inProgress, completed int64
	prodQ().Where("status = ?", "0").Count(&pending)
	prodQ().Where("status = ?", "4").Count(&inProgress)
	prodQ().Where("status = ?", "5").Count(&completed)
	stats.PendingProductionCount = pending
	stats.InProgressCount = inProgress
	stats.CompletedCount = completed
	stats.ProductionOrderCount = pending + inProgress + completed
	response.Success(c, stats)
}

// DayTaskResp 今日任务
func (h *BusinessHandler) GetDayTask(c *gin.Context) {
	uidStr := c.GetHeader("X-User-Id")
	type result struct {
		CompletedCount int64 `json:"completedCount"`
		TotalCount     int64 `json:"totalCount"`
	}
	var r result
	query := `SELECT COUNT(fr.is_over = 1 OR NULL) AS completedCount, COUNT(DISTINCT fr.follow_id) AS totalCount FROM t_follow_reminder fr LEFT JOIN t_follow_user fu ON fu.follow_id = fr.follow_id WHERE DATE_FORMAT(NOW(), '%%Y%%m%%d') = DATE_FORMAT(fr.reminder_time, '%%Y%%m%%d')`
	// 租户数据隔离：仅统计本租户跟进单的提醒
	if tid, enforce := tenant.FromRequest(c); enforce {
		query += " AND fr.follow_id IN (SELECT id FROM t_follow WHERE tenant_id = " + strconv.FormatInt(tid, 10) + ")"
	}
	if uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			query += " AND fu.user_id = " + strconv.FormatInt(uid, 10)
		}
	}
	h.db.Raw(query).Scan(&r)
	response.Success(c, r)
}

// MonPerformanceResp 本月业绩
func (h *BusinessHandler) GetMonPerformance(c *gin.Context) {
	uidStr := c.GetHeader("X-User-Id")
	type result struct {
		PendingCount int64   `json:"pendingCount" gorm:"column:pendingCount"`
		SuccessCount int64   `json:"successCount" gorm:"column:successCount"`
		FailedCount  int64   `json:"failedCount" gorm:"column:failedCount"`
		TotalAmount  float64 `json:"totalAmount" gorm:"column:totalAmount"`
	}
	var r result
	query := `SELECT COUNT(status = 0 OR NULL) AS pendingCount, COUNT(status = 1 OR NULL) AS successCount, COUNT(status = 2 OR status = 3 OR NULL) AS failedCount, IFNULL(SUM(CASE WHEN (status=0 OR status=1) THEN contract_amount ELSE 0 END),0) AS totalAmount FROM t_contract WHERE DATE_FORMAT(NOW(), '%%Y%%m') = DATE_FORMAT(contract_date, '%%Y%%m')`
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query += " AND tenant_id = " + strconv.FormatInt(tid, 10)
	}
	if uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			query += " AND follow_user_id = " + strconv.FormatInt(uid, 10)
		}
	}
	h.db.Raw(query).Scan(&r)
	response.Success(c, r)
}

// PerformanceResp 业绩统计
func (h *BusinessHandler) GetPerformance(c *gin.Context) {
	uidStr := c.GetHeader("X-User-Id")
	type result struct {
		PendingCount  int64   `json:"pendingCount" gorm:"column:pendingCount"`
		PendingAmount float64 `json:"pendingAmount" gorm:"column:pendingAmount"`
		SuccessCount  int64   `json:"successCount" gorm:"column:successCount"`
		SuccessAmount float64 `json:"successAmount" gorm:"column:successAmount"`
		FailedCount   int64   `json:"failedCount" gorm:"column:failedCount"`
		FailedAmount  float64 `json:"failedAmount" gorm:"column:failedAmount"`
		TotalAmount   float64 `json:"totalAmount" gorm:"column:totalAmount"`
		TotalCount    int64   `json:"totalCount" gorm:"column:totalCount"`
	}
	var r result
	query := `SELECT COUNT(status = 0 OR NULL) AS pendingCount, IFNULL(SUM(CASE WHEN status=0 THEN contract_amount ELSE 0 END),0) AS pendingAmount, COUNT(status = 1 OR NULL) AS successCount, IFNULL(SUM(CASE WHEN status=1 THEN contract_amount ELSE 0 END),0) AS successAmount, COUNT(status = 2 OR status = 3 OR NULL) AS failedCount, IFNULL(SUM(CASE WHEN (status=2 OR status=3) THEN contract_amount ELSE 0 END),0) AS failedAmount, IFNULL(SUM(CASE WHEN (status=0 OR status=1) THEN contract_amount ELSE 0 END),0) AS totalAmount, COUNT(1) AS totalCount FROM t_contract WHERE 1=1`
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query += " AND tenant_id = " + strconv.FormatInt(tid, 10)
	}
	if uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			query += " AND follow_user_id = " + strconv.FormatInt(uid, 10)
		}
	}
	h.db.Raw(query).Scan(&r)
	response.Success(c, r)
}

// GetFollowUpStatusCount 跟进状态统计
func (h *BusinessHandler) GetFollowUpStatusCount(c *gin.Context) {
	// 按跟进状态分组统计: follow_status 2=待跟进, 4=意向客户, 6=完成跟进
	var total, followUp, intention, success int64
	// 租户数据隔离（每次查询用独立链，避免 Where 条件累积）
	tid, enforce := tenant.FromRequest(c)
	// 数据范围与 ListFollowUps 保持同一口径：审核人/管理员看全租户，普通业务员只看
	// 自己负责或被指派的跟进。否则工作台卡片统计的是全租户数据，点进列表却只有
	// 自己的（实测：卡片「所有 87」而列表 total=17），数字与明细对不上。
	uid := requestUserID(c)
	selfScoped := !isReviewer(c) && uid > 0
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&biz.BizFollowUp{}).Where("is_delete = 0")
		if enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		if selfScoped {
			q = q.Where("(user_id = ? OR EXISTS (SELECT 1 FROM t_follow_user fu WHERE fu.follow_id = t_follow.id AND fu.user_id = ?))", uid, uid)
		}
		return q
	}
	baseQuery().Select("COUNT(*)").Scan(&total)
	baseQuery().Where("follow_status = ?", 2).Select("COUNT(*)").Scan(&followUp)
	baseQuery().Where("follow_status = ?", 4).Select("COUNT(*)").Scan(&intention)
	baseQuery().Where("follow_status = ?", 6).Select("COUNT(*)").Scan(&success)
	response.Success(c, StatusCount{
		FollowUp:  followUp,
		Intention: intention,
		Success:   success,
		Total:     total,
	})
}

// ListTodayFollowUps 今日跟进列表（含最近一条下次跟进信息）
func (h *BusinessHandler) ListTodayFollowUps(c *gin.Context) {
	var list []biz.FollowUpRow
	query := h.db.Table("t_follow").
		Select(`t_follow.*, COALESCE(u.nick_name,'') AS handler, COALESCE(t_company.company_name,'') AS customer_name,
			(SELECT next_follow_time FROM t_follow_content WHERE follow_id = t_follow.id AND next_follow_time IS NOT NULL ORDER BY id DESC LIMIT 1) AS next_follow_time,
			(SELECT next_follow_desc FROM t_follow_content WHERE follow_id = t_follow.id AND next_follow_desc IS NOT NULL AND next_follow_desc != '' ORDER BY id DESC LIMIT 1) AS next_follow_desc`).
		Joins("LEFT JOIN bff_user u ON t_follow.user_id = u.id").
		Joins("LEFT JOIN t_company ON t_follow.company_id = t_company.id").
		Where("t_follow.is_delete = 0 AND DATE(t_follow.create_time) = CURDATE()")
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("t_follow.tenant_id = ?", tid)
	}
	query.Order("t_follow.create_time DESC").Find(&list)
	response.Success(c, list)
}

// GetFollowUp 跟进详情（含时间线内容、客户名称）
func (h *BusinessHandler) GetFollowUp(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)

	// 查询主记录 + 客户名称（用FollowUpRow避免slice字段干扰）
	var row biz.FollowUpRow
	err := h.db.Table("t_follow").
		Select("t_follow.*, COALESCE(u.nick_name,'') AS handler").
		Joins("LEFT JOIN bff_user u ON t_follow.user_id = u.id").
		Where("t_follow.id = ? AND t_follow.is_delete = 0", id).
		Take(&row).Error

	if err != nil {
		response.Error(c, 404, "跟进记录不存在")
		return
	}
	// 租户数据隔离：非超级管理员只能查看本租户跟进
	if !tenant.TenantAccessible(c, row.TenantID) {
		response.Forbidden(c, "无权限查看该跟进记录")
		return
	}

	// 查询客户名称
	var companyName string
	h.db.Table("t_company").Where("id = ?", row.CustomerID).Select("company_name").Take(&companyName)
	// 客户名称回填 customerName，前端列表/详情统一读取该字段
	row.CustomerName = companyName

	// 查询关联合同状态（0=无合同，1=已生效 2=已驳回 3=失败签约）
	var contractStatus int
	h.db.Table("t_contract").Where("follow_id = ? AND is_delete = 0", id).Order("id DESC").Limit(1).Select("status").Take(&contractStatus)

	// 查询时间线内容
	var contents []biz.FollowUpContent
	var baseContents []biz.BizFollowUpContent
	h.db.Table("t_follow_content").
		Select("t_follow_content.*, COALESCE(u.nick_name,'') AS user_nickname").
		Joins("LEFT JOIN bff_user u ON t_follow_content.user_id = u.id").
		Where("t_follow_content.follow_id = ?", id).
		Order("t_follow_content.create_time DESC").
		Find(&baseContents)

	for _, base := range baseContents {
		var images []biz.BizFollowUpImage
		h.db.Where("follow_content_id = ?", base.ID).Find(&images)

		var voices []biz.BizFollowUpVoice
		h.db.Where("follow_content_id = ?", base.ID).Find(&voices)

		contents = append(contents, biz.FollowUpContent{
			BizFollowUpContent: base,
			Images:             images,
			Voices:             voices,
		})
	}

	response.Success(c, biz.FollowUpDetail{
		BizFollowUp:    row.BizFollowUp,
		Handler:        row.Handler,
		CustomerName:   row.CustomerName,
		ContentList:    contents,
		CompanyName:    companyName,
		ContractStatus: contractStatus,
	})
}

// GetFollowUpUsers 获取已指派跟进用户ID列表
func (h *BusinessHandler) GetFollowUpUsers(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	// 租户数据隔离：只能查看本租户跟进记录
	var curFollow biz.BizFollowUp
	if err := h.db.Select("tenant_id").First(&curFollow, id).Error; err != nil {
		response.Error(c, 500, "跟进记录不存在")
		return
	}
	if !tenant.TenantAccessible(c, curFollow.TenantID) {
		response.Forbidden(c, "无权限查看该跟进记录")
		return
	}
	var userIds []int64
	h.db.Table("t_follow_user").Where("follow_id = ?", id).Pluck("user_id", &userIds)
	if userIds == nil {
		userIds = []int64{}
	}
	response.Success(c, userIds)
}

// SaveFollowUser 保存指派跟进人（事务保护：全删全插）
func (h *BusinessHandler) SaveFollowUser(c *gin.Context) {
	var req struct {
		FollowID int64   `json:"followId"`
		UserIDs  []int64 `json:"userIds"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	// 租户数据隔离：只能指派本租户跟进记录
	var curFollow biz.BizFollowUp
	if err := h.db.Select("tenant_id").First(&curFollow, req.FollowID).Error; err != nil {
		response.Error(c, 500, "跟进记录不存在")
		return
	}
	if !tenant.TenantAccessible(c, curFollow.TenantID) {
		response.Forbidden(c, "无权限修改该跟进记录")
		return
	}

	// 被指派人必须是能登录业务端的人（含管理员），与候选人列表同口径
	for _, uid := range req.UserIDs {
		if !h.canLoginApp(uid, "business") {
			response.BadRequest(c, "只能指派可登录业务端的人员")
			return
		}
	}

	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Exec("DELETE FROM t_follow_user WHERE follow_id = ?", req.FollowID).Error; err != nil {
			return err
		}
		for _, uid := range req.UserIDs {
			if err := tx.Exec("INSERT INTO t_follow_user (follow_id, user_id) VALUES (?, ?)", req.FollowID, uid).Error; err != nil {
				return err
			}
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "保存指派跟进人失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// UpdateFollowAmount 修改报价（写修改历史，事务保护）
func (h *BusinessHandler) UpdateFollowAmount(c *gin.Context) {
	var req struct {
		FollowID     int64   `json:"followId"`
		OldAmount    float64 `json:"oldAmount"`
		NewAmount    float64 `json:"newAmount"`
		ChangeReason string  `json:"changeReason"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	// 租户数据隔离：只能修改本租户跟进记录
	var curFollow biz.BizFollowUp
	if err := h.db.Select("tenant_id").First(&curFollow, req.FollowID).Error; err != nil {
		response.Error(c, 500, "跟进记录不存在")
		return
	}
	if !tenant.TenantAccessible(c, curFollow.TenantID) {
		response.Forbidden(c, "无权限修改该跟进记录")
		return
	}

	// 金额精度处理：保留2位小数
	req.NewAmount = math.Round(req.NewAmount*100) / 100
	req.OldAmount = math.Round(req.OldAmount*100) / 100

	// decimal(10,2) 范围校验：最大 99999999.99
	const maxAmount = 99999999.99
	if req.NewAmount < 0 || req.NewAmount > maxAmount {
		response.BadRequest(c, "报价金额超出允许范围（0~99999999.99）")
		return
	}
	if req.ChangeReason == "" {
		response.BadRequest(c, "修改原因不能为空")
		return
	}

	now := time.Now()

	// 从请求头获取用户 ID
	userID := int64(1) // 兜底
	if uidStr := c.GetHeader("X-User-Id"); uidStr != "" {
		if uid, err := strconv.ParseInt(uidStr, 10, 64); err == nil && uid > 0 {
			userID = uid
		}
	}

	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&biz.BizFollowUp{}).Where("id = ?", req.FollowID).
			Update("contact_amount", req.NewAmount).Error; err != nil {
			return err
		}
		if err := tx.Exec("INSERT INTO t_follow_amount_history "+
			"(follow_id, old_amount, new_amount, change_reason, user_id, create_time) "+
			"VALUES (?, ?, ?, ?, ?, ?)",
			req.FollowID, req.OldAmount, req.NewAmount, req.ChangeReason, userID, now).Error; err != nil {
			return err
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "报价修改失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// GetAmountHistory 获取报价修改历史
func (h *BusinessHandler) GetAmountHistory(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	// 租户数据隔离：只能查看本租户跟进记录的历史
	var curFollow biz.BizFollowUp
	if err := h.db.Select("tenant_id").First(&curFollow, id).Error; err != nil {
		response.Error(c, 500, "跟进记录不存在")
		return
	}
	if !tenant.TenantAccessible(c, curFollow.TenantID) {
		response.Forbidden(c, "无权限查看该跟进记录")
		return
	}
	var list []biz.BizFollowAmountHistory
	h.db.Table("t_follow_amount_history").
		Select("t_follow_amount_history.*, COALESCE(u.nick_name,'') AS nick_name").
		Joins("LEFT JOIN bff_user u ON t_follow_amount_history.user_id = u.id").
		Where("t_follow_amount_history.follow_id = ?", id).
		Order("t_follow_amount_history.create_time DESC").
		Find(&list)
	if list == nil {
		list = []biz.BizFollowAmountHistory{}
	}
	response.Success(c, list)
}

// ListUsers 获取用户列表（用于指派跟进人）
func (h *BusinessHandler) ListUsers(c *gin.Context) {
	var users []struct {
		UserID   int64  `gorm:"column:id" json:"userId"`
		NickName string `gorm:"column:nick_name" json:"nickName"`
		Avatar   string `json:"avatar"`
	}
	// 只返回本租户可用用户，避免跟进指派/审核人等下拉出现其它租户账号
	query := h.db.Table("bff_user").Where("status = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	// 按“能登录该 APP”过滤（app 为空则不过滤，兼容老调用方）。
	// 转移/指派候选人只能是能登本端的人：allowed_apps 含该端，或持有管理员角色
	// （admin/tenant_*），与 auth.isAllowedApp 的口径一致。
	if app := strings.TrimSpace(c.Query("app")); app != "" {
		query = query.Where(`(FIND_IN_SET(?, REPLACE(COALESCE(allowed_apps, ''), ' ', '')) > 0
			OR EXISTS (SELECT 1 FROM bff_role r
				WHERE (r.role_key = 'admin' OR r.role_key LIKE 'tenant_%')
				  AND FIND_IN_SET(r.id, REPLACE(COALESCE(bff_user.role_ids, ''), ' ', '')) > 0))`, app)
	}
	query.Select("id, nick_name, COALESCE(avatar,'') AS avatar").Order("id").Find(&users)
	if users == nil {
		users = []struct {
			UserID   int64  `gorm:"column:id" json:"userId"`
			NickName string `gorm:"column:nick_name" json:"nickName"`
			Avatar   string `json:"avatar"`
		}{}
	}
	response.Success(c, users)
}

// ListKeyCompanies 重点企业列表（company_type >= 2 视为重点企业）
func (h *BusinessHandler) ListKeyCompanies(c *gin.Context) {
	var list []biz.BizCustomer
	query := h.db.Where("is_delete = 0 AND company_type >= ?", 2)
	// 租户数据隔离
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("company_type DESC, create_time DESC").Find(&list)
	response.Success(c, list)
}

// TransferFollowOwner 转移跟进负责人（管理端：把跟进转给其他业务员）
func (h *BusinessHandler) TransferFollowOwner(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		UserID int64 `json:"userId"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.UserID <= 0 {
		response.BadRequest(c, "参数错误：userId 必填")
		return
	}
	// 租户数据隔离：只能转移本租户跟进记录（带 id：通知跳转详情要用 bizId）
	var curFollow biz.BizFollowUp
	if err := h.db.Select("id, tenant_id, title").First(&curFollow, id).Error; err != nil {
		response.Error(c, 500, "跟进记录不存在")
		return
	}
	if !tenant.TenantAccessible(c, curFollow.TenantID) {
		response.Forbidden(c, "无权限操作该跟进记录")
		return
	}
	// 目标用户须为同租户正常状态用户
	var cnt int64
	h.db.Table("bff_user").Where("id = ? AND tenant_id = ? AND status = '0'", req.UserID, curFollow.TenantID).Count(&cnt)
	if cnt == 0 {
		response.BadRequest(c, "目标业务员不存在或不属于当前租户")
		return
	}
	// 只能转给能登录业务端的人（含管理员）
	if !h.canLoginApp(req.UserID, "business") {
		response.BadRequest(c, "只能转给可登录业务端的人员")
		return
	}
	if err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&biz.BizFollowUp{}).Where("id = ?", id).Updates(map[string]interface{}{
			"user_id":     req.UserID,
			"update_time": time.Now(),
		}).Error; err != nil {
			return err
		}
		// 新负责人同步加入指派列表，便于协同查看
		var exist int64
		tx.Table("t_follow_user").Where("follow_id = ? AND user_id = ?", id, req.UserID).Count(&exist)
		if exist == 0 {
			if err := tx.Exec("INSERT INTO t_follow_user (follow_id, user_id) VALUES (?, ?)", id, req.UserID).Error; err != nil {
				return err
			}
		}
		return nil
	}); err != nil {
		response.Error(c, 500, "转移负责人失败: "+err.Error())
		return
	}
	// 提醒新负责人接手
	h.notifyFollowTransferred(c, &curFollow, req.UserID)
	response.Success(c, nil)
}

// FinanceTrendPoint 收入趋势点（按月）
// 注意：SQL 别名驼峰需 gorm column tag 才能被 Scan 匹配（DBName 规则）
type FinanceTrendPoint struct {
	Month          string  `json:"month" gorm:"column:month"`
	ContractCount  int64   `json:"contractCount" gorm:"column:contractCount"`
	ContractAmount float64 `json:"contractAmount" gorm:"column:contractAmount"`
	PaidAmount     float64 `json:"paidAmount" gorm:"column:paidAmount"`
	UnpaidAmount   float64 `json:"unpaidAmount" gorm:"column:unpaidAmount"`
}

// FinanceStatsResp 收入统计响应
type FinanceStatsResp struct {
	ContractCount  int64               `json:"contractCount" gorm:"column:contractCount"`
	ContractAmount float64             `json:"contractAmount" gorm:"column:contractAmount"`
	PaidAmount     float64             `json:"paidAmount" gorm:"column:paidAmount"`
	UnpaidAmount   float64             `json:"unpaidAmount" gorm:"column:unpaidAmount"`
	Trend          []FinanceTrendPoint `json:"trend"`
}

// GetFinanceStats 收入统计（合同维度）：当月汇总 + 近 12 个月趋势
// 口径：已生效合同（status=1）按合同日期归属月份
func (h *BusinessHandler) GetFinanceStats(c *gin.Context) {
	year := c.DefaultQuery("year", strconv.Itoa(time.Now().Year()))
	month := c.DefaultQuery("month", strconv.Itoa(int(time.Now().Month())))
	if len(month) == 1 {
		month = "0" + month
	}
	monthPrefix := year + "-" + month

	cond := " AND is_delete = 0 AND status = 1"
	args := []interface{}{}
	if tid, enforce := tenant.FromRequest(c); enforce {
		cond += " AND tenant_id = ?"
		args = append(args, tid)
	}
	var resp FinanceStatsResp
	// 未收按「合同金额 - 已收」计算：unpaid_amount 列仅收款登记时回写，存量合同列值不可靠
	h.db.Raw(`SELECT COUNT(1) contractCount, IFNULL(SUM(contract_amount),0) contractAmount,
                IFNULL(SUM(paid_amount),0) paidAmount, IFNULL(SUM(contract_amount)-SUM(paid_amount),0) unpaidAmount
                FROM t_contract WHERE DATE_FORMAT(contract_date, '%Y-%m') = ?`+cond,
		append([]interface{}{monthPrefix}, args...)...).Scan(&resp)
	h.db.Raw(`SELECT DATE_FORMAT(contract_date, '%Y-%m') month, COUNT(1) contractCount, IFNULL(SUM(contract_amount),0) contractAmount, IFNULL(SUM(paid_amount),0) paidAmount, IFNULL(SUM(contract_amount)-SUM(paid_amount),0) unpaidAmount
                FROM t_contract WHERE contract_date >= DATE_SUB(CURDATE(), INTERVAL 11 MONTH)`+cond+
		` GROUP BY DATE_FORMAT(contract_date, '%Y-%m') ORDER BY month`, args...).Scan(&resp.Trend)
	if resp.Trend == nil {
		resp.Trend = []FinanceTrendPoint{}
	}
	response.Success(c, resp)
}
