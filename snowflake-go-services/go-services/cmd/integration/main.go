package main

import (
	"log"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/health"
	"github.com/snowflake/erp/common/middleware"
	"github.com/snowflake/erp/services/integration/api/handler"
)

func main() {
	// 初始化公共组件（日志、数据库、Redis、Nacos 注册）
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-integration",
		Port: 8091,
	})
	db := database.GetDB()

	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	api := r.Group("/api/integration")
	h := handler.NewIntegrationHandler(db)
	h.RegisterRoutes(api)

	health.Register(r, "integration")

	// 优雅关闭：收到 SIGTERM 后先摘注册、再排空在途请求
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
