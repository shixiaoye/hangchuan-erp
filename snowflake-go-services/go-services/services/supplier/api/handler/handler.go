package handler

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/mojocn/base64Captcha"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"

	"github.com/snowflake/erp/common/auth"
	"github.com/snowflake/erp/common/redis"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/services/supplier/model"
)

// 微信小程序配置（对应 Java WeChatConfig：snowflake-wechat-admin application-dev.yml）
var (
	wechatAppID     = os.Getenv("WECHAT_APP_ID")
	wechatAppSecret = os.Getenv("WECHAT_APP_SECRET")
)

const jscode2session = "https://api.weixin.qq.com/sns/jscode2session"

// 供应商默认权限（对应 Java SupplierUserDetailsService.SUPPLIER_PERMISSIONS）
var supplierPermissions = []string{
	"system:supplier:self",
	"system:supplier:list",
	"purchase:outbound:submit",
	"purchase:outbound:list",
}

// 供应商登录错误计数 Redis 键前缀（对应 Java SupplierPasswordService）
const supplierLoginErrorPrefix = "supplier_login_error_count:"

// 最大登录错误次数 / 锁定时间（分钟）
const (
	maxRetryCount = 5
	lockTimeMin   = 10
)

// SupplierHandler 供应商服务处理器
type SupplierHandler struct {
	db           *gorm.DB
	jwtService   *auth.JWTService
	captchaStore base64Captcha.Store
}

// NewSupplierHandler 创建处理器
func NewSupplierHandler(db *gorm.DB, jwtService *auth.JWTService) *SupplierHandler {
	return &SupplierHandler{
		db:           db,
		jwtService:   jwtService,
		captchaStore: base64Captcha.NewMemoryStore(10000, 10*time.Minute),
	}
}

// RegisterRoutes 注册全部路由（对齐 Java 网关转发路径，白名单外的路径由网关 JWT 校验）
func (h *SupplierHandler) RegisterRoutes(r *gin.Engine) {
	// ===== 供应商认证（/supplier/**）=====
	supplier := r.Group("/supplier")
	{
		supplier.POST("/login", h.Login)
		supplier.POST("/logout", h.Logout)
		supplier.GET("/getInfo", h.GetInfo)
		supplier.GET("/captcha", h.GetCaptcha)
		supplier.POST("/wechatLogin", h.WechatLogin)
		supplier.POST("/bindWechat", h.BindWechat)
		supplier.POST("/changePassword", h.ChangePassword)
		supplier.POST("/deleteAccount", h.DeleteAccount)
	}

	// ===== 微信端业务接口（/wechat/**）=====
	wechat := r.Group("/wechat")
	{
		// 出货单（/wechat/supplier/outbound/**）
		outbound := wechat.Group("/supplier/outbound")
		{
			outbound.GET("/list", h.SubmitList)
			outbound.POST("/submit", h.SubmitOutbound)
			outbound.DELETE("/:id", h.DeleteSubmit)
			outbound.GET("/:id", h.SubmitDetail)
			outbound.GET("/log/:submitId", h.SubmitLogs)
			outbound.GET("/discrepancy/list", h.DiscrepancyList)
			outbound.GET("/discrepancy/count", h.DiscrepancyCount)
			outbound.GET("/discrepancy/available", h.AvailableDiscrepancies)
			outbound.POST("/replenish", h.ReplenishOutbound)
			outbound.GET("/replenish/list", h.ReplenishList)
			outbound.GET("/replenish/count", h.ReplenishCount)
			outbound.GET("/replenish/:parentSubmitId", h.ReplenishByParent)
			outbound.POST("/write-off/apply", h.WriteOffApply)
		}
		// 采购订单（/wechat/supplier/purchaseOrder/**）
		purchaseOrder := wechat.Group("/supplier/purchaseOrder")
		{
			purchaseOrder.GET("/myList", h.PurchaseMyList)
			purchaseOrder.GET("/pendingCount", h.PurchasePendingCount)
			purchaseOrder.GET("/:id", h.PurchaseDetail)
		}
		// 选项接口
		wechat.GET("/warehouse/list", h.WarehouseList)
		wechat.GET("/materialCategory/list", h.MaterialCategoryList)
		// OCR 识别
		wechat.POST("/ocr/submit", h.OcrSubmit)
		wechat.GET("/ocr/query/:taskId", h.OcrQuery)
	}
}

