package main

import (
	"log"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/health"
	"github.com/snowflake/erp/common/middleware"
	"github.com/snowflake/erp/common/uploader"
	"github.com/snowflake/erp/services/admin/api/handler"
)

func main() {
	// 初始化公共组件（日志、数据库、Redis、Nacos 注册）
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-admin",
		Port: 8089,
	})
	db := database.GetDB()

	// 文件管理页直接 LIST 当前生效的桶，需要与 gateway 同一份上传器实例。
	// 上传动作仍只在 gateway（/api/upload/*），这里只读：不新增写入路径。
	uploader.Init(db)

	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	api := r.Group("/api/admin")
	h := handler.NewAdminHandler(db)
	h.RegisterRoutes(api)

	health.Register(r, "admin")

	// 优雅关闭：收到 SIGTERM 后先摘注册、再排空在途请求
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
