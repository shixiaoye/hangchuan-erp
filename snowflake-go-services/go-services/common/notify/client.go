package notify

import (
	"bytes"
	"context"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"time"
)

// InternalSecretHeader 服务间内部调用密钥头。
// 网关转发前会剥掉客户端传来的同名头（见 gateway.go），所以只有内网直连的服务能带上它。
const InternalSecretHeader = "X-Internal-Secret"

// 业务事件类型标识（写入 ntf_notification.biz_type 与极光 extras，客户端据此跳转详情页）
const (
	BizTypeContract = "contract"
	BizTypeFollowUp = "follow_up"
	BizTypeCustomer = "customer"
	BizTypeIntent   = "intent"
)

// Event 一次业务事件通知的内容
type Event struct {
	BizType   string `json:"bizType"`
	BizID     int64  `json:"bizId"`
	Title     string `json:"title"`
	Content   string `json:"content"`
	SenderID  int64  `json:"senderId"`
	App       string `json:"app"`       // 极光端标识（business/production/...），决定用哪个端的 AppKey
	AliasType string `json:"aliasType"` // supplier=供应商域别名，留空=用户域
}

// BaseURL notification 服务地址。
// 各服务在 host 网络下互相直连（与网关静态降级路由 127.0.0.1:8082~8092 同一套约定），
// 需要指向别处时用 NOTIFICATION_BASE_URL 覆盖。
func BaseURL() string {
	if url := os.Getenv("NOTIFICATION_BASE_URL"); url != "" {
		return url
	}
	return "http://127.0.0.1:8090"
}

// Secret 内部调用密钥（与 notification 服务的 INTERNAL_API_SECRET 保持一致），未配置时为空
func Secret() string {
	return os.Getenv("INTERNAL_API_SECRET")
}

// Send 异步发出业务事件通知（fire-and-forget）。
//
// 调用点通常紧跟在业务写库成功之后：通知只是附加价值，绝不能因为推送服务
// 挂了/超时就把已经成功的业务操作反馈成失败，因此这里单独起 goroutine，
// 5s 超时、panic 兜底，失败只打日志。
func Send(receiverIDs []int64, ev Event) {
	if len(receiverIDs) == 0 {
		return
	}
	go send(receiverIDs, ev)
}

func send(receiverIDs []int64, ev Event) {
	defer func() {
		if r := recover(); r != nil {
			log.Printf("[业务通知] 发送 panic 已兜底: %v", r)
		}
	}()

	payload := struct {
		ReceiverIDs []int64 `json:"receiverIds"`
		Event
	}{ReceiverIDs: receiverIDs, Event: ev}
	body, err := json.Marshal(payload)
	if err != nil {
		log.Printf("[业务通知] 序列化失败: %v", err)
		return
	}

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, http.MethodPost,
		BaseURL()+"/api/notification/biz-events", bytes.NewReader(body))
	if err != nil {
		log.Printf("[业务通知] 构造请求失败: %v", err)
		return
	}
	req.Header.Set("Content-Type", "application/json")
	if secret := Secret(); secret != "" {
		req.Header.Set(InternalSecretHeader, secret)
	}

	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		log.Printf("[业务通知] 调用通知服务失败 bizType=%s bizId=%d: %v", ev.BizType, ev.BizID, err)
		return
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		log.Printf("[业务通知] 通知服务返回异常 bizType=%s bizId=%d status=%d", ev.BizType, ev.BizID, resp.StatusCode)
		return
	}
	// 通知服务对推送失败是降级返回（200 + pushed=false），这里把原因打出来便于排障
	var out struct {
		Data struct {
			Pushed  bool   `json:"pushed"`
			PushMsg string `json:"pushMsg"`
		} `json:"data"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&out); err == nil && !out.Data.Pushed {
		log.Printf("[业务通知] 已落库但未推送成功 bizType=%s bizId=%d: %s",
			ev.BizType, ev.BizID, out.Data.PushMsg)
	}
}
