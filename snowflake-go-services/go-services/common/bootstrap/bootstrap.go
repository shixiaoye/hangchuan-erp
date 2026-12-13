package bootstrap

import (
	"context"
	"errors"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/config"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/logger"
	cmnacos "github.com/snowflake/erp/common/nacos"
	cmredis "github.com/snowflake/erp/common/redis"
)

// drainTimeout 优雅关闭时留给在途请求的时间。
// 要同时满足两件事：比“网关从 Nacos 摘除本实例”的感知时间更长，以及给导入/报表这类
// 长请求留余地。注意 docker stop 默认 10s 就 SIGKILL，容器编排里需配 stop_grace_period。
const drainTimeout = 15 * time.Second

var (
	shutdownMu        sync.Mutex
	shutdownPreHooks  []func()
	shutdownPostHooks []func()
)

// OnPreShutdown 登记"停流量入口"阶段的钩子，在排水之前执行（如从 Nacos 摘除自己）。
func OnPreShutdown(hook func()) {
	shutdownMu.Lock()
	shutdownPreHooks = append(shutdownPreHooks, hook)
	shutdownMu.Unlock()
}

// OnPostShutdown 登记"收尾"阶段的钩子，在在途请求排空之后执行（如关连接池）。
func OnPostShutdown(hook func()) {
	shutdownMu.Lock()
	shutdownPostHooks = append(shutdownPostHooks, hook)
	shutdownMu.Unlock()
}

func runHooks(hooks []func()) {
	for _, h := range hooks {
		func() {
			defer func() {
				if r := recover(); r != nil {
					log.Printf("[Shutdown] 关闭钩子 panic，继续往后执行: %v", r)
				}
			}()
			h()
		}()
	}
}

// Run 启动 HTTP 服务并阻塞，收到退出信号时按「摘流量入口 → 停止接新连接并等在途请求
// 跑完 → 关基础设施」三步收尾。
//
// 为什么需要它：原先各 main.go 用 r.Run(addr)，而 Init 自己另起了一个信号协程直接
// os.Exit(0)——两处都在处理 SIGTERM，且那一刀会把正在处理的请求当场挖断。
// 现在信号只由 Run 一处拥有，Init 只把自己的两个阶段登记进来。
func Run(r *gin.Engine, cfg *config.Config) error {
	srv := &http.Server{
		Addr:              cfg.Server.Host + ":" + strconv.Itoa(cfg.Server.Port),
		Handler:           r,
		ReadHeaderTimeout: 10 * time.Second,
	}

	errCh := make(chan error, 1)
	go func() {
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
	}()
	log.Printf("[Server] 服务启动于 %s", srv.Addr)

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)

	select {
	case err := <-errCh:
		return err
	case sig := <-sigCh:
		// 退订信号：排水阶段再收到一次 SIGTERM/SIGINT 就直接退出，
		// 这是"卡住的关闭流程可以靠二次信号强杀"的标准行为，
		// 也避免测试/长期进程里信号订阅泄漏。
		signal.Stop(sigCh)
		log.Printf("[Server] 收到 %s，开始优雅关闭", sig)

		shutdownMu.Lock()
		pre := append([]func(){}, shutdownPreHooks...)
		post := append([]func(){}, shutdownPostHooks...)
		shutdownMu.Unlock()

		runHooks(pre)

		ctx, cancel := context.WithTimeout(context.Background(), drainTimeout)
		if err := srv.Shutdown(ctx); err != nil {
			log.Printf("[Shutdown] 等待在途请求结束超时: %v", err)
		} else {
			log.Printf("[Shutdown] 在途请求已排空，监听已关闭")
		}
		cancel()

		runHooks(post)
		return nil
	}
}

