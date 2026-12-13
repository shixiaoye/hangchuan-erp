package handler

import (
	"os"
	"path/filepath"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/database"
	"github.com/snowflake/erp/common/response"
)

// AppVersionInfo 客户端版本检测信息
type AppVersionInfo struct {
	App         string `json:"app"`         // 端标识：business/production/purchase/supplier/warehouse/admin
	Version     string `json:"version"`     // 最新版本号（如 1.0.1）
	Build       int    `json:"build"`       // 最新构建号（数值比较，大于当前 build 即提示升级）
	UpdateLog   string `json:"updateLog"`   // 更新说明
	ApkUrl      string `json:"apkUrl"`      // Android APK 下载地址
	IosUrl      string `json:"iosUrl"`      // iOS 跳转地址（App Store）
	ForceUpdate bool   `json:"forceUpdate"` // 是否强制升级（false=可稍后）
}

// AppVersionConfig 数据库 APP 版本配置（表 app_version_config）
type AppVersionConfig struct {
	ID          int64  `gorm:"column:id"`
	AppKey      string `gorm:"column:app_key"`
	AppName     string `gorm:"column:app_name"`
	Version     string `gorm:"column:version"`
	Build       int    `gorm:"column:build"`
	UpdateLog   string `gorm:"column:update_log"`
	ApkUrl      string `gorm:"column:apk_url"`
	IosUrl      string `gorm:"column:ios_url"`
	ForceUpdate bool   `gorm:"column:force_update"`
}

// handleAppVersion 版本检测接口 GET /api/app/version?app=business
// 无须认证；版本配置从数据库 app_version_config 表读取（运维可在线调整 build/apk_url 等）
// 客户端用 build（构建号）做数值比较，大于本机 build 即提示升级
func (h *GatewayHandler) handleAppVersion(c *gin.Context) {
	app := c.Query("app")
	var cfg AppVersionConfig
	err := database.DB.Where("app_key = ? AND enabled = 1", app).First(&cfg).Error
	if err != nil {
		response.Error(c, 400, "未知的APP端标识")
		return
	}
	response.Success(c, AppVersionInfo{
		App:         cfg.AppKey,
		Version:     cfg.Version,
		Build:       cfg.Build,
		UpdateLog:   cfg.UpdateLog,
		ApkUrl:      cfg.ApkUrl,
		IosUrl:      cfg.IosUrl,
		ForceUpdate: cfg.ForceUpdate,
	})
}

// apkBaseDir APK 静态文件根目录（Docker 镜像内，dockerfile 会 COPY apk/ 到 /app/apk）
const apkBaseDir = "/app/apk"

// handleApkDownload APK 下载接口 GET /apk/<file>
// 供客户端升级安装包下载，返回 application/vnd.android.package-archive 以便系统安装器直接接管
func (h *GatewayHandler) handleApkDownload(c *gin.Context) {
	file := strings.TrimPrefix(c.Param("path"), "/apk/")
	// 防目录穿越：只允许文件名，禁止 / 或 ..
	if file == "" || strings.Contains(file, "..") || strings.Contains(file, "/") || strings.Contains(file, "\\") {
		response.Error(c, 400, "非法的APK文件名")
		return
	}
	fullPath := filepath.Join(apkBaseDir, file)
	if _, err := os.Stat(fullPath); err != nil {
		response.Error(c, 404, "APK文件不存在")
		return
	}
	c.Header("Content-Type", "application/vnd.android.package-archive")
	c.Header("Content-Disposition", "attachment; filename="+file)
	c.Header("Cache-Control", "no-cache")
	c.File(fullPath)
}
