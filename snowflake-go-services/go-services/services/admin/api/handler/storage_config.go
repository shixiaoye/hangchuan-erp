package handler

import (
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/model"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	"github.com/snowflake/erp/common/uploader"
	"gorm.io/gorm"
)

// 文件存储配置管理（PC「系统管理 / 文件存储」页面）
//
// 为什么只给超管：这张表决定“全部租户的图片附件往哪个桶写”，属平台级资源，
// 而且 access_secret 一旦读出去就是外泄。菜单 roles='S' 只是把入口藏起来，
// 真正的门是本文件的 requireSuperAdmin —— 页面 URL 可以手输，菜单挡不住。
//
// 改完不需要重启：uploader 每 60 秒重载一次 enabled='1' 的那行（gateway 与各服务的
// uploader.Init 都是同一张表），所以页面保存后一分钟内自然生效。

// RegisterStorageRoutes 由 RegisterRoutes 调用，挂在同一个 /api/admin 组下
func (h *AdminHandler) RegisterStorageRoutes(rg *gin.RouterGroup) {
	rg.GET("/storage-providers", h.ListStorageProviders)
	rg.GET("/storage-configs", h.ListStorageConfigs)
	rg.POST("/storage-configs", h.CreateStorageConfig)
	rg.PUT("/storage-configs/:id", h.UpdateStorageConfig)
	rg.DELETE("/storage-configs/:id", h.DeleteStorageConfig)
	rg.PUT("/storage-configs/:id/enable", h.EnableStorageConfig)
	rg.POST("/storage-configs/test", h.TestStorageConfig)
}

// storageConfigForm 入参。密钥只出现在写入方向，与出参分开定义，
// 避免“读接口顺手把 SK 带出去”变成既成事实。
type storageConfigForm struct {
	Provider     string `json:"provider"`
	Endpoint     string `json:"endpoint"`
	Bucket       string `json:"bucket"`
	BucketURL    string `json:"bucketUrl"`
	AccessKey    string `json:"accessKey"`
	AccessSecret string `json:"accessSecret"`
	Region       string `json:"region"`
	Remark       string `json:"remark"`
}

// storageConfigView 出参：表记录 + 密钥脱敏串。
// model.FileStorageConfig 里 AccessSecret 打了 json:"-"，这里靠 mask 让人判断“配过没配过”。
type storageConfigView struct {
	model.FileStorageConfig
	HasSecret  bool   `json:"hasSecret"`
	SecretMask string `json:"secretMask"`
}

func (h *AdminHandler) requireSuperAdmin(c *gin.Context) bool {
	if !tenant.IsSuperAdmin(c) {
		response.Forbidden(c, "仅超级管理员可管理文件存储配置")
		return false
	}
	return true
}

func (h *AdminHandler) ListStorageProviders(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	response.Success(c, gin.H{"providers": uploader.Providers()})
}

func (h *AdminHandler) ListStorageConfigs(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	var rows []model.FileStorageConfig
	if err := h.db.Order("id ASC").Find(&rows).Error; err != nil {
		response.Error(c, 500, "读取存储配置失败")
		return
	}
	views := make([]storageConfigView, 0, len(rows))
	for _, r := range rows {
		views = append(views, storageConfigView{
			FileStorageConfig: r,
			HasSecret:         strings.TrimSpace(r.AccessSecret) != "",
			SecretMask:        maskSecret(r.AccessSecret),
		})
	}
	response.Success(c, views)
}

// maskSecret 只留后 4 位：够判断“是不是我要的那把钥匙”，不够拼出凭证
func maskSecret(secret string) string {
	s := strings.TrimSpace(secret)
	if s == "" {
		return ""
	}
	if len(s) <= 4 {
		return "****"
	}
	return "****" + s[len(s)-4:]
}

// bindAndNormalize 解析表单并做保存前的归一化与校验。
//
// 地址补协议这一步必须在落库前做：uploader 侧 resolveBaseURL 也会补，
// 但补出来的值前端看不见，等图片打不开才反推“原来存的是 IP 却补了 https”太晚。
// 落库存归一化后的形态，页面显示的就是实际生效的。
func bindAndNormalize(c *gin.Context, keepSecretFrom int64, db *gorm.DB) (f storageConfigForm, cfg uploader.Config, ok bool) {
	if err := c.ShouldBindJSON(&f); err != nil {
		response.BadRequest(c, "参数错误")
		return f, cfg, false
	}
	f.Provider = strings.TrimSpace(f.Provider)
	f.Endpoint = strings.TrimSpace(f.Endpoint)
	f.Bucket = strings.TrimSpace(f.Bucket)
	f.BucketURL = strings.TrimSpace(f.BucketURL)
	f.AccessKey = strings.TrimSpace(f.AccessKey)
	f.AccessSecret = strings.TrimSpace(f.AccessSecret)
	f.Region = strings.TrimSpace(f.Region)

	if f.Provider == "" || f.Bucket == "" || f.Endpoint == "" {
		response.BadRequest(c, "厂商、Endpoint、桶名必填")
		return f, cfg, false
	}
	if !uploader.Supports(f.Provider) {
		response.BadRequest(c, fmt.Sprintf("未注册的存储厂商: %s", f.Provider))
		return f, cfg, false
	}
	f.Endpoint = uploader.EnsureScheme(f.Endpoint)
	if f.BucketURL != "" {
		f.BucketURL = uploader.EnsureScheme(f.BucketURL)
	}

	// 编辑时密钥留空表示“沿用库里那把”，不是“清空”
	if f.AccessSecret == "" && keepSecretFrom > 0 {
		var row model.FileStorageConfig
		if err := db.First(&row, keepSecretFrom).Error; err == nil {
			f.AccessSecret = row.AccessSecret
		}
	}

	cfg = uploader.Config{
		Provider:     f.Provider,
		Endpoint:     f.Endpoint,
		Bucket:       f.Bucket,
		BucketURL:    f.BucketURL,
		AccessKey:    f.AccessKey,
		AccessSecret: f.AccessSecret,
		Region:       f.Region,
	}
	return f, cfg, true
}