// ======================== 响应辅助（双端兼容） ========================
// 说明：小程序 request.js 在 code==200 时 resolve(result.data || result)，
// Flutter ApiResponse 取 json['data']，因此统一将业务数据放入 data 内嵌，
// 列表额外在 data 中带 rows/total（两端均可取到）。

// ajaxData 标准成功响应：data 内嵌业务对象/数组
func ajaxData(c *gin.Context, data interface{}) {
	response.Success(c, data)
}

// ajaxMsg 纯消息成功响应
func ajaxMsg(c *gin.Context, msg string) {
	c.JSON(200, gin.H{"code": 200, "msg": msg})
}

// ajaxPage 列表分页响应：data:{rows,total,page,size,pageNum,pageSize}
func ajaxPage(c *gin.Context, rows interface{}, total int64, pageNum, pageSize int) {
	response.Success(c, gin.H{
		"rows":     rows,
		"total":    total,
		"page":     pageNum,
		"size":     pageSize,
		"pageNum":  pageNum,
		"pageSize": pageSize,
	})
}

// ajaxError 错误响应（code=500，对齐 RuoYi ServiceException）
func ajaxError(c *gin.Context, msg string) {
	response.Error(c, 500, msg)
}

// ======================== 公共辅助 ========================

// currentSupplierID 从网关注入的 X-User-Id 获取当前供应商 ID
func (h *SupplierHandler) currentSupplierID(c *gin.Context) (int64, bool) {
	raw := c.GetHeader("X-User-Id")
	if raw == "" {
		return 0, false
	}
	id, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || id <= 0 {
		return 0, false
	}
	return id, true
}

// bearerToken 提取 Authorization: Bearer xxx
func bearerToken(c *gin.Context) string {
	authHeader := c.GetHeader("Authorization")
	if strings.HasPrefix(authHeader, "Bearer ") {
		return strings.TrimSpace(authHeader[7:])
	}
	return ""
}

// generateNo 生成业务单号（对齐 Java：SO/RK + yyyyMMdd + 毫秒后4位）
func generateNo(prefix string) string {
	now := time.Now()
	ms := now.UnixMilli() % 10000
	return prefix + now.Format("20060102") + strconv.FormatInt(ms, 10)
}

// verifyPassword 校验密码（对齐 Java BCryptPasswordEncoder）
func verifyPassword(storedPassword, inputPassword string) error {
	return bcrypt.CompareHashAndPassword([]byte(storedPassword), []byte(inputPassword))
}

// loadSupplier 按账号加载供应商并做状态校验（对应 Java SupplierUserDetailsService.loadUserByUsername）
func (h *SupplierHandler) loadSupplier(account string) (*model.Supplier, string) {
	var supplier model.Supplier
	if err := h.db.Where("account = ?", account).First(&supplier).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, "供应商账号不存在"
		}
		log.Printf("[Supplier] 查询供应商失败 account=%s: %v", account, err)
		return nil, "系统繁忙，请稍后再试"
	}
	if supplier.Status == "2" {
		return nil, "供应商已被删除"
	}
	// t_supplier.status：0=正常 1=停用（PC 端语义）；但 Flutter/小程序端按 1=合作中、0=停用写入与展示，
	// 统一以业务现状为准：status=0 视为停用拦截（修复历史迁移语义冲突）
	if supplier.Status == "0" {
		return nil, "供应商已被停用"
	}
	if supplier.AccountStatus == "1" {
		return nil, "供应商账户已被停用"
	}
	if supplier.AccountStatus == "2" {
		return nil, "供应商账户已被锁定，请联系管理员"
	}
	if supplier.AccountStatus == "3" {
		return nil, "供应商账号已注销"
	}
	return &supplier, ""
}

