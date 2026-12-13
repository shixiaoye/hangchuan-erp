package main

import (
	"log"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/auth"
	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/health"
	"github.com/snowflake/erp/common/middleware"
	"github.com/snowflake/erp/services/upms/api/handler"
)

func main() {
	// 初始化公共组件（日志、数据库、Redis、Nacos 注册）
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-upms",
		Port: 8083,
	})
	db := database.GetDB()

	jwtService := auth.NewJWTService(cfg.JWT.Secret, time.Duration(cfg.JWT.Expire), time.Duration(cfg.JWT.RefreshExp))

	// 创建 HTTP 服务器
	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	// 注册路由
	api := r.Group("/api/upms")
	upmsHandler := handler.NewUPMSHandler(db)
	upmsHandler.RegisterRoutes(api, middleware.AuthMiddleware(jwtService))

	// 健康检查
	health.Register(r, "upms")

	// 优雅关闭：收到 SIGTERM 后先摘注册、再排空在途请求
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
