package handler

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"github.com/snowflake/erp/common/auth"
	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/config"
	"github.com/snowflake/erp/common/health"
	nacos "github.com/snowflake/erp/common/nacos"
	"github.com/snowflake/erp/common/notify"
	cer "github.com/snowflake/erp/common/redis"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/uploader"
	"gorm.io/gorm"
)

// GatewayHandler API 网关处理器
type GatewayHandler struct {
	cfg        *config.Config
	jwtService *auth.JWTService
	client     *http.Client
	router     *routerTable
	db         *gorm.DB
}

// serviceStaticMap 静态服务映射（Nacos不可用时的降级方案）
var serviceStaticMap = map[string]string{
	"/api/v1/auth":             "http://127.0.0.1:8001",
	"/api/v1/bff":              "http://127.0.0.1:8002",
	"/api/auth":                "http://127.0.0.1:8082",
	"/api/user":                "http://127.0.0.1:8082",
	"/api/upms":                "http://127.0.0.1:8083",
	"/api/production":          "http://127.0.0.1:8084",
	"/api/material":            "http://127.0.0.1:8085",
	"/api/warehouse":           "http://127.0.0.1:8086",
	"/api/purchase":            "http://127.0.0.1:8087",
	"/api/business":            "http://127.0.0.1:8088",
	"/api/admin":               "http://127.0.0.1:8089",
	"/api/notification":        "http://127.0.0.1:8090",
	"/api/integration":         "http://127.0.0.1:8091",
	"/supplier":                "http://127.0.0.1:8092",
	"/suppliers":               "http://127.0.0.1:8087",
	"/wechat/supplier":         "http://127.0.0.1:8092",
	"/wechat/ocr":              "http://127.0.0.1:8092",
	"/wechat/warehouse":        "http://127.0.0.1:8092",
	"/wechat/materialCategory": "http://127.0.0.1:8092",
}

// nacosServiceNames Nacos中注册的服务名映射
var nacosServiceNames = map[string]string{
	"/api/auth":                "snowflake-auth",
	"/api/user":                "snowflake-auth",
	"/api/upms":                "snowflake-upms",
	"/api/production":          "snowflake-production",
	"/api/material":            "snowflake-material",
	"/api/warehouse":           "snowflake-warehouse",
	"/api/purchase":            "snowflake-purchase",
	"/api/business":            "snowflake-business",
	"/api/admin":               "snowflake-admin",
	"/api/notification":        "snowflake-notification",
	"/api/integration":         "snowflake-integration",
	"/supplier":                "snowflake-supplier",
	"/suppliers":               "snowflake-purchase",
	"/wechat/supplier":         "snowflake-supplier",
	"/wechat/ocr":              "snowflake-supplier",
	"/wechat/warehouse":        "snowflake-supplier",
	"/wechat/materialCategory": "snowflake-supplier",
}

// defaultRouteConfigs 由内置静态表 + Nacos 服务名表拼出默认路由表。
// 保留这两张老表是为了让“Nacos 完全不可用”时的降级行为与改造前一致：
// 静态地址仍是 127.0.0.1:8082~8092（容器全部 host 网络）。
func defaultRouteConfigs() []RouteConfig {
	out := make([]RouteConfig, 0, len(serviceStaticMap))
	for prefix, raw := range serviceStaticMap {
		addr := strings.TrimPrefix(strings.TrimPrefix(raw, "http://"), "https://")
		out = append(out, RouteConfig{
			Prefix:    prefix,
			Service:   nacosServiceNames[prefix],
			Upstreams: []Upstream{{Address: addr, Weight: 1}},
		})
	}
	return out
}

// WhiteList 无需认证的路径前缀
var whiteList = []string{
	"/api/auth/login",
	"/api/auth/register",
	"/api/auth/captcha",
	"/api/auth/unlock", // 锁屏解锁：与登录同级（用户名+密码）
	"/supplier/login",
	"/supplier/captcha",
	"/supplier/wechatLogin",
	"/supplier/bindWechat",
	"/wechat/warehouse",
	"/wechat/materialCategory",
}

