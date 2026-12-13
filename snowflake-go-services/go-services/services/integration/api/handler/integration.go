package handler

import (
	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"gorm.io/gorm"
)

type IntegrationHandler struct {
	db *gorm.DB
}

func NewIntegrationHandler(db *gorm.DB) *IntegrationHandler {
	return &IntegrationHandler{db: db}
}

func (h *IntegrationHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/configs", h.ListConfigs)
	rg.POST("/configs", h.CreateConfig)
	rg.PUT("/configs/:id", h.UpdateConfig)
	rg.DELETE("/configs/:id", h.DeleteConfig)
	rg.GET("/logs", h.ListLogs)
}

func (h *IntegrationHandler) ListConfigs(c *gin.Context) {
	// TODO: list integration configs
	response.Success(c, []interface{}{})
}

func (h *IntegrationHandler) CreateConfig(c *gin.Context) {
	response.Success(c, nil)
}

func (h *IntegrationHandler) UpdateConfig(c *gin.Context) {
	response.Success(c, nil)
}

func (h *IntegrationHandler) DeleteConfig(c *gin.Context) {
	response.Success(c, nil)
}

func (h *IntegrationHandler) ListLogs(c *gin.Context) {
	response.Success(c, []interface{}{})
}