// ServiceConfig 服务启动配置
type ServiceConfig struct {
	Name string // 服务名
	Port int    // 服务端口
	Host string // 服务IP

	// 注册 Nacos 时使用的服务名，默认与 Name 一致
	NacosServiceName string

	// ExtraConfigServices：除自身之外还需要叠加加载哪些服务的 Nacos 配置
	// （ DataID 规则同自身： <name>-<env>.yml ）。给聚合进程用：一个进程同时
	// 挂多个领域路由时，被聚合服务的专属配置（比如 notification 的 jpush）不会丢。
	// 叠加发生在数据库/Redis 初始化之前，所以被叠的值能真正生效；后叠的覆盖先叠的。
	// 前提：各服务专属配置不互斥（当前 dev 命名空间里除了 app.name 与 jpush 外没别的键）。
	ExtraConfigServices []string

	// SkipNacosRegister：只做配置加载，不把本实例注册进注册中心。
	// 给 erp-dev 这种本机聚合进程用：它不是一个可部署单元（不在 compose 里），
	// 注册上去会让共享命名空间出现一个谁也不会去调用的假服务。
	// 网关走声明地址路由，不依赖发现，跳过它不影响可达性。
	SkipNacosRegister bool
}

// envToSuffix 环境名转配置文件后缀：development -> dev, production -> prod
func envToSuffix(env string) string { return EnvSuffix(env) }

// EnvSuffix 导出给需要按环境拼 Nacos DataID 的调用方（如 gateway 的路由表配置），
// 避免同一个映射规则在两处各写一遍、改一处漏一处。
func EnvSuffix(env string) string {
	if strings.HasPrefix(env, "dev") {
		return "dev"
	}
	if strings.HasPrefix(env, "prod") {
		return "prod"
	}
	if strings.HasPrefix(env, "test") {
		return "test"
	}
	return env
}

// LoadNacosConfig 从 Nacos 配置中心拉取公共配置与服务配置并合并到 cfg
// 配置中心优先：Nacos 配置 > 环境变量 > 默认值
// 服务可单独调用（如 gateway），bootstrap.Init 内部也会调用
func LoadNacosConfig(cfg *config.Config, serviceName string) {
	cmnacos.InitConfigClient(&cfg.Nacos)
	if !cmnacos.ConfigEnabled() {
		log.Println("[Nacos] 配置中心不可用，使用环境变量配置")
		return
	}

	suffix := envToSuffix(cfg.App.Env)
	commonDataID := fmt.Sprintf("common-%s.yml", suffix)
	svcDataID := fmt.Sprintf("%s-%s.yml", serviceName, suffix)

	// 公共配置
	if content, err := cmnacos.LoadConfig(commonDataID, cfg.Nacos.Group); err != nil {
		log.Printf("[Nacos] 拉取公共配置 %s 失败: %v", commonDataID, err)
	} else if content != "" {
		if err := cfg.MergeFromYAML([]byte(content)); err != nil {
			log.Printf("[Nacos] 解析公共配置 %s 失败: %v", commonDataID, err)
		} else {
			log.Printf("[Nacos] 已加载公共配置 %s", commonDataID)
		}
	}

	// 服务专属配置
	if content, err := cmnacos.LoadConfig(svcDataID, cfg.Nacos.Group); err != nil {
		log.Printf("[Nacos] 拉取服务配置 %s 失败: %v", svcDataID, err)
	} else if content != "" {
		if err := cfg.MergeFromYAML([]byte(content)); err != nil {
			log.Printf("[Nacos] 解析服务配置 %s 失败: %v", svcDataID, err)
		} else {
			log.Printf("[Nacos] 已加载服务配置 %s", svcDataID)
		}
	}

	// 监听配置变更
	cmnacos.ListenConfig(commonDataID, cfg.Nacos.Group, func(string) {})
	cmnacos.ListenConfig(svcDataID, cfg.Nacos.Group, func(string) {})
}