// internalOnlyPaths 只允许 Go 服务之间内网直连、不得经网关对外暴露的端点前缀。
// 这类端点的入参里由调用方指定接收人（如 receiverId），一旦被外网调用就能往任意人的
// 消息中心塞消息，所以网关直接当成不存在（404）而不只是 403。
var internalOnlyPaths = []string{
	"/api/notification/biz-events",
}

func isInternalOnlyPath(path string) bool {
	for _, p := range internalOnlyPaths {
		if strings.HasPrefix(path, p) {
			return true
		}
	}
	return false
}

func NewGatewayHandler(cfg *config.Config, db *gorm.DB) *GatewayHandler {
	h := &GatewayHandler{
		cfg:        cfg,
		db:         db,
		jwtService: auth.NewJWTService(cfg.JWT.Secret, time.Duration(cfg.JWT.Expire), time.Duration(cfg.JWT.RefreshExp)),
		client: &http.Client{
			Timeout: 30 * time.Second,
			Transport: &http.Transport{
				MaxIdleConns:        100,
				MaxIdleConnsPerHost: 20,
				IdleConnTimeout:     90 * time.Second,
			},
		},
	}

	// 路由表：先装内置降级表，再尝试用 Nacos 上的路由配置覆盖（支持热更新）
	h.router = newRouterTable()
	h.router.apply(defaultRouteConfigs())
	h.loadRouteConfig()

	// 刷新后端实例。原来的 30s 太长——新实例上线后可能要等半分钟才接流量，
	// 蓝绿切流时这个延迟无法接受；改成 10s，并依靠失败转移来保证瞬时故障不等到刷新周期。
	h.refreshBackends()
	go func() {
		ticker := time.NewTicker(10 * time.Second)
		for range ticker.C {
			h.refreshBackends()
		}
	}()

	return h
}

// routesDataID 路由表在 Nacos 的 DataID，例如 snowflake-gateway-routes-dev.yml
func routesDataID(cfg *config.Config) string {
	return "snowflake-gateway-routes-" + bootstrap.EnvSuffix(cfg.App.Env) + ".yml"
}

// loadRouteConfig 用 Nacos 上的路由表覆盖内置默认表，并监听热更新。
// 拉不到 / 没发布 / 解析失败都只记日志并保留原表——配置中心抖动不能演当成全站 404。
func (h *GatewayHandler) loadRouteConfig() {
	dataID := routesDataID(h.cfg)
	if !nacos.ConfigEnabled() {
		log.Printf("[Gateway] 配置中心不可用，使用内置降级路由表（%d 个前缀）", len(serviceStaticMap))
		return
	}

	content, err := nacos.LoadConfig(dataID, h.cfg.Nacos.Group)
	switch {
	case err != nil:
		log.Printf("[Gateway] 拉取路由表 %s 失败: %v，继续使用内置降级表", dataID, err)
	case content == "":
		log.Printf("[Gateway] Nacos 未发布路由表 %s，使用内置降级路由表", dataID)
	default:
		routes, perr := parseRoutesYAML([]byte(content))
		if perr != nil {
			log.Printf("[Gateway] 路由表 %s 解析失败: %v，继续使用内置降级表", dataID, perr)
			break
		}
		h.router.apply(routes)
		log.Printf("[Gateway] 已从 Nacos 加载路由表 %s（%d 条）", dataID, len(routes))
	}

	// 热更新：改权重做蓝绿/灰度时不需要重启网关
	nacos.ListenConfig(dataID, h.cfg.Nacos.Group, func(changed string) {
		if changed == "" {
			log.Printf("[Gateway] 路由表 %s 已删除，回退到内置降级表", dataID)
			h.router.apply(defaultRouteConfigs())
			return
		}
		routes, perr := parseRoutesYAML([]byte(changed))
		if perr != nil {
			log.Printf("[Gateway] 路由表热更新解析失败，保持原路由不变: %v", perr)
			return
		}
		h.router.apply(routes)
		log.Printf("[Gateway] 路由表已热更新（%d 条）", len(routes))
	})
}

