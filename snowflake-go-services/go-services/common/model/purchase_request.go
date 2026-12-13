package model

import "time"

// =====================================================================
// 采购申请单 + 明细（t_purchase_request / t_purchase_request_detail）—— 唯一权威定义（Phase 1 第十三组）
//
// t_purchase_request 不只 purchase 服务在用：production 服务在 BOM 缺料生成采购申请
// （bom_stock.go）与提料单一键转采购（requisition.go）时也 **写** 这张主表（明细走裸表 map，
// 不引用结构体）。故按 Phase 1 规则把主表结构体上收 common/model。
//
// 权威取 purchase 侧定义（逐列对过 information_schema：t_purchase_request 恰好 35 列，本结构体
// 35 个真实列字段 + DetailList 关联 = 36，一一对应）。production 旧的 25 字段定义是其子集，
// 且把 bom_id/production_order_id/warehouse_id/applicant_id/reviewer_id 这 5 个 **可空** bigint
// 写成非指针 int64（实测 DB 三列都 nullable，存量里同时有 NULL 与 0 —— 正是两份定义造成的）；
// 统一为 *int64 才如实表达"未设置=NULL"三态。
//
// DetailList 引用 PurchaseRequestItem，故明细类型一并进 common（否则 common 反向依赖 purchase 包）。
// 明细结构体只有 purchase 引用（production 写明细走裸表），移动它不消解冲突，纯属结构需要。
//
// 合并是**纯增量/值保持**：purchase 响应契约不变（权威=purchase 原定义逐字节搬运）；production
// 从不整结构体 dump PurchaseRequest（只读少数字段 + 构造 gin.H），无客户端契约影响。其写入字面量
// 里显式赋值的 5 列改为取地址（&x）保持原值；bom_stock 流不显式设的 warehouse_id/reviewer_id
// 由"非指针插 0"变为"指针 nil 省略列→DB 默认 NULL"，与 purchase 创建行为一致，是修正而非回归。
// =====================================================================

// PurchaseRequest 采购申请单（t_purchase_request）
type PurchaseRequest struct {
	ID                   int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID             int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	RequestNo            string     `gorm:"column:request_no;size:50;not null" json:"requestNo"`
	BomID                *int64     `gorm:"column:bom_id" json:"bomId"`
	BomNo                string     `gorm:"column:bom_no;size:50" json:"bomNo"`
	ProductionOrderID    *int64     `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo    string     `gorm:"column:production_order_no;size:50" json:"productionOrderNo"`
	WarehouseID          *int64     `gorm:"column:warehouse_id" json:"warehouseId"`
	RequestType          string     `gorm:"column:request_type;size:1;default:1" json:"requestType"`
	ApplicantID          *int64     `gorm:"column:applicant_id" json:"applicantId"`
	ApplicantName        string     `gorm:"column:applicant_name;size:50" json:"applicantName"`
	ApplicationDate      *time.Time `gorm:"column:application_date" json:"applicationDate"`
	Department           string     `gorm:"column:department;size:100" json:"department"`
	Priority             string     `gorm:"column:priority;size:1;default:2" json:"priority"` // 0=一般,1=紧急,2=重要
	RequiredDate         *time.Time `gorm:"column:required_date;type:date" json:"requiredDate"`
	TotalItems           int        `gorm:"column:total_items;default:0" json:"totalItems"`
	TotalQuantity        float64    `gorm:"column:total_quantity;type:decimal(10,2);default:0" json:"totalQuantity"`
	EstimatedAmount      float64    `gorm:"column:estimated_amount;type:decimal(10,2);default:0" json:"estimatedAmount"`
	Status               string     `gorm:"column:status;size:1;default:0" json:"status"` // 0=待审核,1=已审核,2=已驳回,3=已转单
	ReviewerID           *int64     `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName         string     `gorm:"column:reviewer_name;size:50" json:"reviewerName"`
	ReviewTime           *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark         string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	BuyerID              *int64     `gorm:"column:buyer_id" json:"buyerId"`
	BuyerName            string     `gorm:"column:buyer_name;size:50" json:"buyerName"`
	PurchaseContact      string     `gorm:"column:purchase_contact;size:50" json:"purchaseContact"`
	PurchaseContactPhone string     `gorm:"column:purchase_contact_phone;size:20" json:"purchaseContactPhone"`
	PurchaseStartTime    *time.Time `gorm:"column:purchase_start_time" json:"purchaseStartTime"`
	PurchaseCompleteTime *time.Time `gorm:"column:purchase_complete_time" json:"purchaseCompleteTime"`
	Remark               string     `gorm:"column:remark;size:500" json:"remark"`
	CreateBy             string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime           time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy             string     `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime           time.Time  `gorm:"column:update_time" json:"updateTime"`
	DelFlag              string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`

	DetailList []PurchaseRequestItem `gorm:"foreignKey:RequestID" json:"detailList,omitempty"`
}

