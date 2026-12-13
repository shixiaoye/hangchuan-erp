package model

import cmnmodel "github.com/snowflake/erp/common/model"

// MatMaterial / MatMaterialWithStock 是 t_material 权威定义的别名（Phase 1 第四组）。
//
// 权威本体在 `common/model/material.go`：这张表不只本服务在用 —— supplier 送货时
// `findOrCreateMaterial` 也会写它，所以按 Phase 1 规则归到跨服务共享的 common/model，
// 本包不再重复定义列集合。两个类型的分工：
//   - MatMaterial：读写都用（真实 20 列）；
//   - MatMaterialWithStock：只能用于带 `AS stock` 聚合别名的查询，不要拿它写库。
//
// 别名指向包外类型，TableName 由 cmnmodel.Material 自带，不需也不能在本包再定义方法。
type (
	MatMaterial          = cmnmodel.Material
	MatMaterialWithStock = cmnmodel.MaterialWithStock
)

// MatCategory 物料分类（对照 Java t_material_category）
//
// CreateBy/UpdateBy 是后补的：DB 一直有这两列，早期结构体没映射，所以管理端新建的
// 分类永远没有操作人（与 t_material 的 create_by 缺口同一回事）。
// 时间列故意仍不映射：DB 上是 DEFAULT CURRENT_TIMESTAMP / ON UPDATE CURRENT_TIMESTAMP，
// 一旦加进来就重演 Material 的教训 —— 零值 time 会被写成 '0000-00-00' 撞 NO_ZERO_DATE。
type MatCategory struct {
	ID           int64  `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	CategoryCode string `gorm:"column:category_code;size:50;not null" json:"categoryCode"`
	CategoryName string `gorm:"column:category_name;size:100;not null" json:"categoryName"`
	ParentID     int64  `gorm:"column:parent_id;default:0" json:"parentId"`
	Ancestors    string `gorm:"column:ancestors;size:500" json:"ancestors"`
	SortOrder    int    `gorm:"column:sort_order;default:0" json:"sortOrder"`
	Status       string `gorm:"column:status;size:1;default:0" json:"status"`
	Remark       string `gorm:"column:remark;size:500" json:"remark"`
	CreateBy     string `gorm:"column:create_by;size:64" json:"createBy"`
	UpdateBy     string `gorm:"column:update_by;size:64" json:"updateBy"`
}

func (MatCategory) TableName() string { return "t_material_category" }
