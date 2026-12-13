package model

import "time"

// =====================================================================
// 采购订单（t_purchase_order）—— 唯一权威定义（Phase 1 第十二组）
//
// 这张表不只 purchase 服务在用：supplier 服务读它给供应商 APP 展示订单列表/详情、
// 提交出货时推进状态并写日志。故上收到 common/model，purchase/supplier 两侧不再各自定义。
//
// 取 purchase 侧为权威（30 个真实列逐列对过 information_schema），在其上补 supplier 需要的部分：
//   - order_type：DB 是真实列（char(1) NOT NULL DEFAULT 1，存量 34 行全值 1），purchase 旧定义
//     漏映射它（靠 DB 默认值），而 supplier 读它且 APP 显示它 → 并集必须含，否则 supplier 编译断。
//   - purchaser_name / purchaser_phone：非表字段（gorm:"-"），由 supplier 侧 JOIN bff_user 填充；
//     purchase 从不填 → omitempty 键缺席，PC 不读。合并进权威只是让两侧共用同一 dump 结构体。
//
// 三个必须知道的坑（防回归闸在 purchase_order_test.go）：
//  1. purchase_request_id / reviewer_id 有 NULL 行（实测分别 7/8 行 NULL）→ 必须 *int64。
//     supplier 旧定义用非指针 int64，会把"未设置"读成 0 再写回覆盖真实 NULL，采 purchase 的指针。
//  2. create_time / update_time 实测 0 行 NULL → 采非指针 time.Time 安全（依赖写入方显式赋值）。
//  3. DetailList / Logs 用 gorm:"-"：purchase 的 GetOrder 与 supplier 的 PurchaseDetail 都手工
//     Find 明细/日志后赋值，没有任何 Preload 依赖自动装载 → 关联 tag 只是历史包袱，改 "-" 零行为变化。
//
// 合并是**纯增量**：相对 purchase 旧定义只加 orderType（+ 可选 purchaser*），相对 supplier 旧定义
// 明细多 createTime/updateTime。两侧客户端（PC TS interface、供应商 Flutter 手写 Map）都宽松解码，
// 无键被删/改名 → 无需客户端投影。
// =====================================================================

type PurchaseOrder struct {
	ID                   int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID             int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	OrderNo              string     `gorm:"column:order_no;size:50;not null" json:"orderNo"`
	OrderType            string     `gorm:"column:order_type;size:1;default:1" json:"orderType"` // 1正常采购 2紧急采购 3补充采购
	PurchaseRequestID    *int64     `gorm:"column:purchase_request_id" json:"purchaseRequestId"`
	SupplierID           int64      `gorm:"column:supplier_id;not null" json:"supplierId"`
	SupplierName         string     `gorm:"column:supplier_name;size:255" json:"supplierName"`
	OrderDate            *time.Time `gorm:"column:order_date;type:date" json:"orderDate"`
	ExpectedDeliveryDate *time.Time `gorm:"column:expected_delivery_date;type:date" json:"expectedDeliveryDate"`
	ActualDeliveryDate   *time.Time `gorm:"column:actual_delivery_date;type:date" json:"actualDeliveryDate"`
	TotalAmount          float64    `gorm:"column:total_amount;type:decimal(15,2);default:0" json:"totalAmount"`
	PaymentMethod        string     `gorm:"column:payment_method;size:50" json:"paymentMethod"`
	PaymentTerms         string     `gorm:"column:payment_terms;size:200" json:"paymentTerms"`
	DeliveryAddress      string     `gorm:"column:delivery_address;size:500" json:"deliveryAddress"`
	ContactPerson        string     `gorm:"column:contact_person;size:100" json:"contactPerson"`
	ContactPhone         string     `gorm:"column:contact_phone;size:20" json:"contactPhone"`
	Status               string     `gorm:"column:status;size:1;default:0" json:"status"` // 0=待审核,1=已审核,2=已驳回,3=执行中,4=部分到货,5=全部到货,6=已完成,9=已取消
	ReviewerID           *int64     `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName         string     `gorm:"column:reviewer_name;size:64" json:"reviewerName"`
	ReviewTime           *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark         string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	CancelReason         string     `gorm:"column:cancel_reason;size:500" json:"cancelReason"`
	CancelBy             string     `gorm:"column:cancel_by;size:64" json:"cancelBy"`
	CancelTime           *time.Time `gorm:"column:cancel_time" json:"cancelTime"`
	AttachmentUrls       string     `gorm:"column:attachment_urls;size:2000" json:"attachmentUrls"`
	DelFlag              string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateBy             string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime           time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy             string     `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime           time.Time  `gorm:"column:update_time" json:"updateTime"`
	Remark               string     `gorm:"column:remark;size:500" json:"remark"`

	// 非表字段：两侧都手工装载/填充，不经 GORM 关联自动加载
	DetailList []PurchaseOrderItem `gorm:"-" json:"detailList,omitempty"`
	Logs       []PurchaseOrderLog  `gorm:"-" json:"logs,omitempty"`
	// 采购员信息（supplier 侧 JOIN bff_user 填充，purchase 侧不填 → omitempty 缺席）
	PurchaserName  string `gorm:"-" json:"purchaserName,omitempty"`
	PurchaserPhone string `gorm:"-" json:"purchaserPhone,omitempty"`
	// 待发数量合计（supplier 侧列表按明细聚合填充；非表字段）
	// 状态为待收货(3)/部分到货(4)时仍需判断是否还有待发数量，避免已全部发完还显示「去发货」
	PendingQuantity float64 `gorm:"-" json:"pendingQuantity,omitempty"`
}

func (PurchaseOrder) TableName() string { return "t_purchase_order" }
