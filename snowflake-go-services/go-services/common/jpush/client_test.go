package jpush

import (
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

const (
	testAppKey       = "test-app-key"
	testMasterSecret = "test-master-secret"
)

// 测试按 alias 推送的请求体结构与鉴权头
func TestPushByAliasRequest(t *testing.T) {
	var gotBody map[string]interface{}
	var gotAuth string

	// mock 极光服务器：校验鉴权头与请求体后返回成功
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotAuth = r.Header.Get("Authorization")
		body, _ := io.ReadAll(r.Body)
		_ = json.Unmarshal(body, &gotBody)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"sendno":"1","msg_id":"123456"}`))
	}))
	defer srv.Close()

	c := NewClient(testAppKey, testMasterSecret, srv.URL)
	result, err := c.PushByAlias([]string{"user_100", "user_200"}, PushOptions{
		Title:  "测试标题",
		Alert:  "测试内容",
		Extras: map[string]string{"bizType": "contract"},
		Sound:  "default",
		Badge:  "+1",
	})
	if err != nil {
		t.Fatalf("PushByAlias 返回错误: %v", err)
	}

	// 1. 鉴权头 = Basic base64(appKey:masterSecret)
	expectAuth := "Basic " + base64.StdEncoding.EncodeToString([]byte(testAppKey+":"+testMasterSecret))
	if gotAuth != expectAuth {
		t.Errorf("鉴权头错误，got=%q want=%q", gotAuth, expectAuth)
	}

	// 2. platform 为 android/ios
	platform, ok := gotBody["platform"].([]interface{})
	if !ok || len(platform) != 2 {
		t.Fatalf("platform 应为 [android,ios]，got=%v", gotBody["platform"])
	}

	// 3. audience.alias
	audience := gotBody["audience"].(map[string]interface{})
	alias, _ := audience["alias"].([]interface{})
	if len(alias) != 2 || alias[0] != "user_100" || alias[1] != "user_200" {
		t.Errorf("alias 列表错误, got=%v", alias)
	}

	// 4. options.apns_production = false（开发证书）
	options := gotBody["options"].(map[string]interface{})
	if options["apns_production"] != false {
		t.Errorf("apns_production 应为 false(开发), got=%v", options["apns_production"])
	}

	// 5. 返回解析
	if result.MsgID != "123456" {
		t.Errorf("msg_id 解析错误, got=%v", result.MsgID)
	}
}

// 测试错误响应（status != 200）能返回极光错误码
func TestPushByAliasError(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = w.Write([]byte(`{"error":{"code":1002,"message":"鉴权失败"}}`))
	}))
	defer srv.Close()

	c := NewClient(testAppKey, testMasterSecret, srv.URL)
	_, err := c.PushByAlias([]string{"user_1"}, PushOptions{Alert: "x"})
	if err == nil {
		t.Fatal("错误响应时应返回 error")
	}
	if !strings.Contains(err.Error(), "1002") || !strings.Contains(err.Error(), "鉴权失败") {
		t.Errorf("错误信息应包含极光错误码/消息, got=%v", err)
	}
}

// 测试参数校验：空别名 / 空内容时应报错，正常参数走 mock 服务器
func TestPushByAliasValidation(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"sendno":"1","msg_id":"123456"}`))
	}))
	defer srv.Close()

	c := NewClient(testAppKey, testMasterSecret, srv.URL)
	if _, err := c.PushByAlias(nil, PushOptions{Alert: "x"}); err == nil {
		t.Error("空 alias 应报错")
	}
	if _, err := c.PushByAlias([]string{"user_1"}, PushOptions{Alert: ""}); err == nil {
		t.Error("空 alert 应报错")
	}
	if _, err := c.PushByAlias([]string{"user_1"}, PushOptions{Alert: "x"}); err != nil {
		t.Errorf("正常参数不应报错: %v", err)
	}
}
