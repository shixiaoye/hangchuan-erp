package model

import "time"

// WhRequisition 领料单主表（映射 Java t_material_requisition）
// 状态：0待审核 1已审核 2已驳回 3已领料 4已完成 9已取消
type WhRequisition struct {
	ID                int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID          int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	RequisitionNo     string     `gorm:"column:requisition_no;size:64;not null" json:"requisitionNo"` // 格式 RQ+yyyyMMdd+4位序号
	WhID              int64      `gorm:"column:warehouse_id" json:"whId"`
	WhName            string     `gorm:"column:warehouse_name;size:100" json:"whName"`
	ProductionOrderID int64      `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo string     `gorm:"column:production_order_no;size:64" json:"productionOrderNo"`
	ApplicantID       int64      `gorm:"column:applicant_id" json:"applicantId"`
	ApplicantName     string     `gorm:"column:applicant_name;size:64" json:"applicantName"`
	Status            string     `gorm:"column:status;size:1;default:0" json:"status"`
	TotalQuantity     float64    `gorm:"column:total_quantity;type:decimal(18,2);default:0" json:"totalQuantity"`
	TotalVariety      int        `gorm:"column:total_items;default:0" json:"totalVariety"`
	ReviewerID        int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName      string     `gorm:"column:reviewer_name;size:64" json:"reviewerName"`
	ReviewTime        *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark      string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	PickPersonID      int64      `gorm:"column:picker_id" json:"pickPersonId"`
	PickPersonName    string     `gorm:"column:picker_name;size:64" json:"pickPersonName"`
	PickTime          *time.Time `gorm:"column:pick_time" json:"pickTime"`
	CompleteTime      *time.Time `gorm:"column:actual_requisition_date" json:"completeTime"`
	CancelReason      string     `gorm:"-" json:"cancelReason"`
	Remark            string     `gorm:"column:remark;size:500" json:"remark"`
	DelFlag           string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateTime        time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime        *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 非表字段
	DetailList []WhRequisitionDetail `gorm:"-" json:"detailList,omitempty"`
}

func (WhRequisition) TableName() string { return "t_material_requisition" }

// WhRequisitionDetail 领料单明细（映射 Java t_material_requisition_detail）
type WhRequisitionDetail struct {
	ID              int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RequisitionID   int64   `gorm:"column:requisition_id;not null" json:"requisitionId"`
	RequisitionNo   string  `gorm:"-" json:"requisitionNo"`
	MaterialID      int64   `gorm:"column:material_id" json:"materialId"`
	MaterialNo      string  `gorm:"-" json:"materialNo"`
	MaterialName    string  `gorm:"column:product_name;size:200" json:"materialName"`
	Spec            string  `gorm:"column:specification;size:100" json:"spec"`
	Unit            string  `gorm:"column:unit;size:20" json:"unit"`
	RequiredQty     float64 `gorm:"column:required_quantity;type:decimal(18,2);default:0" json:"requiredQty"` // 申请数量
	ActualQty       float64 `gorm:"column:actual_quantity;type:decimal(18,2);default:0" json:"actualQty"`     // 实领数量
	CurrentStock    float64 `gorm:"column:current_stock;type:decimal(18,2);default:0" json:"currentStock"`    // 领料时实时库存
	StockSufficient string  `gorm:"column:stock_sufficient;size:1;default:1" json:"stockSufficient"`          // 0缺料 1充足
	Remark          string  `gorm:"column:remark;size:500" json:"remark"`
}

func (WhRequisitionDetail) TableName() string { return "t_material_requisition_detail" }

// WhRequisitionLog 领料单操作日志（映射 Java t_requisition_status_log）
// 状态：0待审核 1已审核 2已驳回 3已领料 4已完成 9已取消
type WhRequisitionLog struct {
	ID             int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RequisitionID  int64     `gorm:"column:requisition_id;not null" json:"requisitionId"`
	RequisitionNo  string    `gorm:"-" json:"requisitionNo"`
	OperateType    string    `gorm:"-" json:"operateType"`
	OperateContent string    `gorm:"-" json:"operateContent"`
	OldStatus      string    `gorm:"column:old_status;size:1" json:"oldStatus"`
	NewStatus      string    `gorm:"column:new_status;size:1" json:"newStatus"`
	OperatorID     int64     `gorm:"column:operator_id" json:"operatorId"`
	OperatorName   string    `gorm:"column:operator_name;size:50" json:"operatorName"`
	OperateTime    time.Time `gorm:"column:operate_time" json:"operateTime"`
	Remark         string    `gorm:"column:remark;size:500" json:"remark"`
}

func (WhRequisitionLog) TableName() string { return "t_requisition_status_log" }
