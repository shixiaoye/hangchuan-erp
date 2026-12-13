// Package health 提供统一的依赖探活端点 /api/health。
//
// 为什么要下沉到 common：原先 11 个服务的 main.go 里都硬编码了
// c.JSON(200, gin.H{"status": "ok"})，只证明"进程在跑、端口能连"，
// 进程活着但连不上 MySQL 时同样返回 ok。网关要做多实例切流（以及容器
// healthcheck）时，这个假 ok 会把流量切进一个实际不可用的实例，
// 所以必须把"能响应"和"能干活"区分开。
package health

import (
	"context"
	"errors"
	"net/http"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/database"
	cmredis "github.com/snowflake/erp/common/redis"
)

// probeTimeout 单项探测超时。
// 定 1s 是为了给整端留够预算：本机/内网 ping 是毫秒级，真挂了这个时间一定耗尽；
// 同时必须小于 scripts/go-services.sh 里 curl -m 2，否则脚本会误判成"自己超时"。
const probeTimeout = time.Second

var startedAt = time.Now()

// Check 一项依赖探测。Critical 为 true 时该依赖失败会把 /api/health 打成 503。
type Check struct {
	Name     string
	Probe    func(ctx context.Context) error
	Critical bool
}

// item 单项探测结果（对外 JSON）
type item struct {
	OK       bool   `json:"ok"`
	Critical bool   `json:"critical"`
	CostMS   int64  `json:"cost_ms"`
	Error    string `json:"error,omitempty"`
}

// MySQLProbe 探测数据库。gorm 的 DB() 拿到底层 sql.DB 再 PingContext，
// 比执行 SELECT 1 更轻，且不会因 PrepareStmt 缓存产生额外开销。
func MySQLProbe() func(ctx context.Context) error {
	return func(ctx context.Context) error {
		db := database.GetDB()
		if db == nil {
			return errors.New("数据库未初始化")
		}
		sqlDB, err := db.DB()
		if err != nil {
			return err
		}
		return sqlDB.PingContext(ctx)
	}
}

// RedisProbe 探测 Redis。common/redis.Init 在连不上时把 Client 置 nil 并
// 以"无 Redis 模式"继续运行，所以这里必须处理 nil，不能直接解引用。
func RedisProbe() func(ctx context.Context) error {
	return func(ctx context.Context) error {
		client := cmredis.GetClient()
		if client == nil {
			return errors.New("Redis 未初始化（连接失败时无 Redis 模式运行）")
		}
		return client.Ping(ctx).Err()
	}
}

// DefaultChecks 所有服务共用的依赖探测。
// Redis 故意标为非关键：连不上 Redis 时业务接口仍可服务（除验证码/黑名单），
// 若算成关键项会把 common/redis 既定的降级设计变成"整个服务不可用"。
// 需要收紧的服务用 Register/Handler 的 extra 传同名 Check 覆盖。
func DefaultChecks() []Check {
	return []Check{
		{Name: "mysql", Probe: MySQLProbe(), Critical: true},
		{Name: "redis", Probe: RedisProbe(), Critical: false},
	}
}

// buildChecks 默认探测 + 服务自定义探测，同名以自定义为准（便于覆盖 Critical）
func buildChecks(extra []Check) []Check {
	merged := DefaultChecks()
	index := make(map[string]int, len(merged))
	for i, c := range merged {
		index[c.Name] = i
	}
	for _, c := range extra {
		if i, ok := index[c.Name]; ok {
			merged[i] = c
			continue
		}
		index[c.Name] = len(merged)
		merged = append(merged, c)
	}
	return merged
}

// Handler 构造 /api/health 的处理函数。
// 状态语义：所有关键依赖 OK -> 200 ok；关键依赖通过但有非关键失败 -> 200 degraded；
// 任一关键依赖失败 -> 503 down（这样 curl -f / 容器 healthcheck / 网关切流才能识别）。
func Handler(service string, extra ...Check) gin.HandlerFunc {
	checks := buildChecks(extra)

	return func(c *gin.Context) {
		results := make(map[string]item, len(checks))
		var mu sync.Mutex
		var wg sync.WaitGroup

		// 并行探测：总耗时取决于最慢的一项而不是各项之和
		for _, ch := range checks {
			wg.Add(1)
			go func(ch Check) {
				defer wg.Done()
				ctx, cancel := context.WithTimeout(c.Request.Context(), probeTimeout)
				defer cancel()
				start := time.Now()
				err := ch.Probe(ctx)
				res := item{
					OK:       err == nil,
					Critical: ch.Critical,
					CostMS:   time.Since(start).Milliseconds(),
				}
				if err != nil {
					res.Error = err.Error()
				}
				mu.Lock()
				results[ch.Name] = res
				mu.Unlock()
			}(ch)
		}
		wg.Wait()

		status, code := "ok", http.StatusOK
		for _, r := range results {
			if r.OK {
				continue
			}
			if r.Critical {
				status, code = "down", http.StatusServiceUnavailable
				break
			}
			status = "degraded"
		}

		c.JSON(code, gin.H{
			"status":   status,
			"service":  service,
			"uptime_s": int64(time.Since(startedAt).Seconds()),
			"checks":   results,
		})
	}
}

// Register 在引擎上挂载 /api/health。多数服务直接用这个即可。
//
//	health.Register(r, "warehouse")
//
// 需要额外依赖探测或收紧 Critical 时：
//
//	health.Register(r, "auth", health.Check{Name: "redis", Probe: health.RedisProbe(), Critical: true})
func Register(r *gin.Engine, service string, extra ...Check) {
	r.GET("/api/health", Handler(service, extra...))
}
