package model

import "time"

// WhInboundOrder 入库单主表（映射 Java t_inbound_order / wechat ocr）
// 状态：0待审核 1审核通过 2已入库 9已取消
// 类型：0采购入库 1退货入库 2调拨入库 3盘盈入库 4手动入库 5OCR入库
type WhInboundOrder struct {
	ID                int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID          int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	InboundNo         string     `gorm:"column:inbound_no;size:64;not null" json:"inboundNo"`     // 格式 IB+yyyyMMdd+4位序号
	InboundType       string     `gorm:"column:inbound_type;size:1;default:0" json:"inboundType"` // 0采购入库 1退货入库 2调拨入库 3盘盈入库 4手动入库 5OCR入库
	WhID              int64      `gorm:"column:warehouse_id;not null" json:"whId"`
	WhName            string     `gorm:"column:warehouse_name;size:100" json:"whName"`
	SupplierID        int64      `gorm:"column:supplier_id" json:"supplierId"`
	SupplierName      string     `gorm:"column:supplier_name;size:200" json:"supplierName"`
	PurchaseOrderID   int64      `gorm:"column:purchase_order_id" json:"purchaseOrderId"`
	PurchaseOrderNo   string     `gorm:"column:purchase_order_no;size:64" json:"purchaseOrderNo"`
	ProductionOrderID int64      `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo string     `gorm:"column:production_order_no;size:64" json:"productionOrderNo"`
	InboundDate       time.Time  `gorm:"column:inbound_date" json:"inboundDate"`
	TotalQuantity     float64    `gorm:"column:total_quantity;type:decimal(18,2);default:0" json:"totalQuantity"`
	TotalVariety      int        `gorm:"column:total_variety;default:0" json:"totalVariety"`
	TotalWeight       float64    `gorm:"column:total_weight;type:decimal(18,4);default:0" json:"totalWeight"` // 总重量(kg)=明细合计
	QualifiedQty      float64    `gorm:"column:qualified_quantity;type:decimal(18,2);default:0" json:"qualifiedQty"`
	UnqualifiedQty    float64    `gorm:"column:unqualified_quantity;type:decimal(18,2);default:0" json:"unqualifiedQty"`
	Status            string     `gorm:"column:status;size:1;default:0" json:"status"`
	KeeperID          int64      `gorm:"column:warehouse_keeper_id" json:"keeperId"`
	KeeperName        string     `gorm:"column:warehouse_keeper_name;size:64" json:"keeperName"`
	InboundTime       *time.Time `gorm:"column:inbound_time" json:"inboundTime"`
	ReviewerID        int64      `gorm:"column:quality_inspector_id" json:"reviewerId"`
	ReviewerName      string     `gorm:"column:quality_inspector_name;size:64" json:"reviewerName"`
	ReviewTime        *time.Time `gorm:"column:quality_check_time" json:"reviewTime"`
	ReviewRemark      string     `gorm:"column:quality_check_remark;size:500" json:"reviewRemark"`
	CancelReason      string     `gorm:"column:cancel_reason;size:500" json:"cancelReason"`
	Remark            string     `gorm:"column:remark;size:500" json:"remark"`
	DelFlag           string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateTime        time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime        *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 非表字段
	DetailList []WhInboundDetail `gorm:"-" json:"detailList,omitempty"`
}

func (WhInboundOrder) TableName() string { return "t_inbound_order" }

// WhInboundDetail 入库单明细（映射 Java t_inbound_order_detail）
type WhInboundDetail struct {
	ID                int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	InboundID         int64   `gorm:"column:inbound_order_id;not null" json:"inboundId"`
	InboundNo         string  `gorm:"-" json:"inboundNo"`
	MaterialID        int64   `gorm:"column:material_id;not null" json:"materialId"`
	MaterialNo        string  `gorm:"-" json:"materialNo"`
	MaterialName      string  `gorm:"column:material_name;size:200" json:"materialName"`
	BomDetailID       int64   `gorm:"column:bom_detail_id" json:"bomDetailId"`            // 构件明细ID(t_bom_detail)，生产入库按构件勾支数时填写；0=非构件明细（PC 代录入按吨旧单）
	ComponentCode     string  `gorm:"column:component_code;size:64" json:"componentCode"` // 构件编号快照
	Spec              string  `gorm:"column:specification;size:100" json:"spec"`
	Unit              string  `gorm:"column:unit;size:20" json:"unit"`
	UnitWeight        float64 `gorm:"column:unit_weight;type:decimal(18,4);default:0" json:"unitWeight"` // 单重(kg)
	Quantity          float64 `gorm:"column:inbound_quantity;type:decimal(18,2);default:0" json:"quantity"`
	TotalWeight       float64 `gorm:"column:total_weight;type:decimal(18,4);default:0" json:"totalWeight"` // 总重(kg)=实收数量×单重
	UnitPrice         float64 `gorm:"column:unit_price;type:decimal(10,2);default:0" json:"unitPrice"`     // 实际单价（供应商发货价）
	Amount            float64 `gorm:"column:amount;type:decimal(15,2);default:0" json:"amount"`            // 金额（合格数量×实际单价）
	BatchNo           string  `gorm:"column:batch_no;size:50" json:"batchNo"`
	StockLocation     string  `gorm:"column:storage_location;size:100" json:"stockLocation"`
	QualityStatus     string  `gorm:"column:quality_status;size:1;default:1" json:"qualityStatus"` // 1合格 2不合格
	QualifiedQty      float64 `gorm:"column:qualified_quantity;type:decimal(18,2);default:0" json:"qualifiedQty"`
	UnqualifiedQty    float64 `gorm:"column:unqualified_quantity;type:decimal(18,2);default:0" json:"unqualifiedQty"`
	UnqualifiedReason string  `gorm:"column:unqualified_reason;size:500" json:"unqualifiedReason"`
	Remark            string  `gorm:"column:remark;size:500" json:"remark"`
}

func (WhInboundDetail) TableName() string { return "t_inbound_order_detail" }
