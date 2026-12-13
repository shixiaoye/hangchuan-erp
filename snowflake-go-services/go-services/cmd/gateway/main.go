package main

import (
	"log"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/config"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/middleware"
	nacos "github.com/snowflake/erp/common/nacos"
	cmredis "github.com/snowflake/erp/common/redis"
	"github.com/snowflake/erp/common/uploader"
	"github.com/snowflake/erp/services/gateway/api/handler"
)

func main() {
	cfg := config.Load()

	// 从 Nacos 配置中心加载配置（Nacos 优先）
	bootstrap.LoadNacosConfig(cfg, "snowflake-gateway")

	// Gateway 需要 Redis（Token 黑名单）、Nacos（服务发现）和 MySQL（OSS 配置动态读取）
	cmredis.Init(&cfg.Redis)
	nacos.Init(&cfg.Nacos)
	// 注册 Gateway 自身到 Nacos
	nacos.RegisterService("snowflake-gateway", cfg.Server.Host, cfg.Server.Port)

	// 初始化数据库（用于读取 file_storage_config 中的文件存储配置，支持多厂商动态切换）
	db := database.Init(&cfg.Database)
	uploader.Init(db)

	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	h := handler.NewGatewayHandler(cfg, db)
	h.RegisterRoutes(r)

	// 网关不走 bootstrap.Init，自己登记一个摘除注册的钩子；
	// 否则重启时它会带着 Nacos 里的旧实例信息一起消失，多网关场景下只能等心跳超时。
	bootstrap.OnPreShutdown(func() {
		nacos.DeregisterService("snowflake-gateway", cfg.Server.Host, cfg.Server.Port)
	})

	// 优雅关闭：不再接新连接并等在途请求跑完（网关的长连接/大上传依赖这一步）
	if err := bootstrap.Run(r, cfg); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}
