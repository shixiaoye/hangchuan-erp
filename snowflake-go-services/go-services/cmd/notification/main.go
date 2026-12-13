package main

import (
	"log"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/health"
	"github.com/snowflake/erp/common/jpush"
	"github.com/snowflake/erp/common/middleware"
	"github.com/snowflake/erp/services/notification/api/handler"
)

func main() {
	// 初始化公共组件（日志、数据库、Redis、Nacos 注册）
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-notification",
		Port: 8090,
	})
	db := database.GetDB()

	// 极光推送客户端：默认应用（顶层 app_key）+ 各端独立应用（jpush.apps，按 /push 的 app 参数选用）
	pushClients := map[string]handler.PushService{}
	if cfg.JPush.AppKey != "" {
		pushClients[""] = jpush.NewClient(cfg.JPush.AppKey, cfg.JPush.MasterSecret, cfg.JPush.PushURL)
	}
	for name, appCfg := range cfg.JPush.Apps {
		pushClients[name] = jpush.NewClient(appCfg.AppKey, appCfg.MasterSecret, appCfg.PushURL)
	}

	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	api := r.Group("/api/notification")
	h := handler.NewNotificationHandler(db, pushClients)
	h.RegisterRoutes(api)

	// 系统消息发送任务（PC 管理端）：创建/列表/取消 + 指定 APP 用户列表
	api.POST("/send-tasks", h.CreateSendTask)
	api.GET("/send-tasks", h.ListSendTasks)
	api.DELETE("/send-tasks/:id", h.CancelSendTask)
	api.GET("/send-tasks/users", h.ListAppUsers)

	// 定时发送扫描：每 30 秒检查一次到期任务
	h.StartScheduler(30 * time.Second)

	health.Register(r, "notification")

	// 优雅关闭：收到 SIGTERM 后先摘注册、再排空在途请求
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
