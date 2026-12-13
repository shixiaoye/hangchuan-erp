package handler

import (
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/jpush"
	"github.com/snowflake/erp/common/response"
	ntf "github.com/snowflake/erp/services/notification/model"
)

// 端标识 → 推送客户端 key 映射（"" = 默认应用=采购端）
// business/production/warehouse/admin/supplier 使用独立极光应用（Nacos jpush.apps 配置）
func appPushKey(app string) string {
	if app == "purchase" {
		return ""
	}
	return app
}

// userAppKeys 用户域各端应用的推送客户端 key（scope=all 时逐端推送，未配置的端自动跳过）
var userAppKeys = []string{"", "business", "production", "warehouse", "admin"}

// SendTaskReq 创建发送任务请求
type SendTaskReq struct {
	Title       string  `json:"title" binding:"required"`
	Content     string  `json:"content" binding:"required"`
	Scope       string  `json:"scope" binding:"required"` // all=全部人员 app=按可登录APP users=按APP选人
	App         string  `json:"app"`                      // scope=app/users 时的端标识
	ReceiverIDs []int64 `json:"receiverIds"`              // scope=users 时的接收者ID（供应商端为 t_supplier.id）
	SendTime    string  `json:"sendTime"`                 // 定时发送时间（空=立即发送）
	CreateBy    string  `json:"createBy"`
}

// pushTarget 推送目标：推送客户端 + 别名前缀 + 接收者ID列表
type pushTarget struct {
	clientKey   string
	aliasPrefix string
	ids         []int64
}

// parseSendTime 解析定时发送时间（RFC3339 或 2006-01-02T15:04，空=立即）
func parseSendTime(s string) (*time.Time, error) {
	s = strings.TrimSpace(s)
	if s == "" {
		return nil, nil
	}
	for _, layout := range []string{time.RFC3339, "2006-01-02T15:04:05", "2006-01-02T15:04", "2006-01-02 15:04:05", "2006-01-02 15:04"} {
		if t, err := time.ParseInLocation(layout, s, time.Local); err == nil {
			return &t, nil
		}
	}
	return nil, fmt.Errorf("时间格式不支持: %s", s)
}

// parseIDList 解析逗号分隔的 ID 字符串
func parseIDList(s string) []int64 {
	var ids []int64
	for _, part := range strings.Split(s, ",") {
		if id, err := strconv.ParseInt(strings.TrimSpace(part), 10, 64); err == nil && id > 0 {
			ids = append(ids, id)
		}
	}
	return ids
}

// CreateSendTask 创建系统消息发送任务
// sendTime 为空 → 立即发送并返回结果；sendTime 在未来 → 落库待发送（定时器扫描执行）
func (h *NotificationHandler) CreateSendTask(c *gin.Context) {
	var req SendTaskReq
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.Title == "" || req.Content == "" {
		response.BadRequest(c, "标题和内容不能为空")
		return
	}
	if req.Scope != "all" && req.Scope != "app" && req.Scope != "users" {
		response.BadRequest(c, "接收范围不合法")
		return
	}
	if req.Scope != "all" && req.App == "" {
		response.BadRequest(c, "请选择可登录APP")
		return
	}
	if req.Scope == "users" && len(req.ReceiverIDs) == 0 {
		response.BadRequest(c, "请选择接收人")
		return
	}

	sendTime, err := parseSendTime(req.SendTime)
	if err != nil {
		response.BadRequest(c, err.Error())
		return
	}

	task := &ntf.NtfSendTask{
		Title:       req.Title,
		Content:     req.Content,
		Scope:       req.Scope,
		App:         req.App,
		ReceiverIDs: joinIDs(req.ReceiverIDs),
		SendTime:    sendTime,
		Status:      "0",
		CreateBy:    req.CreateBy,
		CreateTime:  time.Now(),
	}

	// 定时发送（未来时间）：落库待发送，由调度器到点执行
	if sendTime != nil && sendTime.After(time.Now()) {
		if err := h.db.Create(task).Error; err != nil {
			response.ServerError(c, "创建任务失败: "+err.Error())
			return
		}
		response.Success(c, gin.H{"id": task.ID, "status": task.Status, "scheduled": true})
		return
	}

	// 立即发送：同步执行
	sent, err := h.executeSend(task)
	now := time.Now()
	task.Status = "1"
	task.SentCount = sent
	task.SentTime = &now
	if err != nil {
		task.FailMsg = truncate(err.Error(), 500)
	}
	if err := h.db.Create(task).Error; err != nil {
		response.ServerError(c, "保存任务失败: "+err.Error())
		return
	}
	response.Success(c, gin.H{"id": task.ID, "status": task.Status, "sentCount": sent, "failMsg": task.FailMsg})
}