// validateErrorCount 检查 Redis 错误计数是否达到锁定阈值（对应 Java SupplierPasswordService.validate 后半段）
func (h *SupplierHandler) validateErrorCount(account string) (string, bool) {
	if redis.Client == nil {
		return "", false
	}
	ctx := h.ctx()
	key := supplierLoginErrorPrefix + account
	n, err := redis.Client.Get(ctx, key).Int()
	if err != nil {
		return "", false
	}
	if n >= maxRetryCount {
		// 锁定账户（对应 Java lockAccount）
		h.db.Model(&model.Supplier{}).Where("account = ?", account).Updates(map[string]interface{}{
			"account_status":   "2",
			"lock_time":        time.Now(),
			"login_fail_count": n,
		})
		redis.Client.Del(ctx, key)
		return "登录错误次数过多，账户已被锁定" + strconv.Itoa(lockTimeMin) + "分钟", true
	}
	return "", false
}

// loginFail 登录失败增加错误计数（对应 Java SupplierPasswordService.loginFail）
func (h *SupplierHandler) loginFail(account string) {
	if redis.Client == nil {
		return
	}
	redis.Client.Incr(h.ctx(), supplierLoginErrorPrefix+account)
}

// loginSuccess 登录成功清除错误计数
func (h *SupplierHandler) loginSuccess(account string) {
	if redis.Client == nil {
		return
	}
	redis.Client.Del(h.ctx(), supplierLoginErrorPrefix+account)
}

// recordLoginInfo 记录登录时间与 IP（对应 Java SupplierLoginService.recordLoginInfo）
func (h *SupplierHandler) recordLoginInfo(c *gin.Context, supplier *model.Supplier) {
	h.db.Model(&model.Supplier{}).Where("id = ?", supplier.ID).Updates(map[string]interface{}{
		"last_login_time": time.Now(),
		"last_login_ip":   c.ClientIP(),
	})
}

// createToken 生成供应商 JWT（网关验证同一密钥，注入 X-User-Id）
func (h *SupplierHandler) createToken(supplier *model.Supplier) string {
	pair, err := h.jwtService.GenerateToken(supplier.ID, supplier.Account, supplier.SupplierName, 0, supplier.TenantID, []string{"supplier"}, supplierPermissions)
	if err != nil {
		log.Printf("[Supplier] 生成 token 失败 id=%d: %v", supplier.ID, err)
		return ""
	}
	return pair.AccessToken
}

// getOpenIdByCode 微信 code 换 openid（对应 Java SupplierLoginService.getOpenIdByCode）
func getOpenIdByCode(code string) string {
	url := jscode2session + "?appid=" + wechatAppID + "&secret=" + wechatAppSecret +
		"&js_code=" + code + "&grant_type=authorization_code"
	result, err := getJSON(url)
	if err != nil {
		log.Printf("[Supplier] 微信 code2session 请求失败: %v", err)
		return ""
	}
	if errcode, ok := result["errcode"].(float64); ok && errcode != 0 {
		log.Printf("[Supplier] 微信 code2session 返回错误: %v", result)
		return ""
	}
	openID, _ := result["openid"].(string)
	return openID
}

// ctx 返回带超时的上下文（供 Redis 等调用）
func (h *SupplierHandler) ctx() (ctx context.Context) {
	ctx, _ = context.WithTimeout(context.Background(), 5*time.Second)
	return
}

// getJSON 发起 GET 请求并解析 JSON
func getJSON(url string) (map[string]interface{}, error) {
	client := &http.Client{Timeout: 10 * time.Second}
	resp, err := client.Get(url)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	var result map[string]interface{}
	if err := json.Unmarshal(body, &result); err != nil {
		return nil, err
	}
	return result, nil
}

// downloadImageAsBase64 下载图片并转为 base64（对应 Java OcrServiceImpl.downloadImageAndConvertToBase64）
func downloadImageAsBase64(imageURL string) (string, error) {
	client := &http.Client{
		Timeout: 20 * time.Second,
	}
	resp, err := client.Get(imageURL)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", errors.New("图片下载失败: HTTP " + strconv.Itoa(resp.StatusCode))
	}
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}
	return base64.StdEncoding.EncodeToString(body), nil
}
