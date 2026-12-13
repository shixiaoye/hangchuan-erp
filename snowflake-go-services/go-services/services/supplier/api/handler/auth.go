package handler

import (
	"log"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/mojocn/base64Captcha"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"

	"github.com/snowflake/erp/common/redis"
	"github.com/snowflake/erp/services/supplier/model"
)

// LoginBody 登录请求体
type LoginBody struct {
	Username string `json:"username"`
	Password string `json:"password"`
	Code     string `json:"code"`
	UUID     string `json:"uuid"`
}

// WechatBody 微信相关请求体
type WechatBody struct {
	Code string `json:"code"`
}

// Login 供应商账号密码登录（对应 Java SupplierLoginController.login + SupplierLoginService.login）
// 响应：{"code":200,"msg":"success","data":{"token":"xxx"}}
func (h *SupplierHandler) Login(c *gin.Context) {
	var body LoginBody
	if err := c.ShouldBindJSON(&body); err != nil {
		ajaxError(c, "账号或密码不能为空")
		return
	}
	account := strings.TrimSpace(body.Username)
	password := body.Password
	code := strings.TrimSpace(body.Code)
	uuid := strings.TrimSpace(body.UUID)

	// 验证码校验（与业务端 /api/auth/captchaImage 同方案：base64Captcha 内存存储）
	if code == "" || uuid == "" || !h.captchaStore.Verify(uuid, code, true) {
		ajaxError(c, "验证码错误或已过期")
		return
	}

	// 登录前置校验（对应 Java SupplierLoginService.loginPreCheck）
	if account == "" || password == "" {
		ajaxError(c, "账号或密码不能为空")
		return
	}
	if len([]rune(password)) < 6 || len([]rune(password)) > 20 {
		ajaxError(c, "密码长度必须在6到20个字符之间")
		return
	}
	if len([]rune(account)) < 2 || len([]rune(account)) > 50 {
		ajaxError(c, "账号长度必须在2到50个字符之间")
		return
	}

	// 加载供应商并校验状态
	supplier, errMsg := h.loadSupplier(account)
	if errMsg != "" {
		ajaxError(c, errMsg)
		return
	}

	// Redis 连续错误计数检查（对应 Java SupplierPasswordService.validate）
	if msg, locked := h.validateErrorCount(account); locked {
		ajaxError(c, msg)
		return
	}

	// 密码校验（对应 Java DaoAuthenticationProvider + BadCredentialsException）
	if err := verifyPassword(supplier.Password, password); err != nil {
		h.loginFail(account)
		ajaxError(c, "账号或密码错误")
		return
	}

	// 登录成功
	h.loginSuccess(account)
	h.recordLoginInfo(c, supplier)
	token := h.createToken(supplier)
	if token == "" {
		ajaxError(c, "登录失败，请稍后再试")
		return
	}
	ajaxData(c, gin.H{"token": token})
}

// GetInfo 获取当前登录供应商信息（对应 Java SupplierLoginController.getInfo）
// 响应：顶层 supplier/permissions/loginType（兼容小程序），data 内嵌同值（兼容 Flutter）
func (h *SupplierHandler) GetInfo(c *gin.Context) {
	id, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var supplier model.Supplier
	if err := h.db.First(&supplier, id).Error; err != nil {
		ajaxError(c, "供应商未登录")
		return
	}
	// Password 字段带 json:"-" 自动省略，无需额外处理
	data := gin.H{
		"supplier":    supplier,
		"permissions": supplierPermissions,
		"loginType":   "supplier",
	}
	c.JSON(200, gin.H{
		"code":        200,
		"msg":         "success",
		"supplier":    supplier,
		"permissions": supplierPermissions,
		"loginType":   "supplier",
		"data":        data,
	})
}

// GetCaptcha 获取登录验证码（与业务端 /api/auth/captchaImage 同款：数字验证码，点击图片可刷新）
// 响应：{"code":200,"msg":"success","data":{"uuid":"xxx","img":"data:image/png;base64,..."}}
func (h *SupplierHandler) GetCaptcha(c *gin.Context) {
	driver := base64Captcha.NewDriverDigit(48, 130, 4, 0.15, 10)
	captcha := base64Captcha.NewCaptcha(driver, h.captchaStore)

	id, b64s, _, err := captcha.Generate()
	if err != nil {
		ajaxError(c, "验证码生成失败")
		return
	}

	c.JSON(200, gin.H{
		"code": 200,
		"msg":  "success",
		"data": gin.H{
			"uuid": id,
			"img":  b64s,
		},
	})
}

