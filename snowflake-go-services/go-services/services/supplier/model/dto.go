package model

import (
	"time"

	cmnmodel "github.com/snowflake/erp/common/model"
)

// SubmitOutboundDTO 供应商出货单提交/补发请求体（对应 Java SupplierOutboundSubmitDTO）
type SubmitOutboundDTO struct {
	WarehouseID     int64          `json:"warehouseId"`     // 目标仓库ID（可选，仓库管理员确认时指定）
	PurchaseOrderID int64          `json:"purchaseOrderId"` // 关联采购订单ID（可选）
	PurchaseOrderNo string         `json:"purchaseOrderNo"` // 关联采购订单号（冗余）
	ParentSubmitID  int64          `json:"parentSubmitId"`  // 原差异单ID（补发时必填）
	DeliveryNoteNo  string         `json:"deliveryNoteNo"`  // 送货单号
	DeliveryDate    string         `json:"deliveryDate"`    // 送货日期 yyyy-MM-dd
	LicensePlate    string         `json:"licensePlate"`    // 车牌号
	DriverName      string         `json:"driverName"`      // 司机姓名
	DriverPhone     string         `json:"driverPhone"`     // 司机电话
	TotalAmount     float64        `json:"totalAmount"`     // 总金额
	ImageURL        string         `json:"imageUrl"`        // 送货单图片URL
	Remark          string         `json:"remark"`          // 备注
	Materials       []MaterialItem `json:"materials"`       // 物料明细列表
}

// MaterialItem 物料明细项（对应 Java SupplierOutboundSubmitDTO.MaterialItem）
type MaterialItem struct {
	MaterialID   int64   `json:"materialId"`
	MaterialCode string  `json:"materialCode"`
	Name         string  `json:"name"`
	Spec         string  `json:"spec"`
	Length       string  `json:"length"`
	Material     string  `json:"material"`
	Quantity     float64 `json:"quantity"`
	Unit         string  `json:"unit"`
	UnitPrice    float64 `json:"unitPrice"`
	Amount       float64 `json:"amount"`
	CategoryID   int64   `json:"categoryId"`
	CategoryName string  `json:"categoryName"`
	Remark       string  `json:"remark"`
	// ParentDetailID 捎带补发来源原差异单明细ID（0=正常行；大于0时按补发处理）
	ParentDetailID int64 `json:"parentDetailId"`
}

// SupplierMaterial 是 t_material 权威定义的别名（Phase 1 第四组）。
//
// 权威本体在 `common/model/material.go`：本包与 material 服务共写这一张表
// （`findOrCreateMaterial` 在供应商送货时按“名称+规格+长度+材质”查不到就建），
// 所以不能在本包另存一份列集合。本地旧定义与对方的差异已消除：
//   - 旧定义里的 create_by/update_by（对方没有）—— 现在双方都有；
//   - 旧定义里的 `UpdateTime *time.Time`（对方是 time.Time）—— 统一为 time.Time。
//     这带来一条硬性要求：写入前必须显式赋值。零值 time.Time 会被驱动写成
//     '0000-00-00 00:00:00'，而本库 sql_mode 含 NO_ZERO_DATE → Error 1292，整笔送货事务
//     回滚（已在 findOrCreateMaterial 里补上，实测记录见 docs §3.12）。
//     NULL 读进非指针字段不报错：barcode/alias 在 77 行里全是 NULL，合并前对方就是
//     非指针读法，实测响应里得到空串。
//
// 租户归属（第五组改新建定归属，第六组 D6 拍板“按租户隔离”后查找也跟随）：本路径
// 创建物料时必须显式把 TenantID 设成登录供应商的租户。不赋值时 GORM 会把 `default:1` tag
// 的值显式写进 INSERT，而开发库现有数据全在 tenant_id=4（实测：物料 77 行、供应商 11 家都是 4），
// 物料列表又按当前租户过滤 —— 自动建出来的料就是谁也查不到的孤岛。
// 查找同样按 tenant_id 限定，与已租户化的唯一键口径一致：`uk_material_unique` 已从全局的
// (material_name, specification, length, material_type) 改为 (tenant_id, ...同四列)
// （迁移 sql/migrate/20261025_material_tenant_isolation.sql）。两者必须同步：索引还是全局键时
// 若查找加租户，第二个租户送同名料会「miss→INSERT→1062 回滚」（实测）；索引租户化后查找按租户才正确。
// 口径讨论见 docs §3.14 与 §7 D6。管理端（material 服务 CreateMaterial）用 common/tenant.BodyTenantID。
type SupplierMaterial = cmnmodel.Material

// WarehouseView 仓库只读投影（t_warehouse，仓库档案的属主是 warehouse 服务的 WhWarehouse）
//
// 只读：本包对这张表只有 Find/First（仓库选项接口、提交时校验收货仓库并取仓库名），
// 没有任何写入；实例也不直接进响应（映成 WarehouseOption 后才返回），json 标签实际未被使用，
// 所以改名 *View 零契约影响，仅用于声明“这是有意的投影，不是重复权威”。
type WarehouseView struct {
	ID         int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	WhName     string    `gorm:"column:warehouse_name;size:255;not null" json:"warehouseName"`
	WhCode     string    `gorm:"column:warehouse_code;size:255" json:"warehouseCode"`
	WhAbbr     string    `gorm:"column:warehouse_abbr;size:255" json:"warehouseAbbr"`
	IsEnable   string    `gorm:"column:is_enable;size:1;default:1" json:"isEnable"`
	IsDelete   string    `gorm:"column:is_delete;size:1;default:0" json:"isDelete"`
	CreateTime time.Time `gorm:"column:create_time" json:"createTime"`
}

func (WarehouseView) TableName() string { return "t_warehouse" }

// CategoryView 物料分类只读投影（t_material_category，属主是 material 服务的 MatCategory）
//
// 同上：只读、不进响应（映成 CategoryOption），只取选项接口需要的几列。
type CategoryView struct {
	ID           int64  `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	CategoryCode string `gorm:"column:category_code;size:50;not null" json:"categoryCode"`
	CategoryName string `gorm:"column:category_name;size:100;not null" json:"categoryName"`
	SortOrder    int64  `gorm:"column:sort_order;default:0" json:"sortOrder"`
	Status       string `gorm:"column:status;size:1;default:0" json:"status"`
}

func (CategoryView) TableName() string { return "t_material_category" }
