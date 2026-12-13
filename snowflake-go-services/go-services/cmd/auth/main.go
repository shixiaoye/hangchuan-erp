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
	"github.com/snowflake/erp/services/auth/api/handler"
)

func main() {
	// 初始化公共组件（日志、数据库、Redis、Nacos 注册）
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-auth",
		Port: 8082,
	})
	db := database.GetDB()

	// 初始化 JWT 服务
	jwtService := auth.NewJWTService(cfg.JWT.Secret, time.Duration(cfg.JWT.Expire), time.Duration(cfg.JWT.RefreshExp))

	// 创建 HTTP 服务器
	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	// 注册路由
	api := r.Group("/api/auth")
	authHandler := handler.NewAuthHandler(db, jwtService)
	api.POST("/login", authHandler.Login)
	api.POST("/logout", authHandler.Logout)
	api.GET("/captchaImage", authHandler.GetCaptcha)
	api.POST("/refresh", authHandler.RefreshToken)
	api.POST("/unlock", authHandler.Unlock) // 锁屏解锁（与登录同级：用户名+密码）

	authGroup := r.Group("/api")
	authGroup.Use(middleware.AuthMiddleware(jwtService))
	authGroup.GET("/user/getInfo", authHandler.GetUserInfo)

	// 健康检查
	health.Register(r, "auth")

	// 优雅关闭：收到 SIGTERM 后先摘注册、再排空在途请求
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