// Logout 供应商退出登录（对应 Java SupplierLoginController.logout）
func (h *SupplierHandler) Logout(c *gin.Context) {
	token := bearerToken(c)
	if token != "" && redis.Client != nil {
		if err := redis.AddToBlacklist(h.ctx(), token, 30*time.Minute); err != nil {
			// 黑名单写入失败不影响退出
		}
	}
	ajaxMsg(c, "退出成功")
}

// WechatLogin 供应商微信登录（对应 Java SupplierLoginController.wechatLogin）
// 未绑定：{"code":200,"data":{"status":"bindRequired","openId":"...","message":"..."}}
// 已绑定：{"code":200,"data":{"status":"success","message":"登录成功","token":"...","openId":"..."}}
func (h *SupplierHandler) WechatLogin(c *gin.Context) {
	var body WechatBody
	if err := c.ShouldBindJSON(&body); err != nil || strings.TrimSpace(body.Code) == "" {
		ajaxError(c, "微信授权信息无效")
		return
	}

	openID := getOpenIdByCode(strings.TrimSpace(body.Code))
	if openID == "" {
		ajaxError(c, "获取微信用户信息失败，请重试")
		return
	}

	// 根据 openid 查找已绑定的供应商
	var supplier model.Supplier
	err := h.db.Where("openid = ?", openID).First(&supplier).Error
	if err != nil {
		if err == gorm.ErrRecordNotFound {
			// 未绑定，返回绑定提示
			ajaxData(c, gin.H{
				"status":  "bindRequired",
				"openId":  openID,
				"message": "该微信未绑定供应商账号，请先使用账号密码登录进行绑定",
			})
			return
		}
		ajaxError(c, "系统繁忙，请稍后再试")
		return
	}

	// 检查供应商状态（对应 Java SupplierLoginService.wechatLogin）
	// t_supplier.status 实际按 1=合作中、0=停用（Flutter/小程序端写入语义），此处同步修正
	if supplier.Status == "0" {
		ajaxError(c, "供应商已被停用，请联系管理员")
		return
	}
	if supplier.AccountStatus == "1" {
		ajaxError(c, "供应商账户已被停用")
		return
	}
	if supplier.AccountStatus == "2" {
		ajaxError(c, "供应商账户已被锁定，请联系管理员")
		return
	}
	if supplier.AccountStatus == "3" {
		ajaxError(c, "供应商账号已注销")
		return
	}

	// 直接登录
	h.recordLoginInfo(c, &supplier)
	h.loginSuccess(supplier.Account)
	token := h.createToken(&supplier)
	if token == "" {
		ajaxError(c, "登录失败，请稍后再试")
		return
	}
	ajaxData(c, gin.H{
		"status":  "success",
		"message": "登录成功",
		"token":   token,
		"openId":  openID,
	})
}

// changePasswordBody 修改密码请求体（对齐登录校验规则：新密码 6-20 位、不能与旧密码相同）
type changePasswordBody struct {
	OldPassword string `json:"oldPassword"`
	NewPassword string `json:"newPassword"`
}

// ChangePassword 修改当前登录供应商密码（设置页-修改密码）
func (h *SupplierHandler) ChangePassword(c *gin.Context) {
	id, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var body changePasswordBody
	if err := c.ShouldBindJSON(&body); err != nil {
		ajaxError(c, "请求参数错误")
		return
	}
	oldPwd := body.OldPassword
	newPwd := body.NewPassword
	if oldPwd == "" || newPwd == "" {
		ajaxError(c, "旧密码和新密码不能为空")
		return
	}
	if len([]rune(newPwd)) < 6 || len([]rune(newPwd)) > 20 {
		ajaxError(c, "新密码长度必须在6到20个字符之间")
		return
	}
	if oldPwd == newPwd {
		ajaxError(c, "新密码不能与旧密码相同")
		return
	}

	var supplier model.Supplier
	if err := h.db.First(&supplier, id).Error; err != nil {
		ajaxError(c, "供应商不存在")
		return
	}
	// 校验旧密码（对齐登录 verifyPassword）
	if err := verifyPassword(supplier.Password, oldPwd); err != nil {
		ajaxError(c, "旧密码不正确")
		return
	}
	// bcrypt 加密新密码并更新（对齐登录 BCryptPasswordEncoder）
	hash, err := bcrypt.GenerateFromPassword([]byte(newPwd), bcrypt.DefaultCost)
	if err != nil {
		ajaxError(c, "系统繁忙，请稍后再试")
		return
	}
	now := time.Now()
	if err := h.db.Model(&model.Supplier{}).Where("id = ?", id).Updates(map[string]interface{}{
		"password":        string(hash),
		"pwd_update_date": now,
		"update_time":     now,
	}).Error; err != nil {
		log.Printf("[Supplier] 修改密码失败 id=%d: %v", id, err)
		ajaxError(c, "修改失败，请稍后再试")
		return
	}
	ajaxMsg(c, "密码修改成功")
}