// executeSend 执行发送：解析接收者 → 极光推送（按域/端分批）→ 落库通知记录
// 返回实际接收人数
func (h *NotificationHandler) executeSend(task *ntf.NtfSendTask) (int, error) {
	// 1. 解析接收者（按范围）
	var userIDs, supplierIDs []int64
	switch task.Scope {
	case "all":
		// 全部人员 = 全部用户 + 全部供应商
		h.db.Table("bff_user").Where("status = '0'").Pluck("id", &userIDs)
		h.db.Table("t_supplier").Where("del_flag = '0' OR del_flag IS NULL").Pluck("id", &supplierIDs)
	case "app":
		if task.App == "supplier" {
			h.db.Table("t_supplier").Where("del_flag = '0' OR del_flag IS NULL").Pluck("id", &supplierIDs)
		} else {
			h.db.Table("bff_user").Where("status = '0' AND allowed_apps LIKE ?", "%"+task.App+"%").Pluck("id", &userIDs)
		}
	case "users":
		ids := parseIDList(task.ReceiverIDs)
		if task.App == "supplier" {
			supplierIDs = ids
		} else {
			userIDs = ids
		}
	}

	// 2. 构造推送目标（用户域可能拆成多个端应用分别推送）
	var targets []pushTarget
	if len(userIDs) > 0 {
		if task.Scope == "all" {
			// 全部用户：对每个已配置的用户端应用逐端推送（端内登录的设备各自注册别名）
			for _, key := range userAppKeys {
				if h.pushClients[key] != nil {
					targets = append(targets, pushTarget{clientKey: key, aliasPrefix: "user_", ids: userIDs})
				}
			}
		} else {
			key := appPushKey(task.App)
			if h.pushClients[key] == nil {
				return 0, fmt.Errorf("端 %s 推送通道未配置（缺少极光凭据）", task.App)
			}
			targets = append(targets, pushTarget{clientKey: key, aliasPrefix: "user_", ids: userIDs})
		}
	}
	if len(supplierIDs) > 0 {
		if h.pushClients["supplier"] == nil {
			return 0, fmt.Errorf("供应商端推送通道未配置（缺少极光凭据）")
		}
		targets = append(targets, pushTarget{clientKey: "supplier", aliasPrefix: "supplier_", ids: supplierIDs})
	}
	if len(targets) == 0 {
		return 0, fmt.Errorf("没有可接收的人员")
	}

	// 3. 逐目标推送（极光 alias 单次上限 1000，按 500 分批）
	extras := map[string]string{"bizType": "system"}
	var failMsgs []string
	total := 0
	now := time.Now()
	for _, t := range targets {
		aliases := make([]string, 0, len(t.ids))
		for _, id := range t.ids {
			aliases = append(aliases, fmt.Sprintf("%s%d", t.aliasPrefix, id))
		}
		for start := 0; start < len(aliases); start += 500 {
			end := start + 500
			if end > len(aliases) {
				end = len(aliases)
			}
			_, err := h.pushClients[t.clientKey].PushByAlias(aliases[start:end], jpush.PushOptions{
				Title:  task.Title,
				Alert:  task.Content,
				Extras: extras,
				Sound:  "default",
			})
			if err != nil {
				failMsgs = append(failMsgs, fmt.Sprintf("%s:%s", t.aliasPrefix, err.Error()))
				continue
			}
			total += end - start
		}
	}
	// 极光推送状态：全部批次成功=成功，任一失败=失败（failMsg 记录原因）
	task.PushStatus = "1"
	if len(failMsgs) > 0 {
		task.PushStatus = "0"
	}

	// 4. 落库通知记录（端域隔离：user/supplier），记录失败情况
	app := "user"
	storeFailed := false
	for _, id := range userIDs {
		if err := h.db.Create(&ntf.NtfNotification{
			Title: task.Title, Content: task.Content, Type: "push",
			ReceiverID: id, App: app, IsRead: "0", CreateTime: now,
		}).Error; err != nil {
			storeFailed = true
		}
	}
	for _, id := range supplierIDs {
		if err := h.db.Create(&ntf.NtfNotification{
			Title: task.Title, Content: task.Content, Type: "push",
			ReceiverID: id, App: "supplier", IsRead: "0", CreateTime: now,
		}).Error; err != nil {
			storeFailed = true
		}
	}
	// 落库状态：全部写入成功=成功，任一失败=失败
	task.StoreStatus = "1"
	if storeFailed {
		task.StoreStatus = "0"
	}

	if len(failMsgs) > 0 {
		return total, fmt.Errorf("%s", strings.Join(failMsgs, "; "))
	}
	return total, nil
}

