package model

import (
	"time"

	cmnmodel "github.com/snowflake/erp/common/model"
)

// ProductionOrder 生产订单（t_production_order）
// 状态：0待传BOM清单 1设计中 2待审核 3已审核 4生产中 5已完成 9已取消
type ProductionOrder struct {
	ID                    int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID              int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	OrderNo               string     `gorm:"column:order_no;size:50" json:"orderNo"`
	ContractID            int64      `gorm:"column:contract_id" json:"contractId"`
	ContractNo            string     `gorm:"column:contract_no;size:50" json:"contractNo"`
	IntentID              int64      `gorm:"column:intent_id" json:"intentId"`
	BizFlowID             string     `gorm:"column:biz_flow_id;size:64" json:"bizFlowId"`
	CustomerName          string     `gorm:"column:customer_name;size:100" json:"customerName"`
	ProductName           string     `gorm:"column:product_name;size:200" json:"productName"`
	ProductSpec           string     `gorm:"column:product_spec;size:500" json:"productSpec"`
	ProductQuantity       float64    `gorm:"column:product_quantity" json:"productQuantity"`
	Unit                  string     `gorm:"column:unit;size:20" json:"unit"`
	PlanStartDate         *time.Time `gorm:"column:plan_start_date" json:"planStartDate"`
	PlanEndDate           *time.Time `gorm:"column:plan_end_date" json:"planEndDate"`
	DeliveryDate          *time.Time `gorm:"column:delivery_date" json:"deliveryDate"`
	ActualStartDate       *time.Time `gorm:"column:actual_start_date" json:"actualStartDate"`
	ActualEndDate         *time.Time `gorm:"column:actual_end_date" json:"actualEndDate"`
	CompletionRate        float64    `gorm:"column:completion_rate;default:0" json:"completionRate"`
	CompletedQuantity     float64    `gorm:"column:completed_quantity;default:0" json:"completedQuantity"`
	TechnicianID          int64      `gorm:"column:technician_id" json:"technicianId"`
	TechnicianName        string     `gorm:"column:technician_name;size:50" json:"technicianName"`
	ProductionManagerID   int64      `gorm:"column:production_manager_id" json:"productionManagerId"`
	ProductionManagerName string     `gorm:"column:production_manager_name;size:50" json:"productionManagerName"`
	Status                string     `gorm:"column:status;size:1;default:0" json:"status"`
	ReviewerID            int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName          string     `gorm:"column:reviewer_name;size:50" json:"reviewerName"`
	ReviewTime            *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark          string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	DrawingCount          int        `gorm:"column:drawing_count;default:0" json:"drawingCount"`
	HasBom                string     `gorm:"column:has_bom;size:1;default:0" json:"hasBom"`
	Remark                string     `gorm:"column:remark;size:500" json:"remark"`
	CreateBy              string     `gorm:"column:create_by;size:50" json:"createBy"`
	CreateTime            time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy              string     `gorm:"column:update_by;size:50" json:"updateBy"`
	UpdateTime            time.Time  `gorm:"column:update_time" json:"updateTime"`
	DelFlag               string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	// 展示用中文名（非表字段）：账号/ID 映射 bff_user.nick_name，避免前端直接露出 hc_admin
	CreateByName                 string `gorm:"-" json:"createByName"`
	ReviewerDisplayName          string `gorm:"-" json:"reviewerDisplayName"`
	TechnicianDisplayName        string `gorm:"-" json:"technicianDisplayName"`
	ProductionManagerDisplayName string `gorm:"-" json:"productionManagerDisplayName"`
	// 关联合同金额（非表字段）：详情接口按 contract_id 补齐，供 BOM 清单展示总金额
	ContractAmount float64 `gorm:"-" json:"contractAmount"`
	// BOM 清单总金额（非表字段）：取生效份 t_bom_list.total_amount，与 BOM 清单页「金额」列同口径
	BomTotalAmount float64 `gorm:"-" json:"bomTotalAmount"`
}

func (ProductionOrder) TableName() string { return "t_production_order" }

// ProductionOrderStatusLog 生产订单状态流转日志（t_production_order_status_log）
type ProductionOrderStatusLog struct {
	ID                int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	ProductionOrderID int64     `gorm:"column:production_order_id" json:"productionOrderId"`
	OrderNo           string    `gorm:"column:order_no;size:50" json:"orderNo"`
	OldStatus         string    `gorm:"column:old_status;size:10" json:"oldStatus"`
	NewStatus         string    `gorm:"column:new_status;size:10" json:"newStatus"`
	OperatorID        int64     `gorm:"column:operator_id" json:"operatorId"`
	OperatorName      string    `gorm:"column:operator_name;size:64" json:"operatorName"`
	OperationTime     time.Time `gorm:"column:operation_time" json:"operationTime"`
	OperationRemark   string    `gorm:"column:operation_remark;size:500" json:"operationRemark"`
}

func (ProductionOrderStatusLog) TableName() string { return "t_production_order_status_log" }

