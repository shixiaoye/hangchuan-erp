package model

import cmnmodel "github.com/snowflake/erp/common/model"

// Supplier 是 t_supplier 权威定义的别名（Phase 1 第十组）。
//
// 权威本体在 `common/model/supplier.go`：本服务登录/改密/记录登录信息与 purchase 管理端
// 共写这张表，故上收到 common/model。本包对 Supplier 的 Go 字段引用（Status/AccountStatus/
// ID/Account/SupplierName/TenantID/Password）与权威定义同名同类型，改别名不影响编译。
// 别名指向包外类型，TableName 由 cmnmodel.Supplier 自带，不能在本包再定义方法。
type Supplier = cmnmodel.Supplier

// WhOption 仓库下拉选项（对应 /wechat/warehouse/list 返回格式）
type WhOption struct {
	Value int64  `json:"value"`
	Label string `json:"label"`
	Code  string `json:"code"`
	Abbr  string `json:"abbr"`
}

// CatOption 物料分类下拉选项（对应 /wechat/materialCategory/list 返回格式）
type CatOption struct {
	Value int64  `json:"value"`
	Label string `json:"label"`
	Code  string `json:"code"`
}
