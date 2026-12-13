package jpush

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"
)

// pushURL 极光推送 REST API 地址（v3）
const defaultPushURL = "https://api.jpush.cn/v3/push"

// Client 极光推送 REST 客户端
// 使用标准库 net/http 手写，避免引入第三方依赖
type Client struct {
	appKey       string
	masterSecret string
	pushURL      string
	httpClient   *http.Client
}

// PushOptions 推送参数
type PushOptions struct {
	Title        string            // 通知标题（Android/iOS 均展示）
	Alert        string            // 通知内容（必须）
	Extras       map[string]string // 附加字段（客户端可读取的业务数据）
	Badge        string            // iOS 应用角标，如 "+1"
	Sound        string            // iOS 声音，默认 "default"
	ContentAvail bool              // iOS content-available（静默推送）
	TimeToLive   int               // 离线消息保留时长（秒），可选
	Production   bool              // apns_production：false=开发证书（未上架），true=生产证书
}

// PushResult 推送成功响应
type PushResult struct {
	Sendno string `json:"sendno"`
	MsgID  string `json:"msg_id"`
}

// NewClient 创建极光推送客户端
// pushURL 为空时使用默认地址；AppKey/MasterSecret 从配置注入
func NewClient(appKey, masterSecret, pushURL string) *Client {
	if pushURL == "" {
		pushURL = defaultPushURL
	}
	return &Client{
		appKey:       appKey,
		masterSecret: masterSecret,
		pushURL:      pushURL,
		httpClient:   &http.Client{Timeout: 10 * time.Second},
	}
}

// PushByAlias 按别名（alias）定向推送
// 适用于"推送给指定某个/几个用户"场景，别名规则为 user_{userId}
func (c *Client) PushByAlias(aliases []string, opts PushOptions) (*PushResult, error) {
	if c.appKey == "" || c.masterSecret == "" {
		return nil, fmt.Errorf("jpush: 缺少 appKey 或 masterSecret")
	}
	if len(aliases) == 0 {
		return nil, fmt.Errorf("jpush: alias 列表为空")
	}
	if opts.Alert == "" {
		return nil, fmt.Errorf("jpush: alert（推送内容）不能为空")
	}

	req := pushRequest{
		Platform:     []string{"android", "ios"},
		Audience:     audience{Alias: aliases},
		Notification: buildNotification(opts),
		Options: options{
			ApnsProduction: opts.Production,
			TimeToLive:     opts.TimeToLive,
		},
	}

	body, err := json.Marshal(req)
	if err != nil {
		return nil, fmt.Errorf("jpush: 序列化请求失败: %w", err)
	}

	httpReq, err := http.NewRequest(http.MethodPost, c.pushURL, bytes.NewReader(body))
	if err != nil {
		return nil, fmt.Errorf("jpush: 创建请求失败: %w", err)
	}
	httpReq.Header.Set("Content-Type", "application/json")
	httpReq.Header.Set("Authorization", "Basic "+c.auth())

	resp, err := c.httpClient.Do(httpReq)
	if err != nil {
		return nil, fmt.Errorf("jpush: 请求极光失败: %w", err)
	}
	defer resp.Body.Close()

	respBody, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK {
		var je jpushError
		_ = json.Unmarshal(respBody, &je)
		return nil, fmt.Errorf("jpush: 推送失败 status=%d code=%d message=%s",
			resp.StatusCode, je.Error.Code, je.Error.Message)
	}

	var result PushResult
	if err := json.Unmarshal(respBody, &result); err != nil {
		return nil, fmt.Errorf("jpush: 解析响应失败: %w", err)
	}
	return &result, nil
}

// auth 生成 Basic Auth 字段：base64(appKey:masterSecret)
func (c *Client) auth() string {
	return base64.StdEncoding.EncodeToString([]byte(c.appKey + ":" + c.masterSecret))
}

// buildNotification 构造通知内容（android/ios 分开，字段严格对齐极光文档）
func buildNotification(opts PushOptions) *notification {
	android := &androidNotif{Title: opts.Title, Alert: opts.Alert}
	if len(opts.Extras) > 0 {
		android.Extras = opts.Extras
	}

	ios := &iosNotif{
		Alert: iosAlert{Title: opts.Title, Body: opts.Alert},
	}
	if opts.Sound != "" {
		ios.Sound = opts.Sound
	} else {
		ios.Sound = "default"
	}
	if opts.Badge != "" {
		ios.Badge = opts.Badge
	}
	if len(opts.Extras) > 0 {
		ios.Extras = opts.Extras
	}
	ios.ContentAvailable = opts.ContentAvail

	return &notification{
		Alert:   opts.Alert,
		Android: android,
		IOS:     ios,
	}
}

// pushRequest 极光 v3/push 请求体
type pushRequest struct {
	Platform     []string      `json:"platform"`
	Audience     audience      `json:"audience"`
	Notification *notification `json:"notification"`
	Message      message       `json:"message,omitempty"`
	Options      options       `json:"options"`
}

type message struct {
	Title      string            `json:"title"`
	MsgContent string            `json:"msg_content"`
	Extras     map[string]string `json:"extras,omitempty"`
}

type audience struct {
	Alias []string `json:"alias,omitempty"`
}

type notification struct {
	Alert   string        `json:"alert"`
	Android *androidNotif `json:"android,omitempty"`
	IOS     *iosNotif     `json:"ios,omitempty"`
}

type androidNotif struct {
	Title  string            `json:"title"`
	Alert  string            `json:"alert"`
	Extras map[string]string `json:"extras,omitempty"`
}

type iosNotif struct {
	Alert            iosAlert          `json:"alert"`
	Sound            string            `json:"sound,omitempty"`
	Badge            string            `json:"badge,omitempty"`
	Extras           map[string]string `json:"extras,omitempty"`
	ContentAvailable bool              `json:"content-available,omitempty"`
}

type iosAlert struct {
	Title string `json:"title"`
	Body  string `json:"body"`
}

type options struct {
	ApnsProduction bool `json:"apns_production"`
	TimeToLive     int  `json:"time_to_live,omitempty"`
}

// jpushError 极光错误响应（{ "error": { "code":xxx, "message":"xxx" } }）
type jpushError struct {
	Error struct {
		Code    int    `json:"code"`
		Message string `json:"message"`
	} `json:"error"`
}
