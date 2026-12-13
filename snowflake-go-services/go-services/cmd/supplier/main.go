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
	"github.com/snowflake/erp/services/supplier/api/handler"
)

func main() {
	// 初始化公共组件（日志、数据库、Redis、Nacos 注册）
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-supplier",
		Port: 8092,
	})
	db := database.GetDB()

	// 初始化 JWT 服务（与网关同一密钥，网关校验 token 后注入 X-User-Id）
	jwtService := auth.NewJWTService(cfg.JWT.Secret, time.Duration(cfg.JWT.Expire), time.Duration(cfg.JWT.RefreshExp))

	// 创建 HTTP 服务器
	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	// 注册路由（/supplier/** 认证 + /wechat/** 业务，白名单路径由网关放行）
	supplierHandler := handler.NewSupplierHandler(db, jwtService)
	supplierHandler.RegisterRoutes(r)

	// 健康检查（supplier 的 redis 用场：登录失败次数锁定 + token 黑名单，代码里已按
	// redis.Client == nil 降级，所以 redis 挂掉时应继续服务，只记 degraded）
	health.Register(r, "supplier")

	// 优雅关闭：收到 SIGTERM 后先摘注册、再排空在途请求
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
