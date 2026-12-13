package handler

import (
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	adm "github.com/snowflake/erp/services/admin/model"
	"gorm.io/gorm"
)

type AdminHandler struct {
	db *gorm.DB
}

func NewAdminHandler(db *gorm.DB) *AdminHandler {
	return &AdminHandler{db: db}
}

func (h *AdminHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/configs", h.ListConfigs)
	rg.GET("/configs/:key", h.GetConfig)
	rg.PUT("/configs/:key", h.UpdateConfig)
	rg.GET("/logs", h.ListLogs)
	rg.GET("/dashboard", h.GetDashboard)
	rg.POST("/dashboard", h.CreateDashboard)

	// 文件存储配置（PC「系统管理 / 文件存储」，仅超管）
	h.RegisterStorageRoutes(rg)

	// 文件管理（PC「系统管理 / 文件管理」，仅超管；直接读写当前生效的桶）
	h.RegisterFileRoutes(rg)
}

func (h *AdminHandler) ListConfigs(c *gin.Context) {
	var list []adm.AdmSystemConfig
	h.db.Where("status = 0").Find(&list)
	response.Success(c, list)
}

func (h *AdminHandler) GetConfig(c *gin.Context) {
	key := c.Param("key")
	var cfg adm.AdmSystemConfig
	if err := h.db.Where("config_key = ?", key).First(&cfg).Error; err != nil {
		response.Error(c, 500, "配置不存在")
		return
	}
	response.Success(c, cfg)
}

func (h *AdminHandler) UpdateConfig(c *gin.Context) {
	key := c.Param("key")
	var req struct {
		Value string `json:"configValue"`
	}
	c.ShouldBindJSON(&req)
	h.db.Model(&adm.AdmSystemConfig{}).Where("config_key = ?", key).Updates(map[string]interface{}{
		"config_value": req.Value,
		"update_time":  time.Now(),
	})
	response.Success(c, nil)
}

func (h *AdminHandler) ListLogs(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	module := c.Query("module")
	var total int64
	var list []adm.AdmOperationLog
	query := h.db.Model(&adm.AdmOperationLog{})
	if module != "" {
		query = query.Where("module = ?", module)
	}
	query.Count(&total)
	query.Offset((page - 1) * size).Limit(size).Order("create_time DESC").Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

func (h *AdminHandler) GetDashboard(c *gin.Context) {
	var dashboards []adm.AdmDashboard
	h.db.Where("status = 0").Order("sort ASC").Find(&dashboards)

	// 执行统计SQL并返回结果
	type DashboardResult struct {
		adm.AdmDashboard
		Data interface{} `json:"data"`
	}
	var results []DashboardResult
	for _, d := range dashboards {
		result := DashboardResult{AdmDashboard: d}
		if d.SQL != "" {
			var data []map[string]interface{}
			h.db.Raw(d.SQL).Scan(&data)
			result.Data = data
		}
		results = append(results, result)
	}
	response.Success(c, results)
}

func (h *AdminHandler) CreateDashboard(c *gin.Context) {
	var req adm.AdmDashboard
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	h.db.Create(&req)
	response.Success(c, req)
}
