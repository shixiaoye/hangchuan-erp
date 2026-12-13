// Package erpdev 把 11 个业务服务挂进同一个 gin 引擎，让开发机一个进程就能跑起整条链路。
//
// 为什么只给开发环境用：测试/生产按 12 个独立容器部署，进程隔离本身就是
// 「按域切流、灰度、重启单服务不影响其他端」这些能力的前提
// （设计决策 D3：不做生产级 all-in-one）。
// 聚合进程拿这些换一个本机只起 2 个进程的便利，所以它不进 compose、不是部署目标。
//
// 可行性前提（已实测）：12 个服务之间零跨服务 import、模型包各自独立，所以同进程
// 挂载不会有编译期冲突；各服务专属的 Nacos 配置除 app.name 外只有 notification 的
// jpush，功能性配置（database/redis/jwt/oss）全在 common-<env>.yml 里本来就被共用，
// 所以配置层也不会打架。
//
// ⚠ 漂移风险：下面的接线是各 cmd/<服务>/main.go 的复制品。某个服务新增或调整路由时，
// 本文件必须同步改，否则那个端点只在聚合模式下 404（影响本机开发，不影响已部署环境）。
package erpdev

import (
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/auth"
	"github.com/snowflake/erp/common/config"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/health"
	"github.com/snowflake/erp/common/jpush"
	"github.com/snowflake/erp/common/middleware"
	adminhandler "github.com/snowflake/erp/services/admin/api/handler"
	authhandler "github.com/snowflake/erp/services/auth/api/handler"
	businesshandler "github.com/snowflake/erp/services/business/api/handler"
	integrationhandler "github.com/snowflake/erp/services/integration/api/handler"
	materialhandler "github.com/snowflake/erp/services/material/api/handler"
	notificationhandler "github.com/snowflake/erp/services/notification/api/handler"
	producthandler "github.com/snowflake/erp/services/production/api/handler"
	purchasehandler "github.com/snowflake/erp/services/purchase/api/handler"
	supplierhandler "github.com/snowflake/erp/services/supplier/api/handler"
	upmshandler "github.com/snowflake/erp/services/upms/api/handler"
	warehousehandler "github.com/snowflake/erp/services/warehouse/api/handler"
)

// 聚合进程的名义端口：避开 8080~8092（那 13 个是单服务端口表），
// 这样「聚合模式」和「按端单独起服务」可以在同一台机器上共存、互不抢端口。
const DefaultPort = 8099

// Build 构造挂了全部业务领域的引擎。调用前需已完成 bootstrap.Init
// （数据库/Redis 连接由 common 包的全局单例提供，与各服务单独跑时一致）。
func Build(cfg *config.Config) *gin.Engine {
	db := database.GetDB()
	jwtService := auth.NewJWTService(cfg.JWT.Secret, time.Duration(cfg.JWT.Expire), time.Duration(cfg.JWT.RefreshExp))

	r := gin.New()
	r.Use(middleware.CORS())
	r.Use(middleware.RequestLog())
	r.Use(middleware.Recovery())

	// 认证：登录/验证码/刷新/解锁，以及需要鉴权的 /api/user/getInfo
	// （auth 的 captcha MemoryStore 与网关自己的那份互不相干，沿用单独跑时的行为）
	apiAuth := r.Group("/api/auth")
	ah := authhandler.NewAuthHandler(db, jwtService)
	apiAuth.POST("/login", ah.Login)
	apiAuth.POST("/logout", ah.Logout)
	apiAuth.GET("/captchaImage", ah.GetCaptcha)
	apiAuth.POST("/refresh", ah.RefreshToken)
	apiAuth.POST("/unlock", ah.Unlock)
	apiUser := r.Group("/api")
	apiUser.Use(middleware.AuthMiddleware(jwtService))
	apiUser.GET("/user/getInfo", ah.GetUserInfo)

	// 权限：RegisterRoutes 自己带鉴权中间件
	apiUPMS := r.Group("/api/upms")
	upmshandler.NewUPMSHandler(db).RegisterRoutes(apiUPMS, middleware.AuthMiddleware(jwtService))

	// 生产：一个前缀下挂了 4 组路由，缺一不可
	apiProd := r.Group("/api/production")
	producthandler.NewProductionHandler(db).RegisterRoutes(apiProd)
	producthandler.NewRequisitionHandler(db).RegisterRequisitionRoutes(apiProd)
	producthandler.NewBomHandler(db).RegisterRoutes(apiProd)
	producthandler.NewBomStockHandler(db).RegisterRoutes(apiProd)
	producthandler.NewBomImportHandler(db).RegisterRoutes(apiProd)

	apiMaterial := r.Group("/api/material")
	materialhandler.NewMaterialHandler(db).RegisterRoutes(apiMaterial)

	apiWarehouse := r.Group("/api/warehouse")
	warehousehandler.NewWarehouseHandler(db).RegisterRoutes(apiWarehouse)

	// 采购：除 /api/purchase 前缀外还在根路径挂了 /suppliers（PC 直连用）
	apiPur := r.Group("/api/purchase")
	ph := purchasehandler.NewPurchaseHandler(db)
	ph.RegisterRoutes(apiPur)
	ph.RegisterShortageRoutes(apiPur)
	ph.RegisterRootRoutes(r)

	apiBiz := r.Group("/api/business")
	businesshandler.NewBusinessHandler(db).RegisterRoutes(apiBiz)

	apiAdmin := r.Group("/api/admin")
	adminhandler.NewAdminHandler(db).RegisterRoutes(apiAdmin)

	// 通知：极光推送客户端来自 cfg.JPush（由 ExtraConfigServices 叠加
	// snowflake-notification-<env>.yml 才拿得到），定时任务扫描在本进程只跑一份
	apiNtf := r.Group("/api/notification")
	nh := notificationhandler.NewNotificationHandler(db, buildPushClients(cfg))
	nh.RegisterRoutes(apiNtf)
	apiNtf.POST("/send-tasks", nh.CreateSendTask)
	apiNtf.GET("/send-tasks", nh.ListSendTasks)
	apiNtf.DELETE("/send-tasks/:id", nh.CancelSendTask)
	apiNtf.GET("/send-tasks/users", nh.ListAppUsers)
	nh.StartScheduler(30 * time.Second)

	apiItg := r.Group("/api/integration")
	integrationhandler.NewIntegrationHandler(db).RegisterRoutes(apiItg)

	// 供应商端：RegisterRoutes 挂在根引擎上（/supplier/** 与 /wechat/**），
	// 且自带鉴权（用 jwtService 解 Authorization，不信任网关注入头）
	supplierhandler.NewSupplierHandler(db, jwtService).RegisterRoutes(r)

	health.Register(r, "erp-dev")
	return r
}

// buildPushClients 与 cmd/notification/main.go 保持同一套构造逻辑：
// 顶层 app_key 作为默认客户端，jpush.apps 里的各端独立应用按 app 参数选用。
func buildPushClients(cfg *config.Config) map[string]notificationhandler.PushService {
	clients := map[string]notificationhandler.PushService{}
	if cfg.JPush.AppKey != "" {
		clients[""] = jpush.NewClient(cfg.JPush.AppKey, cfg.JPush.MasterSecret, cfg.JPush.PushURL)
	}
	for name, appCfg := range cfg.JPush.Apps {
		clients[name] = jpush.NewClient(appCfg.AppKey, appCfg.MasterSecret, appCfg.PushURL)
	}
	return clients
}
