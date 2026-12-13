package handler

import (
	"fmt"
	"log"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/jpush"
	"github.com/snowflake/erp/common/notify"
	"github.com/snowflake/erp/common/response"
	ntf "github.com/snowflake/erp/services/notification/model"
)

// BizNotifyReq 业务事件通知请求（Go 服务间内部调用，不由 PC 端/APP 直接发起）
//
// 与 PC 管理端的 send-tasks（人工群发、bizType=system）不同：这里由业务服务在
// 具体事件上定向发给相关人（合同提交待审核 → 审核人，审核结果 → 业务员，
// 跟进转移 → 新负责人），并带上 bizType/bizId，客户端消息中心据此跳详情页。
type BizNotifyReq struct {
	ReceiverIDs []int64 `json:"receiverIds"`
	SenderID    int64   `json:"senderId"`
	Title       string  `json:"title"`
	Content     string  `json:"content"`
	BizType     string  `json:"bizType"`
	BizID       int64   `json:"bizId"`
	App         string  `json:"app"`       // 极光端标识，决定用哪个端的 AppKey
	AliasType   string  `json:"aliasType"` // supplier=供应商域，留空=用户域
}

// NotifyBizEvent 业务事件通知：先落库，再尽力推送
//
// 落库与推送刻意分开处理：/push 是「推送优先」，指定端没有极光凭据会被直接拒绝，
// 连历史记录都写不下来。业务事件即使碰上极光未配置/推送失败，端内消息中心也应该
// 能看到这条消息，所以这里推送失败只记日志、在响应里回传原因，不影响接口成功。
func (h *NotificationHandler) NotifyBizEvent(c *gin.Context) {
	var req BizNotifyReq
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}
	ids := dedupPositiveIDs(req.ReceiverIDs)
	if len(ids) == 0 {
		response.BadRequest(c, "接收人不能为空")
		return
	}
	if strings.TrimSpace(req.Title) == "" || strings.TrimSpace(req.Content) == "" {
		response.BadRequest(c, "标题和内容不能为空")
		return
	}
	if strings.TrimSpace(req.BizType) == "" {
		response.BadRequest(c, "bizType 不能为空")
		return
	}

	// 1. 落库。端域按 user/supplier 区分，避免两端 receiver_id 撞号导致消息串域
	domain := "user"
	if req.AliasType == "supplier" {
		domain = "supplier"
	}
	now := time.Now()
	rows := make([]ntf.NtfNotification, 0, len(ids))
	for _, id := range ids {
		rows = append(rows, ntf.NtfNotification{
			Title:      req.Title,
			Content:    req.Content,
			Type:       "biz",
			SenderID:   req.SenderID,
			ReceiverID: id,
			App:        domain,
			IsRead:     "0",
			BizType:    req.BizType,
			BizID:      req.BizID,
			CreateTime: now,
		})
	}
	if err := h.db.Create(&rows).Error; err != nil {
		response.ServerError(c, "通知保存失败: "+err.Error())
		return
	}

	// 2. 尽力推送。凭据缺失或推送失败都降级为「仅消息中心可见」
	pushed := false
	pushMsg := ""
	// 推送客户端 key 沿与 send-tasks 同一套映射（purchase = 默认应用）
	client := h.pushClients[appPushKey(req.App)]
	if client == nil {
		pushMsg = fmt.Sprintf("端 %s 未配置极光凭据，仅落库", req.App)
		log.Printf("[业务通知] %s bizType=%s bizId=%d", pushMsg, req.BizType, req.BizID)
	} else {
		aliasPrefix := "user_"
		if domain == "supplier" {
			aliasPrefix = "supplier_"
		}
		aliases := make([]string, 0, len(ids))
		for _, id := range ids {
			aliases = append(aliases, fmt.Sprintf("%s%d", aliasPrefix, id))
		}
		extras := map[string]string{"bizType": req.BizType}
		if req.BizID > 0 {
			extras["bizId"] = strconv.FormatInt(req.BizID, 10)
		}
		if _, err := client.PushByAlias(aliases, jpush.PushOptions{
			Title:  req.Title,
			Alert:  req.Content,
			Extras: extras,
			Sound:  "default",
		}); err != nil {
			pushMsg = "推送失败: " + err.Error()
			log.Printf("[业务通知] %s bizType=%s bizId=%d", pushMsg, req.BizType, req.BizID)
		} else {
			pushed = true
		}
	}

	response.Success(c, gin.H{
		"receiverIds": ids,
		"storedCount": len(rows),
		"pushed":      pushed,
		"pushMsg":     pushMsg,
	})
}

// dedupPositiveIDs 过滤非法 id 并去重（保持传入顺序），避免同一事件给同一个人发多条
func dedupPositiveIDs(ids []int64) []int64 {
	seen := make(map[int64]bool, len(ids))
	out := make([]int64, 0, len(ids))
	for _, id := range ids {
		if id <= 0 || seen[id] {
			continue
		}
		seen[id] = true
		out = append(out, id)
	}
	return out
}

// InternalOnly 内部端点鉴权中间件。
//
// 部署时给 notification 服务设置 INTERNAL_API_SECRET，/biz-events 只接受带该密钥的
// 服务间直连调用；网关转发前会剥掉客户端传来的同名头，所以 APP/PC 伪造不了。
// 未配置密钥时不校验（本地开发与尚未配置的部署环境保持可用），但会打一条告警日志。
func InternalOnly() gin.HandlerFunc {
	secret := strings.TrimSpace(os.Getenv("INTERNAL_API_SECRET"))
	if secret == "" {
		log.Printf("[通知服务] 未配置 INTERNAL_API_SECRET，/biz-events 当前无鉴权保护")
		return func(c *gin.Context) { c.Next() }
	}
	return func(c *gin.Context) {
		if c.GetHeader(notify.InternalSecretHeader) != secret {
			response.Forbidden(c, "内部接口，不允许外部调用")
			c.Abort()
			return
		}
		c.Next()
	}
}