// refreshBackends 把各服务在 Nacos 的健康实例并入路由表。
// 老代码用 GetServiceAddress（只取一个实例）且缓存键与查询键对不上，等于没做服务发现；
// 这里用 ListServiceAddresses（HealthyOnly）拿全量健康实例，是多实例分流的数据来源。
func (h *GatewayHandler) refreshBackends() {
	if !nacos.IsEnabled {
		return
	}
	// 同一服务名只查一次 Nacos（/api/auth 与 /api/user 都指向 snowflake-auth）
	cache := make(map[string]map[string]bool)
	for prefix, service := range h.router.services() {
		addrs, ok := cache[service]
		if !ok {
			addrs = discoverAddresses(service)
			cache[service] = addrs
		}
		if len(addrs) > 0 {
			h.router.setDiscovered(prefix, addrs)
		}
	}
}

func (h *GatewayHandler) RegisterRoutes(r *gin.Engine) {
	// 捕获所有路由，由网关统一转发（上传路由在 handleRequest 中拦截处理）
	r.Any("/*path", h.handleRequest)
}

func (h *GatewayHandler) handleRequest(c *gin.Context) {
	path := c.Request.URL.Path

	// 健康检查（网关自己也要探 MySQL/Redis：网关被判活但依赖全挂时，
	// 所有客户端都会雪崩，所以这里不能用写死的 ok）
	if path == "/api/health" || path == "/health" {
		health.Handler("gateway")(c)
		return
	}

	// 版本检测（网关注册接口直接返回，无需认证）
	if path == "/api/app/version" {
		h.handleAppVersion(c)
		return
	}

	// APK 下载（网关注册为静态文件，供客户端升级下载，无需认证）
	if strings.HasPrefix(path, "/apk/") {
		h.handleApkDownload(c)
		return
	}

	// 上传路由（直接由网关处理，无需转发）
	if c.Request.Method == "POST" {
		switch path {
		case "/api/upload/image":
			h.handleUploadImage(c)
			return
		case "/api/upload/voice":
			h.handleUploadVoice(c)
			return
		}
	}

	// 服务间内部端点：在所有认证逻辑之前拦下，带 token 也不能从外面调
	if isInternalOnlyPath(path) {
		response.Error(c, http.StatusNotFound, "服务未找到")
		return
	}

	// 认证检查
	// /api/v1/* 为 cztsy BFF 接口（登录/菜单/用户等），由 cztsy 后端自行鉴权，网关透传 Authorization
	if strings.HasPrefix(path, "/api/v1/") {
	} else {
		needsAuth := true
		for _, p := range whiteList {
			if strings.HasPrefix(path, p) {
				needsAuth = false
				break
			}
		}

		var tokenStr string
		if needsAuth {
			authHeader := c.GetHeader("Authorization")
			if authHeader == "" {
				response.Unauthorized(c, "未提供认证令牌")
				return
			}
			parts := strings.SplitN(authHeader, " ", 2)
			if len(parts) != 2 || parts[0] != "Bearer" {
				response.Unauthorized(c, "令牌格式错误")
				return
			}
			tokenStr = parts[1]

			// 检查 Token 黑名单
			blacklisted, _ := cer.IsBlacklisted(c.Request.Context(), tokenStr)
			if blacklisted {
				response.Unauthorized(c, "令牌已失效，请重新登录")
				return
			}

			claims, err := h.jwtService.ParseToken(tokenStr)
			if err != nil {
				// 兼容 cztsy BFF JWT（PC 端登录签发的令牌）
				if cErr := h.parseCztsyTokenAndInject(c, tokenStr); cErr != nil {
					response.Unauthorized(c, "令牌无效或已过期")
					return
				}
			} else {
				// 注入用户信息（含租户，供下游服务做数据隔离）
				c.Request.Header.Set("X-User-Id", strconv.FormatInt(claims.UserID, 10))
				c.Request.Header.Set("X-User-Name", claims.Username)
				c.Request.Header.Set("X-User-Nick", claims.NickName)
				c.Request.Header.Set("X-Tenant-Id", strconv.FormatInt(claims.TenantID, 10))
				// admin 角色映射为超级管理员 S（与 cztsy 身份标志一致），超管看全部租户
				roleKeys := claims.RoleKeys
				isAdmin := false
				for _, k := range roleKeys {
					if k == "admin" {
						isAdmin = true
						break
					}
				}
				if isAdmin {
					if roleBytes, err := json.Marshal([]string{"S"}); err == nil {
						c.Request.Header.Set("X-User-Roles", string(roleBytes))
					}
				} else if roleBytes, err := json.Marshal(roleKeys); err == nil {
					c.Request.Header.Set("X-User-Roles", string(roleBytes))
				}
			}
		}
	}

	// 路由表快照（排障用：确认某前缀当前有哪些实例、权重多少）
	// 放在这里而不是白名单里：这个接口会泄露内网实例地址，必须带 token 才能看
	if path == "/__gateway/routes" {
		c.JSON(http.StatusOK, gin.H{"routes": h.router.snapshot()})
		return
	}

	// 路由转发（同前缀多实例按权重分流，连接类失败可换实例重试）
	h.forward(c, path)
}