// DeleteAccount 删除（注销）当前供应商账号（设置页-删除账号）
// 采用逻辑注销：标记删除状态 + 置空密码 + 解绑微信，历史送货/订单数据保留
func (h *SupplierHandler) DeleteAccount(c *gin.Context) {
	id, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	now := time.Now()
	if err := h.db.Model(&model.Supplier{}).Where("id = ?", id).Updates(map[string]interface{}{
		"account_status":      "3", // 3=已注销
		"del_flag":            "2", // 2=已删除（逻辑删除）
		"password":            "",
		"openid":              nil,
		"unionid":             nil,
		"wechat_bound_status": "0",
		"update_time":         now,
	}).Error; err != nil {
		log.Printf("[Supplier] 删除账号失败 id=%d: %v", id, err)
		ajaxError(c, "删除失败，请稍后再试")
		return
	}
	// token 加入黑名单（同退出登录）
	token := bearerToken(c)
	if token != "" && redis.Client != nil {
		if err := redis.AddToBlacklist(h.ctx(), token, 30*time.Minute); err != nil {
			// 黑名单写入失败不影响删除
		}
	}
	ajaxMsg(c, "账号已删除")
}

// BindWechat 供应商微信绑定账号登录（对应 Java SupplierLoginController.bindWechat + SupplierLoginService.bindWechatAndLogin）
// 成功：{"code":200,"data":{"status":"success","message":"登录成功","token":"..."}}
func (h *SupplierHandler) BindWechat(c *gin.Context) {
	var body struct {
		Username string `json:"username"`
		Password string `json:"password"`
		Code     string `json:"code"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		ajaxError(c, "微信授权信息无效")
		return
	}
	account := strings.TrimSpace(body.Username)
	password := body.Password
	code := strings.TrimSpace(body.Code)

	// 1. 参数校验（对应 Java loginPreCheck + code 非空）
	if account == "" || password == "" {
		ajaxError(c, "账号或密码不能为空")
		return
	}
	if len([]rune(password)) < 6 || len([]rune(password)) > 20 {
		ajaxError(c, "密码长度必须在6到20个字符之间")
		return
	}
	if len([]rune(account)) < 2 || len([]rune(account)) > 50 {
		ajaxError(c, "账号长度必须在2到50个字符之间")
		return
	}
	if code == "" {
		ajaxError(c, "微信授权信息无效")
		return
	}

	// 2. 获取 openId
	openID := getOpenIdByCode(code)
	if openID == "" {
		ajaxError(c, "获取微信用户信息失败，请重试")
		return
	}

	// 3. 账号密码验证
	supplier, errMsg := h.loadSupplier(account)
	if errMsg != "" {
		ajaxError(c, errMsg)
		return
	}
	if msg, locked := h.validateErrorCount(account); locked {
		ajaxError(c, msg)
		return
	}
	if err := verifyPassword(supplier.Password, password); err != nil {
		h.loginFail(account)
		ajaxError(c, "账号或密码错误")
		return
	}

	// 4. 检查 openId 是否已被其他账号绑定（对应 Java clearSupplierWechatBind）
	var existSupplier model.Supplier
	if err := h.db.Where("openid = ?", openID).First(&existSupplier).Error; err == nil && existSupplier.ID != supplier.ID {
		h.db.Model(&model.Supplier{}).Where("id = ?", existSupplier.ID).Updates(map[string]interface{}{
			"openid":              nil,
			"unionid":             nil,
			"wechat_bound_status": "0",
			"wechat_bound_time":   nil,
		})
	}

	// 5. 绑定 openId 到当前供应商（对应 Java updateSupplierWechatBind）
	now := time.Now()
	h.db.Model(&model.Supplier{}).Where("id = ?", supplier.ID).Updates(map[string]interface{}{
		"openid":              openID,
		"unionid":             nil,
		"wechat_bound_status": "1",
		"wechat_bound_time":   now,
	})

	// 6. 登录成功处理
	h.loginSuccess(account)
	h.recordLoginInfo(c, supplier)
	token := h.createToken(supplier)
	if token == "" {
		ajaxError(c, "登录失败，请稍后再试")
		return
	}
	ajaxData(c, gin.H{
		"status":  "success",
		"message": "登录成功",
		"token":   token,
	})
}
