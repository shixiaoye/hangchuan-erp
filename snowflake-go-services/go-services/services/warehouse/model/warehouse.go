package model

import "time"

// WhWarehouse 仓库（对应 Java t_warehouse）
type WhWarehouse struct {
	ID         int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID   int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	PID        int64      `gorm:"column:pid;default:0" json:"pid"`
	WhName     string     `gorm:"column:warehouse_name;size:255;not null" json:"whName"`
	WhCode     string     `gorm:"column:warehouse_code;size:255" json:"whCode"`
	WhAbbr     string     `gorm:"column:warehouse_abbr;size:255" json:"whAbbr"`
	Address    string     `gorm:"-" json:"address"` // t_warehouse 无此列
	Manager    string     `gorm:"column:warehouse_admin;size:255" json:"manager"`
	Phone      string     `gorm:"column:warehouse_admin_mobile;size:20" json:"phone"`
	Status     string     `gorm:"column:is_enable;size:1;default:1" json:"status"`
	DelFlag    string     `gorm:"column:is_delete;size:1;default:0" json:"delFlag"`
	Remark     string     `gorm:"-" json:"remark"` // t_warehouse 无此列
	CreateTime time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 非表字段
	Children []WhWarehouse `gorm:"-" json:"children,omitempty"`
}

func (WhWarehouse) TableName() string { return "t_warehouse" }

// WhInventory 库存（对应 Java t_material_stock）
type WhInventory struct {
	ID                int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID          int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	MaterialID        int64      `gorm:"column:material_id" json:"materialId"`
	MaterialNo        string     `gorm:"-" json:"materialNo"` // 需 JOIN t_material 填充
	MaterialName      string     `gorm:"-" json:"materialName"`
	WhID              int64      `gorm:"column:warehouse_id" json:"whId"`
	WhName            string     `gorm:"-" json:"whName"` // 需 JOIN t_warehouse 填充
	Quantity          float64    `gorm:"column:quantity;type:decimal(10,2);default:0" json:"quantity"`
	LockedQuantity    float64    `gorm:"column:locked_quantity;type:decimal(10,2);default:0" json:"lockedQuantity"`
	AvailableQuantity float64    `gorm:"column:available_quantity;type:decimal(10,2);default:0" json:"availableQuantity"`
	Spec              string     `gorm:"-" json:"spec"`                    // 需 JOIN t_material 填充
	Specification     string     `gorm:"-" json:"specification,omitempty"` // 兼容 Flutter 页面字段
	WarehouseName     string     `gorm:"-" json:"warehouseName,omitempty"` // 兼容 Flutter 页面字段
	Unit              string     `gorm:"column:unit;size:20" json:"unit"`
	LastInboundTime   *time.Time `gorm:"column:last_inbound_time" json:"lastInboundTime"`
	LastOutboundTime  *time.Time `gorm:"column:last_outbound_time" json:"lastOutboundTime"`
	UpdateTime        time.Time  `gorm:"column:update_time" json:"updateTime"`
}

func (WhInventory) TableName() string { return "t_material_stock" }

// WhStockRecord 出入库流水（对应 Java t_material_stock_log）
// 列表接口不再使用本模型（由单据表 UNION 提供），仅用于写入流水
// 注意：t_material_stock_log 无 material_no/material_name/spec/unit/wh_name 列
// record_type：Go 语义 1=入库 2=出库（写入 change_type）
type WhStockRecord struct {
	ID           int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RecordNo     string    `gorm:"-" json:"recordNo"`
	RecordType   string    `gorm:"column:change_type;size:20;not null" json:"recordType"` // 1=入库, 2=出库
	MaterialID   int64     `gorm:"column:material_id" json:"materialId"`
	MaterialNo   string    `gorm:"-" json:"materialNo"`
	MaterialName string    `gorm:"-" json:"materialName"`
	Spec         string    `gorm:"-" json:"spec"`
	Unit         string    `gorm:"-" json:"unit"`
	WhID         int64     `gorm:"column:warehouse_id" json:"whId"`
	WhName       string    `gorm:"-" json:"whName"`
	Quantity     float64   `gorm:"column:change_qty;type:decimal(10,2)" json:"quantity"`
	SourceType   string    `gorm:"column:ref_type;size:50" json:"sourceType"` // 0手动 1入库单 2出库单 3盘点 4领料 5送货单
	SourceNo     string    `gorm:"column:ref_no;size:64" json:"sourceNo"`
	Operator     string    `gorm:"column:operator_name;size:50" json:"operator"`
	Remark       string    `gorm:"column:remark;size:500" json:"remark"`
	CreateTime   time.Time `gorm:"column:create_time" json:"createTime"`
}

func (WhStockRecord) TableName() string { return "t_material_stock_log" }