func (PurchaseRequest) TableName() string { return "t_purchase_request" }

// PurchaseRequestItem 采购申请明细（t_purchase_request_detail）
type PurchaseRequestItem struct {
	ID                int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RequestID         int64   `gorm:"column:request_id;not null" json:"requestId"`
	RequestNo         string  `gorm:"column:request_no;size:50" json:"requestNo"`
	MaterialID        *int64  `gorm:"column:material_id" json:"materialId"`
	MaterialCode      string  `gorm:"column:material_code;size:100" json:"materialCode"`
	MaterialName      string  `gorm:"column:material_name;size:200;not null" json:"materialName"`
	Specification     string  `gorm:"column:specification;size:255" json:"specification"`
	Length            string  `gorm:"column:length;size:100" json:"length"`
	MaterialType      string  `gorm:"column:material_type;size:100" json:"materialType"`
	UnitWeight        float64 `gorm:"column:unit_weight;type:decimal(18,4)" json:"unitWeight"` // 单重(kg)
	Unit              string  `gorm:"column:unit;size:20" json:"unit"`
	RequiredQuantity  float64 `gorm:"column:required_quantity;type:decimal(10,2);not null" json:"requiredQuantity"`
	CurrentStock      float64 `gorm:"column:current_stock;type:decimal(10,2);default:0" json:"currentStock"`
	ShortageQuantity  float64 `gorm:"column:shortage_quantity;type:decimal(10,2);default:0" json:"shortageQuantity"`
	TotalWeight       float64 `gorm:"column:total_weight;type:decimal(18,4)" json:"totalWeight"` // 总重(kg)
	EstimatedPrice    float64 `gorm:"column:estimated_price;type:decimal(10,2)" json:"estimatedPrice"`
	EstimatedAmount   float64 `gorm:"column:estimated_amount;type:decimal(10,2)" json:"estimatedAmount"`
	SuggestedSupplier string  `gorm:"column:suggested_supplier;size:200" json:"suggestedSupplier"`
	PurchaseQuantity  float64 `gorm:"column:purchase_quantity;type:decimal(10,2)" json:"purchaseQuantity"`
	ActualPrice       float64 `gorm:"column:actual_price;type:decimal(10,2)" json:"actualPrice"`
	ActualAmount      float64 `gorm:"column:actual_amount;type:decimal(10,2)" json:"actualAmount"`
	ReceivedQuantity  float64 `gorm:"column:received_quantity;type:decimal(10,2);default:0" json:"receivedQuantity"`
	Status            string  `gorm:"column:status;size:1;default:0" json:"status"`
	Remark            string  `gorm:"column:remark;size:500" json:"remark"`
	SortOrder         int     `gorm:"column:sort_order;default:0" json:"sortOrder"`
}

func (PurchaseRequestItem) TableName() string { return "t_purchase_request_detail" }
