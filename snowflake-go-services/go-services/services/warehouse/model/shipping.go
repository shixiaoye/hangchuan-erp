package model

import "time"

// WhShippingOrder 发货单主表（映射 t_shipping_order）
// 状态：0待发货 1已发货 9已取消
// 说明：一张发货单 = 一辆车，按构件登记发货数量，与出库单(t_outbound_order)并行。
type WhShippingOrder struct {
	ID                 int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID           int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	ShippingNo         string     `gorm:"column:shipping_no;size:64;not null" json:"shippingNo"` // 格式 SH+yyyyMMdd+4位序号
	ProductionOrderID  int64      `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo  string     `gorm:"column:production_order_no;size:64" json:"productionOrderNo"`
	ContractID         int64      `gorm:"column:contract_id" json:"contractId"`
	ContractNo         string     `gorm:"column:contract_no;size:50" json:"contractNo"`
	ProjectName        string     `gorm:"column:project_name;size:200" json:"projectName"`
	ProductName        string     `gorm:"column:product_name;size:200" json:"productName"`
	CustomerName       string     `gorm:"column:customer_name;size:100" json:"customerName"`
	DeliveryAddress    string     `gorm:"column:delivery_address;size:300" json:"deliveryAddress"`
	WarehouseID        int64      `gorm:"column:warehouse_id" json:"warehouseId"`
	WarehouseName      string     `gorm:"column:warehouse_name;size:100" json:"warehouseName"`
	LicensePlate       string     `gorm:"column:license_plate;size:20" json:"licensePlate"` // 车牌号
	DriverName         string     `gorm:"column:driver_name;size:50" json:"driverName"`     // 司机姓名
	DriverPhone        string     `gorm:"column:driver_phone;size:20" json:"driverPhone"`   // 司机电话
	DeliveryDate       *time.Time `gorm:"column:delivery_date;type:date" json:"deliveryDate"`
	TotalQuantity      float64    `gorm:"column:total_quantity;type:decimal(18,2);default:0" json:"totalQuantity"`
	TotalVariety       int        `gorm:"column:total_variety;default:0" json:"totalVariety"`
	TotalWeightTon     float64    `gorm:"column:total_weight_ton;type:decimal(18,4);default:0" json:"totalWeightTon"` // 总预估重量(吨)
	Status             string     `gorm:"column:status;size:1;default:0" json:"status"`
	OutboundPersonID   int64      `gorm:"column:outbound_person_id" json:"outboundPersonId"`
	OutboundPersonName string     `gorm:"column:outbound_person_name;size:64" json:"outboundPersonName"`
	OutboundTime       *time.Time `gorm:"column:outbound_time" json:"outboundTime"`
	Remark             string     `gorm:"column:remark;size:500" json:"remark"`
	DelFlag            string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateBy           string     `gorm:"column:create_by;size:50" json:"createBy"`
	CreateTime         time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime         *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 非表字段
	DetailList []WhShippingDetail `gorm:"-" json:"detailList,omitempty"`
}

func (WhShippingOrder) TableName() string { return "t_shipping_order" }

// WhShippingDetail 发货单明细（映射 t_shipping_order_detail）
type WhShippingDetail struct {
	ID              int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	ShippingOrderID int64   `gorm:"column:shipping_order_id;not null" json:"shippingOrderId"`
	ShippingNo      string  `gorm:"column:shipping_no;size:64" json:"shippingNo"`
	BomDetailID     int64   `gorm:"column:bom_detail_id" json:"bomDetailId"` // 构件明细ID(t_bom_detail)
	ComponentCode   string  `gorm:"column:component_code;size:64" json:"componentCode"`
	MaterialID      int64   `gorm:"column:material_id" json:"materialId"`
	MaterialName    string  `gorm:"column:material_name;size:200" json:"materialName"`
	Spec            string  `gorm:"column:spec;size:100" json:"spec"`
	Unit            string  `gorm:"column:unit;size:20" json:"unit"`
	UnitWeight      float64 `gorm:"column:unit_weight;type:decimal(10,4)" json:"unitWeight"` // 单重(kg)
	ShipQty         float64 `gorm:"column:ship_qty;type:decimal(18,2);default:0" json:"shipQty"`
	WeightTon       float64 `gorm:"column:weight_ton;type:decimal(18,4);default:0" json:"weightTon"` // 预估重量(吨)
	Remark          string  `gorm:"column:remark;size:500" json:"remark"`
}

func (WhShippingDetail) TableName() string { return "t_shipping_order_detail" }
