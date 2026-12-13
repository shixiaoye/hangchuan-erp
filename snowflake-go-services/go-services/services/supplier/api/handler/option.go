package handler

import (
	"github.com/gin-gonic/gin"

	"github.com/snowflake/erp/services/supplier/model"
)

// WarehouseOption 仓库选项（对应 Java WarehouseController.list 转换格式）
type WarehouseOption struct {
	Value int64  `json:"value"`
	Label string `json:"label"`
	Code  string `json:"code"`
	Abbr  string `json:"abbr"`
}

// CategoryOption 物料分类选项（对应 Java MaterialCategoryController.list 转换格式）
type CategoryOption struct {
	Value int64  `json:"value"`
	Label string `json:"label"`
	Code  string `json:"code"`
}

// WarehouseList 启用仓库列表（对应 Java WarehouseController.list）
// 过滤：is_delete=0 且 is_enable=1，order by id
// 响应：{"code":200,"data":[{value,label,code,abbr},...]}
func (h *SupplierHandler) WarehouseList(c *gin.Context) {
	var list []model.WarehouseView
	if err := h.db.Where("is_delete = 0 AND is_enable = 1").Order("id asc").Find(&list).Error; err != nil {
		ajaxError(c, "获取仓库列表失败: "+err.Error())
		return
	}
	options := make([]WarehouseOption, 0, len(list))
	for _, wh := range list {
		options = append(options, WarehouseOption{
			Value: wh.ID,
			Label: wh.WhName,
			Code:  wh.WhCode,
			Abbr:  wh.WhAbbr,
		})
	}
	ajaxData(c, options)
}

// MaterialCategoryList 正常状态物料分类列表（对应 Java MaterialCategoryController.list）
// 过滤：status='0'，order by sort_order asc, category_name asc
// 响应：{"code":200,"data":[{value,label,code},...]}
func (h *SupplierHandler) MaterialCategoryList(c *gin.Context) {
	var list []model.CategoryView
	if err := h.db.Where("status = '0'").Order("sort_order asc, category_name asc").Find(&list).Error; err != nil {
		ajaxError(c, "查询失败: "+err.Error())
		return
	}
	options := make([]CategoryOption, 0, len(list))
	for _, cat := range list {
		options = append(options, CategoryOption{
			Value: cat.ID,
			Label: cat.CategoryName,
			Code:  cat.CategoryCode,
		})
	}
	ajaxData(c, options)
}
