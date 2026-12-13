package handler

import (
	"fmt"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/jpush"
	"github.com/snowflake/erp/common/response"
	ntf "github.com/snowflake/erp/services/notification/model"
	"gorm.io/gorm"
)

// PushService 极光推送能力接口，便于测试与替换实现
type PushService interface {
	PushByAlias(aliases []string, opts jpush.PushOptions) (*jpush.PushResult, error)
}

type NotificationHandler struct {
	db          *gorm.DB
	pushClients map[string]PushService // key: 应用名（"" 为默认应用），/push 按 app 参数选用
}

func NewNotificationHandler(db *gorm.DB, pushClients map[string]PushService) *NotificationHandler {
	if pushClients == nil {
		pushClients = map[string]PushService{}
	}
	return &NotificationHandler{db: db, pushClients: pushClients}
}

func (h *NotificationHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/list", h.ListNotifications)
	rg.POST("", h.CreateNotification)
	rg.PUT("/:id/read", h.MarkRead)
	rg.PUT("/read-all", h.MarkAllRead)
	rg.DELETE("/:id", h.DeleteNotification)
	rg.GET("/unread-count", h.UnreadCount)
	rg.GET("/templates", h.ListTemplates)
	rg.POST("/templates", h.CreateTemplate)
	rg.POST("/push", h.PushToUsers)
	rg.POST("/biz-events", InternalOnly(), h.NotifyBizEvent) // 服务间内部调用，不对外
}