// Init 统一初始化：Nacos 配置中心 -> 日志、数据库、Redis -> Nacos 服务注册
// 返回配置
func Init(svc *ServiceConfig) *config.Config {
	cfg := config.Load()

	// 从 Nacos 配置中心加载配置（Nacos 优先）
	LoadNacosConfig(cfg, svc.Name)
	for _, extra := range svc.ExtraConfigServices {
		LoadNacosConfig(cfg, extra)
	}

	// 名义端口与监听端口对齐。
	// svc.Port（各 main.go 里写死的 8082~8092）以前只用于 Nacos 注册，监听用的是
	// cfg.Server.Port；而 Nacos 并未发布 server.port，不设 SERVER_PORT 时它默认就是 8080。
	// 结果是：服务实际 listens 8080、却向注册中心宣告 8086，网关从 Nacos 拿到的地址
	// 永远连不上（只能靠静态表），而且不开 SERVER_PORT 时多个服务会挤在 8080 上互斥。
	// 优先级仍按既定约定：显式 SERVER_PORT > Nacos 里的 server.port > 名义端口。
	if _, ok := os.LookupEnv("SERVER_PORT"); !ok && cfg.Server.Port == 8080 {
		cfg.Server.Port = svc.Port
	}
	// §3.13 安全加固（方案 a）：业务服务只读网关注入头、直连端口即可伪造身份/租户，
	// 故默认只绑回环 127.0.0.1。网关到业务服务本就走 127.0.0.1:808x 静态表（host 网络
	// 下与容器共享回环命名空间，Nacos 注册地址一并用它也与该口径一致），APP/PC 均经
	// 网关入口、从不直连业务端口，因此绑回环不改变任何正常链路。gateway 不走本 Init，
	// 对外监听不受影响。确需跨机直连（临时调试/非 host 网络）时用 SERVER_HOST 显式覆盖。
	if _, ok := os.LookupEnv("SERVER_HOST"); !ok {
		cfg.Server.Host = "127.0.0.1"
	}
	// 注册与注销一律用 cfg.Server.Port（真实监听端口）而不是名义 svc.Port：
	// 同机多实例（灰度/蓝绿的前提）靠 SERVER_PORT 区分，宣告错误端口的话
	// 网关从注册中心拿到的地址依旧连不上，且日志会谎报实例身份。
	// 默认场景下两者已经被上面分支对齐，此改动不改变现有行为。

	// 初始化日志
	logger.Init(&cfg.Log)

	// 初始化数据库
	database.Init(&cfg.Database)

	// 初始化 Redis（非阻塞，失败不影响启动）
	cmredis.Init(&cfg.Redis)

	// 初始化 Nacos 客户端并注册服务
	cmnacos.Init(&cfg.Nacos)

	// 注册服务到 Nacos
	host := svc.Host
	if host == "" {
		host = cfg.Server.Host
	}
	nacosName := svc.NacosServiceName
	if nacosName == "" {
		nacosName = svc.Name
	}
	if svc.SkipNacosRegister {
		log.Printf("[%s] 已跳过 Nacos 服务注册（聚合进程不是部署单元）", svc.Name)
	} else {
		cmnacos.RegisterService(nacosName, host, cfg.Server.Port)
	}

	// 优雅关闭的两个阶段交给 Run 编排：先摘除 Nacos 注册（网关下一轮刷新
	// 就不再发新流量），在途请求排空后才关 Redis/DB。
	// 没注册过就不能挂这个钩子：否则日志会谎称「已从 Nacos 摘除实例」。
	if !svc.SkipNacosRegister {
		OnPreShutdown(func() {
			log.Printf("[%s] 从 Nacos 摘除实例 %s:%d", svc.Name, host, cfg.Server.Port)
			cmnacos.DeregisterService(nacosName, host, cfg.Server.Port)
		})
	}
	OnPostShutdown(func() {
		cmredis.Close()
		database.Close()
		logger.Sync()
	})

	log.Printf("[%s] 服务初始化完成, 端口=%d", svc.Name, cfg.Server.Port)
	return cfg
}