// BomList BOM物料清单（t_bom_list）
// 状态：0草稿 1待审核 2已审核 3已驳回
type BomList struct {
	ID                int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID          int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	BomNo             string     `gorm:"column:bom_no;size:50" json:"bomNo"`
	ProductionOrderID int64      `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo string     `gorm:"column:production_order_no;size:50" json:"productionOrderNo"`
	TechnicianID      int64      `gorm:"column:technician_id" json:"technicianId"`
	TechnicianName    string     `gorm:"column:technician_name;size:50" json:"technicianName"`
	DrawingNo         string     `gorm:"column:drawing_no;size:50" json:"drawingNo"`
	ProjectName       string     `gorm:"column:project_name;size:200" json:"projectName"`
	SourceFiles       string     `gorm:"column:source_files;size:500" json:"sourceFiles"`
	DrawingURL        string     `gorm:"column:drawing_url;size:500" json:"drawingUrl"`
	TemplateID        int64      `gorm:"column:template_id" json:"templateId"`
	TemplateName      string     `gorm:"column:template_name;size:100" json:"templateName"`
	CopiedFromID      int64      `gorm:"column:copied_from_id" json:"copiedFromId"`
	TotalItems        int        `gorm:"column:total_items" json:"totalItems"`
	TotalAmount       float64    `gorm:"column:total_amount" json:"totalAmount"`
	Status            string     `gorm:"column:status;size:1;default:0" json:"status"`
	ReviewerID        int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName      string     `gorm:"column:reviewer_name;size:50" json:"reviewerName"`
	ReviewTime        *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark      string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	Remark            string     `gorm:"column:remark;size:500" json:"remark"`
	CreateBy          string     `gorm:"column:create_by;size:50" json:"createBy"`
	CreateTime        time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy          string     `gorm:"column:update_by;size:50" json:"updateBy"`
	UpdateTime        time.Time  `gorm:"column:update_time" json:"updateTime"`
	DelFlag           string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	// 明细（非表字段，查询时填充）
	Details []BomDetail `gorm:"-" json:"details,omitempty"`
	// 是否已发起采购申请（非表字段，查询时填充）
	HasPurchaseRequest bool `gorm:"-" json:"hasPurchaseRequest"`
	// 同一生产订单下的 BOM 份数（非表字段，列表查询时填充）：>1 即重复导入脏数据信号
	BomCountInOrder int `gorm:"-" json:"bomCountInOrder"`
	// 是否为该订单的生效份（非表字段，列表查询时填充）：需求侧口径只认这一份
	IsEffective bool `gorm:"-" json:"isEffective"`
	// 构件理论总重（非表字段，列表/详情查询时由 t_bom_detail 聚合，单位 kg）
	TotalWeight float64 `gorm:"-" json:"totalWeight"`
	// 技术员中文名（非表字段，按 technician_id/账号映射 bff_user.nick_name）
	TechnicianDisplayName string `gorm:"-" json:"technicianDisplayName"`
	// 生产订单名称（非表字段，列表查询时取 t_production_order.product_name）
	ProductionOrderName string `gorm:"-" json:"productionOrderName"`
}

func (BomList) TableName() string { return "t_bom_list" }

// BomComponentMaterial BOM构件-原料关联（t_bom_component_material）
type BomComponentMaterial struct {
	ID            int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	BomID         int64     `gorm:"column:bom_id" json:"bomId"`
	ComponentID   int64     `gorm:"column:component_id" json:"componentId"`
	ComponentCode string    `gorm:"column:component_code;size:64" json:"componentCode"`
	MaterialID    int64     `gorm:"column:material_id" json:"materialId"`
	MaterialCode  string    `gorm:"column:material_code;size:64" json:"materialCode"`
	Specification string    `gorm:"column:specification;size:100" json:"specification"`
	MaterialType  string    `gorm:"column:material_type;size:64" json:"materialType"`
	Unit          string    `gorm:"column:unit;size:20" json:"unit"`
	Quantity      float64   `gorm:"column:quantity" json:"quantity"`
	CreateTime    time.Time `gorm:"column:create_time" json:"createTime"`
}

func (BomComponentMaterial) TableName() string { return "t_bom_component_material" }

// BomDetail BOM构件/明细（t_bom_detail）
type BomDetail struct {
	ID                  int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	BomID               int64      `gorm:"column:bom_id" json:"bomId"`
	DetailType          string     `gorm:"column:detail_type;size:1" json:"detailType"` // 1=构件 2=原料（空=旧数据物料级）
	MaterialCode        string     `gorm:"column:material_code;size:64" json:"materialCode"`
	ProductID           int64      `gorm:"column:product_id" json:"productId"`
	ProductName         string     `gorm:"column:product_name;size:200" json:"productName"`
	Specification       string     `gorm:"column:specification;size:100" json:"specification"`
	MaterialType        string     `gorm:"column:material_type;size:64" json:"materialType"`
	Length              string     `gorm:"column:length;size:64" json:"length"`
	Unit                string     `gorm:"column:unit;size:20" json:"unit"`
	Category            string     `gorm:"column:category;size:50" json:"category"`
	RequiredQuantity    float64    `gorm:"column:required_quantity" json:"requiredQuantity"`
	SafetyStock         float64    `gorm:"column:safety_stock" json:"safetyStock"`
	EstimatedPrice      float64    `gorm:"column:estimated_price" json:"estimatedPrice"`
	EstimatedAmount     float64    `gorm:"column:estimated_amount" json:"estimatedAmount"`
	CurrentStock        float64    `gorm:"column:current_stock" json:"currentStock"`
	StockSufficient     string     `gorm:"column:stock_sufficient;size:1" json:"stockSufficient"`
	ConstructionStatus  string     `gorm:"column:construction_status;size:32" json:"constructionStatus"`
	QrCode              string     `gorm:"column:qr_code;size:128" json:"qrCode"`
	CurrentOperatorID   int64      `gorm:"column:current_operator_id" json:"currentOperatorId"`
	CurrentOperatorName string     `gorm:"column:current_operator_name;size:64" json:"currentOperatorName"`
	LastProgressTime    *time.Time `gorm:"column:last_progress_time" json:"lastProgressTime"`
	ReworkCount         int        `gorm:"column:rework_count;default:0" json:"reworkCount"`
	IsCritical          string     `gorm:"column:is_critical;size:1" json:"isCritical"`
	Priority            int        `gorm:"column:priority" json:"priority"`
	UsageNote           string     `gorm:"column:usage_note;size:200" json:"usageNote"`
	Remark              string     `gorm:"column:remark;size:500" json:"remark"`
	SortOrder           int        `gorm:"column:sort_order" json:"sortOrder"`
	UnitWeight          float64    `gorm:"column:unit_weight" json:"unitWeight"`
	TotalWeight         float64    `gorm:"column:total_weight" json:"totalWeight"`

	// 非表字段：生产入库支数账。设计为「明细即账」——不在 t_bom_detail 落冗余列，
	// 而是从 t_inbound_order_detail 按 bom_detail_id 实时聚合（与发货侧 shippedQtyForComponent 同范式），
	// 免维护一致性，且入库单被驳回后额度自动释放。由 Components 接口填充供生产端入库页使用。
	InboundQuantity   float64 `gorm:"-" json:"inboundQuantity"`   // 已确认入库支数（入库单 status=2），驱动构件置位与订单进度
	ReservedQuantity  float64 `gorm:"-" json:"reservedQuantity"`  // 已占用支数（含待审核/待确认），提交前防重复超入
	RemainingQuantity float64 `gorm:"-" json:"remainingQuantity"` // 可入库剩余支数 = required_quantity - reserved_quantity
}

func (BomDetail) TableName() string { return "t_bom_detail" }

// BomDetailProgress 构件流转历史（t_bom_detail_progress）
type BomDetailProgress struct {
	ID           int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	BomDetailID  int64     `gorm:"column:bom_detail_id" json:"bomDetailId"`
	FromStatus   string    `gorm:"column:from_status;size:32" json:"fromStatus"`
	ToStatus     string    `gorm:"column:to_status;size:32" json:"toStatus"`
	OperatorID   int64     `gorm:"column:operator_id" json:"operatorId"`
	OperatorName string    `gorm:"column:operator_name;size:64" json:"operatorName"`
	OperateTime  time.Time `gorm:"column:operate_time" json:"operateTime"`
	Remark       string    `gorm:"column:remark;size:255" json:"remark"`
}

func (BomDetailProgress) TableName() string { return "t_bom_detail_progress" }

// PurchaseRequest 是 t_purchase_request 权威定义的别名（Phase 1 第十三组）。
//
// 权威本体在 `common/model/purchase_request.go`：本包与 purchase 包曾各自定义同名字段集（本包 25
// 字段是子集，且把 5 个可空 bigint 写成非指针 int64），现统一。本包只读少数字段 + 写入构造，从不
// dump 整个结构体到响应；写入字面量里 bom_id/production_order_id/warehouse_id/applicant_id 现为
// *int64，赋值需取地址（见 bom_stock.go / requisition.go）。别名不能在本包再定义方法。
type PurchaseRequest = cmnmodel.PurchaseRequest

// OutboundOrder 是 t_outbound_order 权威定义的别名（Phase 1 第十四组）。
//
// 权威本体在 `common/model/outbound_order.go`（warehouse 逐字搬运）。本包只在 RelatedOutbounds 里
// **只读**主表（无写入字面量），旧的 6 字段是本权威的**同名子集**（id/outboundNo/productionOrderId/
// productionOrderNo/status/createTime 六个 json 键名与列映射完全一致），改别名后 related-outbounds
// 响应变为纯增量（该接口当前无客户端消费，生产 APP 入口是「功能开发中」桩）。别名不能在本包再定义方法。
type OutboundOrder = cmnmodel.OutboundOrder
