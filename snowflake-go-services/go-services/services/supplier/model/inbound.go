package model

import "time"

// InboundReceipt 入库单（对应 Java inbound_receipt，注意表名无 t_ 前缀）
type InboundReceipt struct {
	ID                  int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	ReceiptNo           string     `gorm:"column:receipt_no;size:50" json:"receiptNo"` // 格式 RK+yyyyMMdd+4位序号
	WarehouseID         int64      `gorm:"column:warehouse_id" json:"warehouseId"`
	WarehouseName       string     `gorm:"column:warehouse_name;size:100" json:"warehouseName"`
	SupplierID          int64      `gorm:"column:supplier_id" json:"supplierId"`
	SupplierName        string     `gorm:"column:supplier_name;size:100" json:"supplierName"`
	CompanyName         string     `gorm:"column:company_name;size:100" json:"companyName"` // 已废弃，兼容保留
	TicketNumber        string     `gorm:"column:ticket_number;size:50" json:"ticketNumber"`
	ReceiptDate         *time.Time `gorm:"column:receipt_date;type:date" json:"receiptDate"`
	LicensePlate        string     `gorm:"column:license_plate;size:20" json:"licensePlate"`
	Signatory           string     `gorm:"column:signatory;size:50" json:"signatory"`
	TotalAmount         float64    `gorm:"column:total_amount;type:decimal(18,2);default:0" json:"totalAmount"`
	Phone               string     `gorm:"column:phone;size:20" json:"phone"`
	DriverPhone         string     `gorm:"column:driver_phone;size:20" json:"driverPhone"`
	ShippingFee         float64    `gorm:"column:shipping_fee;type:decimal(18,2);default:0" json:"shippingFee"`
	TaxIncluded         int        `gorm:"column:tax_included" json:"taxIncluded"` // 0不含税 1含税
	PaymentMethod       string     `gorm:"column:payment_method;size:50" json:"paymentMethod"`
	ImageURL            string     `gorm:"column:image_url;size:500" json:"imageUrl"`
	Status              string     `gorm:"column:status;size:1;default:0" json:"status"` // 0待审核 1审核通过 2审核驳回 9已取消
	ReviewerID          int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName        string     `gorm:"column:reviewer_name;size:50" json:"reviewerName"`
	ReviewTime          *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark        string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	WarehouseKeeperID   int64      `gorm:"column:warehouse_keeper_id" json:"warehouseKeeperId"`
	WarehouseKeeperName string     `gorm:"column:warehouse_keeper_name;size:50" json:"warehouseKeeperName"`
	InboundTime         *time.Time `gorm:"column:inbound_time" json:"inboundTime"`
	CancelReason        string     `gorm:"column:cancel_reason;size:500" json:"cancelReason"`
	CancelBy            string     `gorm:"column:cancel_by;size:64" json:"cancelBy"`
	CancelTime          *time.Time `gorm:"column:cancel_time" json:"cancelTime"`
	DelFlag             string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	PurchaseOrderID     int64      `gorm:"column:purchase_order_id" json:"purchaseOrderId"`
	PurchaseOrderNo     string     `gorm:"column:purchase_order_no;size:50" json:"purchaseOrderNo"`
	ProductCount        int        `gorm:"column:product_count" json:"productCount"`
	CreateBy            string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime          time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy            string     `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime          *time.Time `gorm:"column:update_time" json:"updateTime"`
	Remark              string     `gorm:"column:remark;size:500" json:"remark"`

	// 非表字段
	DetailList []InboundReceiptDetail `gorm:"-" json:"detailList,omitempty"`
}

func (InboundReceipt) TableName() string { return "inbound_receipt" }

// InboundReceiptDetail 入库单明细（对应 Java inbound_receipt_detail）
type InboundReceiptDetail struct {
	ID              int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	ReceiptID       int64   `gorm:"column:receipt_id" json:"receiptId"`
	ProductID       int64   `gorm:"column:product_id" json:"productId"`
	MaterialID      int64   `gorm:"column:material_id" json:"materialId"`
	ProductName     string  `gorm:"column:product_name;size:100" json:"productName"`
	Specification   string  `gorm:"column:specification;size:200" json:"specification"`
	Length          string  `gorm:"column:length;size:100" json:"length"`
	Material        string  `gorm:"column:material;size:100" json:"material"`
	Quantity        float64 `gorm:"column:quantity;type:decimal(18,4);default:0" json:"quantity"`
	Unit            string  `gorm:"column:unit;size:20" json:"unit"`
	UnitPrice       float64 `gorm:"column:unit_price;type:decimal(18,2);default:0" json:"unitPrice"`
	Amount          float64 `gorm:"column:amount;type:decimal(18,2);default:0" json:"amount"`
	BatchNo         string  `gorm:"column:batch_no;size:50" json:"batchNo"`
	StorageLocation string  `gorm:"column:storage_location;size:100" json:"storageLocation"`
	Remark          string  `gorm:"column:remark;size:500" json:"remark"`
}

func (InboundReceiptDetail) TableName() string { return "inbound_receipt_detail" }