// maxReplayBodyBytes 超过这个大小的请求体不做重放缓冲。
// /api/upload/* 由网关自己处理不会走到这里，但 /wechat/ocr 这类带图的 POST 会，
// 无上限缓冲会让网关自己先 OOM，所以宁可放弃重试也不能吞掉整块内存。
const maxReplayBodyBytes = 1 << 20 // 1MB

// retryableError 判断该错误能否安全地换一个实例重试。
// 只有两种情况可以：连接就没建上（请求肯定没发出去），或者方法本身幂等。
//
//	POST 已送达后因读超时失败就重试，会重复下单/重复提交，这个代价比一次 502 大得多。
func retryableError(err error, method string) bool {
	var ue *url.Error
	if errors.As(err, &ue) && ue.Op == "dial" {
		return true
	}
	switch method {
	case http.MethodGet, http.MethodHead, http.MethodOptions, http.MethodPut, http.MethodDelete:
		return true
	}
	return false
}

// forward 选后端实例并转发。同前缀多实例时按权重分流；
// 仅当“请求体可重放”且“错误可安全重试”时才换实例。
func (h *GatewayHandler) forward(c *gin.Context, path string) {
	addr, matched, ok := h.router.pick(path, nil)
	if !ok {
		if matched == nil {
			response.Error(c, 404, "服务未找到")
			return
		}
		// 路由存在但一个后端都不可用：这在语义上是 502，不是 404，
		// 否则监控会把"服务挂了"误判成"路由配错了"
		response.Error(c, 502, "后端服务无可用实例: "+matched.prefix)
		return
	}

	// 请求体能否重放：无体的天然可以；有体的只有先缓冲下来才可能重放
	var bodyBuf []byte
	replayable := c.Request.Body == nil || c.Request.ContentLength == 0
	if !replayable && c.Request.ContentLength > 0 && c.Request.ContentLength <= maxReplayBodyBytes {
		buf, err := io.ReadAll(c.Request.Body)
		if err != nil {
			response.ServerError(c, "读取请求体失败")
			return
		}
		bodyBuf = buf
		replayable = true
	}

	query := ""
	if c.Request.URL.RawQuery != "" {
		query = "?" + c.Request.URL.RawQuery
	}

	tried := make(map[string]bool, 4)
	for {
		var bodyReader io.Reader
		if bodyBuf != nil {
			bodyReader = bytes.NewReader(bodyBuf)
		} else if c.Request.Body != nil && c.Request.ContentLength != 0 {
			bodyReader = c.Request.Body
		}

		proxyReq, err := http.NewRequest(c.Request.Method, "http://"+addr+path+query, bodyReader)
		if err != nil {
			response.ServerError(c, "代理请求创建失败")
			return
		}
		for k, v := range c.Request.Header {
			proxyReq.Header[k] = v
		}
		// 剥掉客户端传来的内部密钥头：下游服务的内部端鉴权就靠它区分“服务间直连”
		// 与“外网调用”，不剥的话 APP 自己带一个就能伪造（见 common/notify）。
		proxyReq.Header.Del(notify.InternalSecretHeader)
		proxyReq.Header.Set("X-Forwarded-For", c.ClientIP())

		resp, err := h.client.Do(proxyReq)
		if err != nil {
			tried[addr] = true
			if replayable && retryableError(err, c.Request.Method) {
				if next, _, okNext := h.router.pick(path, tried); okNext {
					log.Printf("[Gateway] %s 失败，切换实例重试 %s -> %s: %v", path, addr, next, err)
					addr = next
					continue
				}
			}
			response.Error(c, 502, "后端服务不可用: "+err.Error())
			return
		}
		defer resp.Body.Close()

		body, err := io.ReadAll(resp.Body)
		if err != nil {
			response.ServerError(c, "读取响应失败")
			return
		}
		// 回写实际服务的实例：灰度切流时靠这个头验证流量真的按比例分到了新老实例
		c.Header("X-Gateway-Upstream", addr)
		c.Data(resp.StatusCode, resp.Header.Get("Content-Type"), body)
		return
	}
}