func (h *AdminHandler) CreateStorageConfig(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	f, _, ok := bindAndNormalize(c, 0, h.db)
	if !ok {
		return
	}
	now := time.Now()
	row := model.FileStorageConfig{
		Provider:     f.Provider,
		Endpoint:     f.Endpoint,
		Bucket:       f.Bucket,
		BucketURL:    f.BucketURL,
		AccessKey:    f.AccessKey,
		AccessSecret: f.AccessSecret,
		Region:       f.Region,
		Enabled:      "0", // 新加的配先禁用，靠「启用」按钮切，避免手一抖就换掉全站存储
		Remark:       strings.TrimSpace(f.Remark),
		CreateTime:   &now,
		UpdateTime:   &now,
	}
	if err := h.db.Create(&row).Error; err != nil {
		response.Error(c, 500, "保存失败")
		return
	}
	response.Success(c, storageConfigView{
		FileStorageConfig: row,
		HasSecret:         strings.TrimSpace(f.AccessSecret) != "",
		SecretMask:        maskSecret(f.AccessSecret),
	})
}

func (h *AdminHandler) UpdateStorageConfig(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	if id <= 0 {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur model.FileStorageConfig
	if err := h.db.First(&cur, id).Error; err != nil {
		response.Error(c, 500, "配置不存在")
		return
	}
	f, cfg, ok := bindAndNormalize(c, id, h.db)
	if !ok {
		return
	}
	// 用 cfg 里的值写库：归一化后的地址（带协议）才是实际生效的形态
	updates := map[string]interface{}{
		"provider":      cfg.Provider,
		"endpoint":      cfg.Endpoint,
		"bucket":        cfg.Bucket,
		"bucket_url":    cfg.BucketURL,
		"access_key":    cfg.AccessKey,
		"access_secret": cfg.AccessSecret,
		"region":        cfg.Region,
		"remark":        strings.TrimSpace(f.Remark),
		"update_time":   time.Now(),
	}
	if err := h.db.Model(&model.FileStorageConfig{}).Where("id = ?", id).Updates(updates).Error; err != nil {
		response.Error(c, 500, "保存失败")
		return
	}
	var row model.FileStorageConfig
	h.db.First(&row, id)
	response.Success(c, storageConfigView{
		FileStorageConfig: row,
		HasSecret:         strings.TrimSpace(row.AccessSecret) != "",
		SecretMask:        maskSecret(row.AccessSecret),
	})
}

func (h *AdminHandler) DeleteStorageConfig(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	if id <= 0 {
		response.BadRequest(c, "参数错误")
		return
	}
	var row model.FileStorageConfig
	if err := h.db.First(&row, id).Error; err != nil {
		response.Error(c, 500, "配置不存在")
		return
	}
	// 启用中的行不能直接删：删掉后 uploader 会静默回退到环境变量里的 OSS 兜底，
	// 等于换了个存储厂商而没人知道。要删先启用别的配置。
	if row.Enabled == "1" {
		response.BadRequest(c, "该配置正在启用中，请先启用其他配置再删除")
		return
	}
	if err := h.db.Delete(&model.FileStorageConfig{}, id).Error; err != nil {
		response.Error(c, 500, "删除失败")
		return
	}
	response.Success(c, nil)
}

// EnableStorageConfig 把指定行置为唯一启用行。
//
// 启用前先探一次桶：这一按下去全站上传就换了目标，配错的代价是“用户传图全失败”，
// 所以宁可在这里拒绝，也不让脏配置进生产。
func (h *AdminHandler) EnableStorageConfig(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	if id <= 0 {
		response.BadRequest(c, "参数错误")
		return
	}
	var row model.FileStorageConfig
	if err := h.db.First(&row, id).Error; err != nil {
		response.Error(c, 500, "配置不存在")
		return
	}
	if row.Enabled == "1" {
		response.Success(c, gin.H{"message": "该配置已是启用状态"})
		return
	}
	msg, err := uploader.Probe(uploader.ConfigFromRow(row))
	if err != nil {
		response.BadRequest(c, "启用前检查未通过: "+err.Error())
		return
	}

	err = h.db.Transaction(func(tx *gorm.DB) error {
		if e := tx.Model(&model.FileStorageConfig{}).
			Where("enabled = ?", "1").
			Update("enabled", "0").Error; e != nil {
			return e
		}
		return tx.Model(&model.FileStorageConfig{}).
			Where("id = ?", id).
			Updates(map[string]interface{}{"enabled": "1", "update_time": time.Now()}).Error
	})
	if err != nil {
		response.Error(c, 500, "启用失败")
		return
	}
	response.Success(c, gin.H{"message": msg})
}

// TestStorageConfig 用表单里当前填的配置探一次，不落库、不影响正在生效的配置。
// 编辑已有配置时带上 id：密钥没重填就拿库里那把去探，否则必然失败。
func (h *AdminHandler) TestStorageConfig(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	keepID, _ := strconv.ParseInt(c.Query("id"), 10, 64)
	_, cfg, ok := bindAndNormalize(c, keepID, h.db)
	if !ok {
		return
	}
	msg, err := uploader.Probe(cfg)
	if err != nil {
		response.BadRequest(c, err.Error())
		return
	}
	response.Success(c, gin.H{"message": msg})
}