// ListSendTasks 发送任务列表（分页，倒序）
func (h *NotificationHandler) ListSendTasks(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	if page < 1 {
		page = 1
	}
	if size < 1 || size > 100 {
		size = 10
	}

	var total int64
	h.db.Model(&ntf.NtfSendTask{}).Count(&total)
	var tasks []ntf.NtfSendTask
	h.db.Order("id DESC").Offset((page - 1) * size).Limit(size).Find(&tasks)

	// 顶层 rows/total 格式（与 PC 端 getPage 兼容：{code, msg, rows, total}）
	c.JSON(200, gin.H{
		"code":  200,
		"msg":   "操作成功",
		"rows":  tasks,
		"total": total,
	})
}

// CancelSendTask 取消待发送任务
func (h *NotificationHandler) CancelSendTask(c *gin.Context) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	res := h.db.Model(&ntf.NtfSendTask{}).Where("id = ? AND status = '0'", id).Update("status", "2")
	if res.RowsAffected == 0 {
		response.BadRequest(c, "任务不存在或已发送")
		return
	}
	response.Success(c, gin.H{"id": id})
}

// ListAppUsers 指定 APP 的可接收用户列表
// app=supplier 返回供应商（t_supplier），其他端返回 allowed_apps 匹配的 bff_user
func (h *NotificationHandler) ListAppUsers(c *gin.Context) {
	app := c.Query("app")
	if app == "" {
		response.BadRequest(c, "缺少 app 参数")
		return
	}

	if app == "supplier" {
		var list []struct {
			ID   int64  `json:"id"`
			Name string `json:"name"`
		}
		h.db.Table("t_supplier").Select("id, supplier_name AS name").
			Where("del_flag = '0' OR del_flag IS NULL").Find(&list)
		response.Success(c, list)
		return
	}

	var list []struct {
		ID       int64  `json:"id"`
		Username string `json:"username"`
		NickName string `json:"nickName"`
	}
	h.db.Table("bff_user").Select("id, username, nick_name AS nick_name").
		Where("status = '0' AND allowed_apps LIKE ?", "%"+app+"%").Find(&list)
	response.Success(c, list)
}

// StartScheduler 启动定时发送扫描（goroutine）：每 interval 检查到期任务并执行
func (h *NotificationHandler) StartScheduler(interval time.Duration) {
	go func() {
		for {
			time.Sleep(interval)
			var tasks []ntf.NtfSendTask
			if err := h.db.Where("status = '0' AND send_time IS NOT NULL AND send_time <= ?", time.Now()).Find(&tasks).Error; err != nil {
				continue
			}
			for i := range tasks {
				task := &tasks[i]
				now := time.Now()
				sent, err := h.executeSend(task)
				task.Status = "1"
				task.SentCount = sent
				task.SentTime = &now
				if err != nil {
					task.FailMsg = truncate(err.Error(), 500)
				}
				h.db.Save(task)
			}
		}
	}()
}

func joinIDs(ids []int64) string {
	parts := make([]string, 0, len(ids))
	for _, id := range ids {
		parts = append(parts, strconv.FormatInt(id, 10))
	}
	return strings.Join(parts, ",")
}

func truncate(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}