// ========== 文件上传（直接由网关处理，替代 Java wechat-admin） ==========

// authUpload 上传接口 JWT 认证检查
func (h *GatewayHandler) checkUploadAuth(c *gin.Context) bool {
	authHeader := c.GetHeader("Authorization")
	if authHeader == "" {
		response.Unauthorized(c, "未提供认证令牌")
		return false
	}
	parts := strings.SplitN(authHeader, " ", 2)
	if len(parts) != 2 || parts[0] != "Bearer" {
		response.Unauthorized(c, "令牌格式错误")
		return false
	}
	tokenStr := parts[1]
	blacklisted, _ := cer.IsBlacklisted(c.Request.Context(), tokenStr)
	if blacklisted {
		response.Unauthorized(c, "令牌已失效，请重新登录")
		return false
	}
	claims, err := h.jwtService.ParseToken(tokenStr)
	if err != nil {
		// 兼容 cztsy BFF JWT（PC 端登录签发的令牌）：上传路由不进下面的转发鉴权，
		// 少这一层兜底会让 APP 能传、PC 只能拿到 401（合同附件等入口全堵死）
		if cErr := h.parseCztsyTokenAndInject(c, tokenStr); cErr != nil {
			response.Unauthorized(c, "令牌无效或已过期")
			return false
		}
		return true
	}
	c.Set("userId", claims.UserID)
	c.Set("username", claims.Username)
	return true
}

// cztsyGatewayClaims cztsy BFF JWT 声明（与 cztsy 网关 GatewayClaims 结构一致）
type cztsyGatewayClaims struct {
	UserID       int64  `json:"userId"`
	UserName     string `json:"userName"`
	IdentityFlag string `json:"identityFlag"`
	TenantID     int64  `json:"tenantId"`
	jwt.RegisteredClaims
}

