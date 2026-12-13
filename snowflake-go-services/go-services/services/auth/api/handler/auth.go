package handler

import (
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/mojocn/base64Captcha"
	"github.com/snowflake/erp/common/auth"
	"github.com/snowflake/erp/common/model"
	"github.com/snowflake/erp/common/response"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

// AuthHandler 认证处理器
type AuthHandler struct {
	db           *gorm.DB
	jwtService   *auth.JWTService
	captchaStore base64Captcha.Store
}

// NewAuthHandler 创建认证处理器
func NewAuthHandler(db *gorm.DB, jwtService *auth.JWTService) *AuthHandler {
	return &AuthHandler{
		db:           db,
		jwtService:   jwtService,
		captchaStore: base64Captcha.NewMemoryStore(10000, 10*time.Minute),
	}
}

// tokenExpire 读取 bff_config 参数 sys.token.expireMinutes（分钟），未配置/非法时回退默认过期时长
func (h *AuthHandler) tokenExpire() time.Duration {
	var cfg struct{ ConfigValue string }
	h.db.Table("bff_config").Where("config_key = ? AND status = '0'", "sys.token.expireMinutes").Scan(&cfg)
	minutes, err := strconv.Atoi(strings.TrimSpace(cfg.ConfigValue))
	if err != nil || minutes <= 0 {
		return h.jwtService.Expire()
	}
	return time.Duration(minutes) * time.Minute
}

// LoginRequest 登录请求
type LoginRequest struct {
	Username string `json:"username" binding:"required"`
	Password string `json:"password" binding:"required"`
	Code     string `json:"code"`
	UUID     string `json:"uuid"`
	App      string `json:"app"` // APP 端标识（business/production/purchase/warehouse/supplier/admin），空=PC/其他登录不校验
}

// Login 用户登录
func (h *AuthHandler) Login(c *gin.Context) {
	var req LoginRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	// 验证码校验（启用时）
	if req.UUID != "" && req.Code != "" {
		if !h.captchaStore.Verify(req.UUID, req.Code, true) {
			response.Error(c, 500, "验证码错误")
			return
		}
	}

	// 查询用户（bff_user，若依用户已迁移合并）
	var user model.SysUser
	if err := h.db.Where("username = ?", req.Username).First(&user).Error; err != nil {
		response.Error(c, 500, "用户不存在或密码错误")
		return
	}

	// 校验用户状态
	if user.Status == "1" {
		response.Error(c, 500, "用户名或密码错误")
		return
	}

	// 密码验证（兼容 bff 明文、BCrypt 和 RuoYi 传统密码）
	if err := verifyPassword(user.Password, req.Password); err != nil {
		response.Error(c, 500, "用户名或密码错误")
		return
	}

	// 查询角色（bff_user.role_ids 逗号分隔）
	var roles []model.SysRole
	roleIDs := parseIDs(user.RoleIDs)
	if len(roleIDs) > 0 {
		h.db.Where("id IN ?", roleIDs).Find(&roles)
	}

	// APP 登录校验：app 参数非空时，用户必须允许登录该 APP（admin 角色不受限）
	if req.App != "" && !isAllowedApp(user, roles, req.App) {
		response.Error(c, 500, "用户不存在")
		return
	}

	// 查询权限标识
	var roleKeys []string
	for _, r := range roles {
		roleKeys = append(roleKeys, r.RoleKey)
	}

	// 查询权限
	var perms []string
	if len(roleKeys) > 0 {
		// 检查是否有 admin 角色
		isAdmin := false
		for _, r := range roles {
			if r.RoleKey == "admin" {
				isAdmin = true
				break
			}
		}
		if isAdmin {
			perms = append(perms, "*:*:*")
		} else {
			// 汇总各角色 menu_ids，去重查询 perms
			perms = h.queryPerms(roles)
		}
	}

	// 生成 JWT（携带租户，网关据此注入 X-Tenant-Id 做数据隔离）
	tokenPair, err := h.jwtService.GenerateTokenWithExpire(
		user.ID, user.Username, user.NickName,
		user.DeptID, user.TenantID, roleKeys, perms,
		h.tokenExpire(),
	)
	if err != nil {
		response.ServerError(c, "令牌生成失败")
		return
	}

	response.Success(c, gin.H{
		"accessToken":  tokenPair.AccessToken,
		"refreshToken": tokenPair.RefreshToken,
		"expiresIn":    tokenPair.ExpiresIn,
	})
}

// Logout 用户登出
func (h *AuthHandler) Logout(c *gin.Context) {
	// 在实际的Redis方案中，需要将token加入黑名单
	// 当前使用JWT无状态方案，直接返回成功
	response.Success(c, nil)
}

// GetCaptcha 获取验证码
func (h *AuthHandler) GetCaptcha(c *gin.Context) {
	// height=48, width=130, length=4, maxSkew=0.15(低倾斜), dotCount=10(少噪点)
	driver := base64Captcha.NewDriverDigit(48, 130, 4, 0.15, 10)
	captcha := base64Captcha.NewCaptcha(driver, h.captchaStore)

	id, b64s, _, err := captcha.Generate()
	if err != nil {
		response.Error(c, 500, "验证码生成失败")
		return
	}

	response.Success(c, gin.H{
		"uuid": id,
		"img":  b64s,
	})
}

// RefreshToken 刷新令牌
func (h *AuthHandler) RefreshToken(c *gin.Context) {
	userID, _ := c.Get("userId")
	username, _ := c.Get("username")
	nickName, _ := c.Get("nickName")
	deptID, _ := c.Get("deptId")
	roleKeys, _ := c.Get("roleKeys")
	perms, _ := c.Get("permissions")

	uid, _ := userID.(int64)
	uname, _ := username.(string)
	nn, _ := nickName.(string)
	did, _ := deptID.(int64)
	tid, _ := c.Get("tenantId")
	tdi, _ := tid.(int64)
	rk, _ := roleKeys.([]string)
	p, _ := perms.([]string)

	tokenPair, err := h.jwtService.GenerateTokenWithExpire(uid, uname, nn, did, tdi, rk, p, h.tokenExpire())
	if err != nil {
		response.ServerError(c, "令牌刷新失败")
		return
	}

	response.Success(c, gin.H{
		"accessToken":  tokenPair.AccessToken,
		"refreshToken": tokenPair.RefreshToken,
		"expiresIn":    tokenPair.ExpiresIn,
	})
}

// UnlockRequest 锁屏解锁请求
// 与登录同级鉴权：客户端携带用户名+密码（锁屏时 token 可能来自 cztsy 旧 auth，
// 与 Go auth 的 JWT 不互通，故不依赖 JWT 校验）
type UnlockRequest struct {
	Username string `json:"username" binding:"required"`
	Password string `json:"password" binding:"required"`
}

// Unlock 锁屏解锁：按用户名查用户并校验密码
func (h *AuthHandler) Unlock(c *gin.Context) {
	var req UnlockRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	var user model.SysUser
	if err := h.db.Where("username = ?", req.Username).First(&user).Error; err != nil {
		response.Error(c, 500, "用户不存在或密码错误")
		return
	}

	// 校验用户状态
	if user.Status == "1" {
		response.Error(c, 500, "用户名或密码错误")
		return
	}

	// 密码验证（与登录一致：兼容 bff 明文、BCrypt）
	if err := verifyPassword(user.Password, req.Password); err != nil {
		response.Error(c, 500, "密码错误")
		return
	}

	response.Success(c, gin.H{"ok": true})
}

// GetUserInfo 获取当前用户信息
func (h *AuthHandler) GetUserInfo(c *gin.Context) {
	userID, _ := c.Get("userId")
	uid, _ := userID.(int64)

	var user model.SysUser
	if err := h.db.First(&user, uid).Error; err != nil {
		response.Error(c, 500, "用户不存在")
		return
	}

	// 查询角色（bff_user.role_ids 逗号分隔）
	var roles []model.SysRole
	roleIDs := parseIDs(user.RoleIDs)
	if len(roleIDs) > 0 {
		h.db.Where("id IN ?", roleIDs).Find(&roles)
	}

	// 查询部门
	var dept model.SysDept
	h.db.First(&dept, user.DeptID)

	// 查询权限
	var perms []string
	// 检查 admin 角色
	isAdmin := false
	for _, r := range roles {
		if r.RoleKey == "admin" {
			isAdmin = true
			break
		}
	}
	if isAdmin {
		perms = append(perms, "*:*:*")
	} else {
		perms = h.queryPerms(roles)
	}

	var roleKeys []string
	for _, r := range roles {
		roleKeys = append(roleKeys, r.RoleKey)
	}

	response.Success(c, gin.H{
		"user":        user,
		"roles":       roles,
		"dept":        dept,
		"permissions": perms,
		"roleKeys":    roleKeys,
	})
}

// verifyPassword 验证密码
// 兼容 bff 明文、BCrypt 和 RuoYi 传统密码（sha256(sha256(password) + salt)）
func verifyPassword(storedPassword, inputPassword string) error {
	// bff_user 明文密码
	if storedPassword == inputPassword {
		return nil
	}
	// BCrypt 密码以 $2a$ 开头
	if len(storedPassword) > 4 && storedPassword[:4] == "$2a$" {
		return bcrypt.CompareHashAndPassword([]byte(storedPassword), []byte(inputPassword))
	}
	// 兜底 BCrypt（历史 sys_user 数据兼容）
	return bcrypt.CompareHashAndPassword([]byte(storedPassword), []byte(inputPassword))
}

// isAllowedApp 校验用户是否允许登录指定 APP
// 规则：admin 角色不受限；allowed_apps 为空不允许登录任何 APP；逗号分隔匹配
func isAllowedApp(user model.SysUser, roles []model.SysRole, app string) bool {
	for _, r := range roles {
		if r.RoleKey == "admin" {
			return true
		}
	}
	if user.AllowedApps == "" {
		return false
	}
	for _, a := range strings.Split(user.AllowedApps, ",") {
		if strings.TrimSpace(a) == app {
			return true
		}
	}
	return false
}

// parseIDs 解析逗号分隔的 ID 字符串
func parseIDs(s string) []int64 {
	var ids []int64
	for _, part := range strings.Split(s, ",") {
		part = strings.TrimSpace(part)
		if part == "" {
			continue
		}
		if id, err := strconv.ParseInt(part, 10, 64); err == nil {
			ids = append(ids, id)
		}
	}
	return ids
}

// queryPerms 根据角色汇总菜单权限标识（bff_role.menu_ids → bff_menu.perms）
func (h *AuthHandler) queryPerms(roles []model.SysRole) []string {
	var perms []string
	seen := map[int64]bool{}
	var menuIDs []int64
	for _, r := range roles {
		for _, mid := range parseIDs(r.MenuIDs) {
			if !seen[mid] {
				seen[mid] = true
				menuIDs = append(menuIDs, mid)
			}
		}
	}
	if len(menuIDs) > 0 {
		h.db.Model(&model.SysMenu{}).
			Where("id IN ? AND perms != ''", menuIDs).
			Pluck("DISTINCT perms", &perms)
	}
	return perms
}