func (h *NotificationHandler) ListNotifications(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	receiverID := c.Query("receiverId")
	app := c.Query("app") // 端域过滤（user/supplier），缺省不过滤（兼容旧客户端）

	var total int64
	var list []ntf.NtfNotification
	query := h.db.Model(&ntf.NtfNotification{})
	if receiverID != "" {
		query = query.Where("receiver_id = ?", receiverID)
	}
	if app != "" {
		query = query.Where("app = ?", app)
	}
	query.Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("create_time DESC").Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

func (h *NotificationHandler) CreateNotification(c *gin.Context) {
	var req ntf.NtfNotification
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	req.IsRead = "0"
	h.db.Create(&req)
	response.Success(c, req)
}

func (h *NotificationHandler) MarkRead(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var n ntf.NtfNotification
	if err := h.db.First(&n, id).Error; err != nil {
		response.Error(c, 404, "消息不存在")
		return
	}
	// 归属校验：本服务不解析 JWT，依赖网关注入的 X-User-Id。缺这道校验时，
	// 任意登录用户猜到消息 id 就能把别人的消息标已读/删除
	if uid := currentUserID(c); uid > 0 && n.ReceiverID != uid {
		response.Forbidden(c, "无权限操作该消息")
		return
	}
	if err := h.db.Model(&n).Update("is_read", "1").Error; err != nil {
		response.ServerError(c, "操作失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// MarkAllRead 全部标记已读（按 receiverId + 端域过滤，仅针对当前用户未读消息）
func (h *NotificationHandler) MarkAllRead(c *gin.Context) {
	receiverID := c.Query("receiverId")
	app := c.Query("app")
	query := h.db.Model(&ntf.NtfNotification{}).Where("is_read = 0")
	// receiverId 缺失时不得无条件更新（否则会把全站所有人的消息标为已读），退而按登录用户限定
	if receiverID == "" {
		if uid := currentUserID(c); uid > 0 {
			receiverID = strconv.FormatInt(uid, 10)
		}
	}
	if receiverID != "" {
		query = query.Where("receiver_id = ?", receiverID)
	}
	if app != "" {
		query = query.Where("app = ?", app)
	}
	query.Update("is_read", "1")
	response.Success(c, nil)
}

// DeleteNotification 删除单条消息
func (h *NotificationHandler) DeleteNotification(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var n ntf.NtfNotification
	if err := h.db.First(&n, id).Error; err != nil {
		response.Error(c, 404, "消息不存在")
		return
	}
	if uid := currentUserID(c); uid > 0 && n.ReceiverID != uid {
		response.Forbidden(c, "无权限删除该消息")
		return
	}
	if err := h.db.Delete(&ntf.NtfNotification{}, id).Error; err != nil {
		response.ServerError(c, "删除失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// currentUserID 网关注入的登录用户 id（网关会覆盖客户端伪造的同名请求头）
func currentUserID(c *gin.Context) int64 {
	uid, _ := strconv.ParseInt(c.GetHeader("X-User-Id"), 10, 64)
	return uid
}

func (h *NotificationHandler) UnreadCount(c *gin.Context) {
	receiverID := c.Query("receiverId")
	app := c.Query("app")
	var count int64
	query := h.db.Model(&ntf.NtfNotification{}).Where("is_read = 0")
	if receiverID != "" {
		query = query.Where("receiver_id = ?", receiverID)
	}
	if app != "" {
		query = query.Where("app = ?", app)
	}
	query.Count(&count)
	response.Success(c, gin.H{"unreadCount": count})
}

func (h *NotificationHandler) ListTemplates(c *gin.Context) {
	var list []ntf.NtfTemplate
	h.db.Where("status = 0").Find(&list)
	response.Success(c, list)
}

func (h *NotificationHandler) CreateTemplate(c *gin.Context) {
	var req ntf.NtfTemplate
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	h.db.Create(&req)
	response.Success(c, req)
}

// PushToUsersReq 定向推送请求
// 按 receiverIds 指定一个/多个接收者，服务端转为 alias（默认 user_{id}）推送给极光
// type=supplier 时使用 supplier_{id} 别名（供应商端独立极光应用）
// app 指定使用哪个端应用的 AppKey（如 purchase/supplier），空串使用默认应用
type PushToUsersReq struct {
	ReceiverIDs []int64 `json:"receiverIds"`
	Title       string  `json:"title"`
	Content     string  `json:"content"`
	BizType     string  `json:"bizType"`
	BizID       int64   `json:"bizId"`
	App         string  `json:"app"`
	Type        string  `json:"type"`
}

// PushToUsers 定向推送：写入通知记录并调用极光按 alias 推送
func (h *NotificationHandler) PushToUsers(c *gin.Context) {
	var req PushToUsersReq
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if len(req.ReceiverIDs) == 0 {
		response.BadRequest(c, "接收人不能为空")
		return
	}
	if req.Title == "" || req.Content == "" {
		response.BadRequest(c, "标题和内容不能为空")
		return
	}
	// 按 app 参数选择推送客户端（"" 默认应用；未知应用直接拒绝）
	pushSvc, ok := h.pushClients[req.App]
	if !ok {
		response.BadRequest(c, "未知推送应用: "+req.App)
		return
	}
	if pushSvc == nil {
		response.ServerError(c, "推送服务未配置")
		return
	}

	// 端域校验：supplier_ 别名只注册在供应商端极光应用，user_ 别名只注册在用户端应用
	// 参数组合错误会"推空"（极光返回成功但无人接收），这里直接拒绝（目前供应商端应用仅 supplier）
	if req.Type == "supplier" && req.App != "supplier" {
		response.BadRequest(c, "type=supplier 时 app 必须为 supplier")
		return
	}
	if req.Type != "supplier" && req.App == "supplier" {
		response.BadRequest(c, "供应商端应用只能推 type=supplier")
		return
	}

	// 1. 写入通知记录（复用通知中心，用户可在端内查看历史）
	//    app 按端域落库（user/supplier），避免两端 receiver_id 撞号导致消息串域
	app := "user"
	if req.Type == "supplier" {
		app = "supplier"
	}
	now := time.Now()
	for _, uid := range req.ReceiverIDs {
		n := ntf.NtfNotification{
			Title:      req.Title,
			Content:    req.Content,
			Type:       "push",
			ReceiverID: uid,
			App:        app,
			IsRead:     "0",
			BizType:    req.BizType,
			BizID:      req.BizID,
			CreateTime: now,
		}
		h.db.Create(&n)
	}

	// 2. 构造 alias 列表并推送给极光（type=supplier 时用 supplier_{id}）
	aliasPrefix := "user_"
	if req.Type == "supplier" {
		aliasPrefix = "supplier_"
	}
	aliases := make([]string, 0, len(req.ReceiverIDs))
	for _, uid := range req.ReceiverIDs {
		aliases = append(aliases, fmt.Sprintf("%s%d", aliasPrefix, uid))
	}
	extras := map[string]string{"bizType": req.BizType}
	if req.BizID != 0 {
		extras["bizId"] = strconv.FormatInt(req.BizID, 10)
	}

	result, err := pushSvc.PushByAlias(aliases, jpush.PushOptions{
		Title:  req.Title,
		Alert:  req.Content,
		Extras: extras,
		Sound:  "default",
	})
	if err != nil {
		response.ServerError(c, "推送失败: "+err.Error())
		return
	}

	response.Success(c, gin.H{
		"receiverIds": req.ReceiverIDs,
		"pushResult":  result,
	})
}