// parseCztsyTokenAndInject 解析 cztsy BFF JWT 并注入用户信息头（PC 端登录令牌兼容）
func (h *GatewayHandler) parseCztsyTokenAndInject(c *gin.Context, tokenStr string) error {
	cztsyClaims := &cztsyGatewayClaims{}
	token, err := jwt.ParseWithClaims(tokenStr, cztsyClaims, func(t *jwt.Token) (interface{}, error) {
		return []byte("cztsy-jwt-secret-key-2024"), nil
	})
	if err != nil || !token.Valid {
		return fmt.Errorf("cztsy token invalid: %v", err)
	}
	c.Request.Header.Set("X-User-Id", strconv.FormatInt(cztsyClaims.UserID, 10))
	c.Request.Header.Set("X-User-Name", cztsyClaims.UserName)
	c.Request.Header.Set("X-User-Nick", cztsyClaims.UserName)
	// 注入租户（下游业务服务据此做租户数据隔离；超级管理员 tenantId=0）
	c.Request.Header.Set("X-Tenant-Id", strconv.FormatInt(cztsyClaims.TenantID, 10))
	// 注入身份角色。cztsy 令牌只有 identityFlag（S/L），区分不了租户管理员和业务员，
	// 一律映射成 ["L"] 会让下游的数据范围收敛（如 business 的 isReviewer）把租户
	// 管理员也当成普通业务员，只能看到自己名下的数据。这里按 userId 反查真实角色补齐。
	if roleBytes, err := json.Marshal(h.rolesOfCztsyUser(cztsyClaims.UserID, cztsyClaims.IdentityFlag)); err == nil {
		c.Request.Header.Set("X-User-Roles", string(roleBytes))
	}
	return nil
}

// cztsyRoleEntry 角色缓存条目：网关每个请求都要判角色，避免每次都查库
type cztsyRoleEntry struct {
	roles     []string
	expiresAt time.Time
}

var cztsyRoleCache sync.Map // userId -> cztsyRoleEntry

// rolesOfCztsyUser 解析 cztsy 用户的角色键（bff_user.role_ids -> bff_role.role_key）。
// 超级管理员（identityFlag=S）与 admin 角色统一为 S，其余保持原始 role_key，
// 与 APP 令牌分支的口径一致。
func (h *GatewayHandler) rolesOfCztsyUser(userID int64, identityFlag string) []string {
	if identityFlag == "S" {
		return []string{"S"}
	}
	if userID <= 0 {
		return []string{"L"}
	}
	if v, ok := cztsyRoleCache.Load(userID); ok {
		if e, ok := v.(cztsyRoleEntry); ok && time.Now().Before(e.expiresAt) {
			return e.roles
		}
	}
	roles := []string{"L"}
	if h.db != nil {
		var roleIDStr string
		h.db.Table("bff_user").Select("role_ids").Where("id = ?", userID).Row().Scan(&roleIDStr)
		var ids []int64
		for _, s := range strings.Split(roleIDStr, ",") {
			if id, err := strconv.ParseInt(strings.TrimSpace(s), 10, 64); err == nil {
				ids = append(ids, id)
			}
		}
		if len(ids) > 0 {
			var keys []string
			h.db.Table("bff_role").Where("id IN ?", ids).Pluck("role_key", &keys)
			if len(keys) > 0 {
				roles = keys
			}
		}
	}
	for _, k := range roles {
		if k == "admin" {
			roles = []string{"S"}
			break
		}
	}
	cztsyRoleCache.Store(userID, cztsyRoleEntry{roles: roles, expiresAt: time.Now().Add(5 * time.Minute)})
	return roles
}

// handleUploadImage 上传图片
func (h *GatewayHandler) handleUploadImage(c *gin.Context) {
	if !h.checkUploadAuth(c) {
		return
	}
	file, header, err := c.Request.FormFile("file")
	if err != nil {
		response.BadRequest(c, "文件未找到")
		return
	}
	defer file.Close()

	url, err := uploader.Upload(file, header, "image")
	if err != nil {
		fmt.Printf("[Gateway] 图片上传失败: %v\n", err)
		response.Error(c, 500, "图片上传失败")
		return
	}

	response.Success(c, url)
}

// handleUploadVoice 上传语音
func (h *GatewayHandler) handleUploadVoice(c *gin.Context) {
	if !h.checkUploadAuth(c) {
		return
	}
	file, header, err := c.Request.FormFile("file")
	if err != nil {
		response.BadRequest(c, "文件未找到")
		return
	}
	defer file.Close()

	url, err := uploader.Upload(file, header, "voice")
	if err != nil {
		fmt.Printf("[Gateway] 语音上传失败: %v\n", err)
		response.Error(c, 500, "语音上传失败")
		return
	}

	response.Success(c, url)
}
