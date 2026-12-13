package health

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func init() { gin.SetMode(gin.TestMode) }

// okProbe / failProbe 构造固定结果的探测函数
func okProbe() func(context.Context) error {
	return func(context.Context) error { return nil }
}

func failProbe() func(context.Context) error {
	return func(context.Context) error { return errors.New("boom") }
}

// doRequest 调用 Handler 并解析响应
func doRequest(t *testing.T, extra ...Check) (int, resp) {
	t.Helper()
	r := gin.New()
	r.GET("/api/health", Handler("unittest", extra...))
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/api/health", nil))

	var body resp
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("响应不是合法 JSON: %v, body=%s", err, w.Body.String())
	}
	return w.Code, body
}

// TestCriticalFailureReturns503 关键依赖失败必须给出非 2xx，
// 否则 curl -f / 容器 healthcheck / 网关切流全部失效。
// 这里同时覆盖了"按名字覆盖默认 Check"的机制：不覆盖 mysql，单测里没有
// 真实 DB，默认 mysql 探测必然失败，就无法验证"只有非关键项挂掉"的组合。
func TestCriticalFailureReturns503(t *testing.T) {
	code, body := doRequest(t,
		Check{Name: "mysql", Probe: okProbe(), Critical: true},
		Check{Name: "nacos", Probe: failProbe(), Critical: true},
	)

	if code != http.StatusServiceUnavailable {
		t.Errorf("关键依赖失败应返回 503，实际 %d", code)
	}
	if body.Status != "down" {
		t.Errorf("关键依赖失败时 status 应为 down，实际 %q", body.Status)
	}
	if body.Checks["nacos"].Error == "" {
		t.Error("失败的检查项必须带 error 文案，否则运维只能看到 down 看不到原因")
	}
}

// TestNonCriticalFailureStays200 非关键项挂掉仍要 200（但状态标 degraded）。
// Redis 是本项目的既定降级场景：common/redis.Init 连不上时置 nil 继续运行，
// 若把它算成 503，一次 Redis 故障会让 12 个服务集体被踢出流量。
func TestNonCriticalFailureStays200(t *testing.T) {
	code, body := doRequest(t,
		Check{Name: "mysql", Probe: okProbe(), Critical: true},
		Check{Name: "redis", Probe: failProbe(), Critical: false},
	)

	if code != http.StatusOK {
		t.Errorf("非关键依赖失败应仍为 200，实际 %d", code)
	}
	if body.Status != "degraded" {
		t.Errorf("非关键依赖失败时 status 应为 degraded，实际 %q", body.Status)
	}
	if body.Checks["redis"].Critical {
		t.Error("同名 Check 应按 extra 覆盖默认值，redis 的 critical 应被改成 false")
	}
}

// TestAllOK 全通过：200 + ok，且服务名要回显（多实例排障时靠它定位）
// 必须同时覆盖 mysql 与 redis：单测环境里两个真实探测都拿不到连接，
// 只覆盖 mysql 会因默认 redis 项失败而变成 degraded。
func TestAllOK(t *testing.T) {
	code, body := doRequest(t,
		Check{Name: "mysql", Probe: okProbe(), Critical: true},
		Check{Name: "redis", Probe: okProbe(), Critical: false},
	)

	if code != http.StatusOK {
		t.Errorf("全通过应返回 200，实际 %d", code)
	}
	if body.Status != "ok" {
		t.Errorf("全通过时 status 应为 ok，实际 %q", body.Status)
	}
	if body.Service != "unittest" {
		t.Errorf("service 字段应回显，实际 %q", body.Service)
	}
	if body.UptimeS < 0 {
		t.Errorf("uptime_s 异常: %d", body.UptimeS)
	}
}

// TestProbeTimeout 探测函数挂住时必须在 probeTimeout 内被掐断，
// 否则 /api/health 自己变成 hang，比返回 503 更糟。
func TestProbeTimeout(t *testing.T) {
	hang := func(ctx context.Context) error {
		<-ctx.Done()
		return ctx.Err()
	}
	code, body := doRequest(t,
		Check{Name: "mysql", Probe: okProbe(), Critical: true},
		Check{Name: "hang", Probe: hang, Critical: false},
	)

	if code != http.StatusOK {
		t.Errorf("hang 项为非关键，应 200，实际 %d", code)
	}
	if body.Checks["hang"].Error == "" {
		t.Error("hang 项应因超时而失败并带 error，说明 ctx 超时生效了")
	}
	if body.Checks["hang"].CostMS > int64((probeTimeout * 3).Milliseconds()) {
		t.Errorf("探测未在超时内结束，实际耗时 %dms", body.Checks["hang"].CostMS)
	}
}

// resp 与 Handler 输出的 JSON 结构对应
type resp struct {
	Status  string          `json:"status"`
	Service string          `json:"service"`
	UptimeS int64           `json:"uptime_s"`
	Checks  map[string]item `json:"checks"`
}
