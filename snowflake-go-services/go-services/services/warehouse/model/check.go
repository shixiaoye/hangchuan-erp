package model

import (
	"time"

	"gorm.io/gorm"
)

// WhCheck 库存盘点主表（映射 Java t_stock_check）
// 状态：0待盘点 1盘点中 2待审核 3已完成 9已取消
type WhCheck struct {
	ID             int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID       int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	CheckNo        string     `gorm:"column:check_no;size:64;not null" json:"checkNo"` // 格式 SC+yyyyMMdd+4位序号
	WhID           int64      `gorm:"column:warehouse_id;not null" json:"whId"`
	WhName         string     `gorm:"column:warehouse_name;size:100" json:"whName"`
	WarehouseName  string     `gorm:"-" json:"warehouseName,omitempty"`                    // 兼容 Flutter 页面字段
	CheckType      string     `gorm:"column:check_type;size:1;default:0" json:"checkType"` // 0全盘 1抽盘 2循环盘点
	CheckDate      time.Time  `gorm:"column:check_date" json:"checkDate"`
	Status         string     `gorm:"column:status;size:1;default:0" json:"status"`
	MaterialTypes  int        `gorm:"column:material_types;default:0" json:"materialTypes"` // 盘点物料种类数
	TotalItems     int        `gorm:"column:total_items;default:0" json:"totalItems"`       // 盘点物料总数
	ProfitItems    int        `gorm:"column:profit_items;default:0" json:"profitItems"`     // 盘盈数量
	LossItems      int        `gorm:"column:loss_items;default:0" json:"lossItems"`         // 盘亏数量
	CheckerID      int64      `gorm:"column:checker_id" json:"checkerId"`
	CheckerName    string     `gorm:"column:checker_name;size:64" json:"checkerName"`
	CheckStartTime *time.Time `gorm:"column:check_start_time" json:"checkStartTime"`
	CheckEndTime   *time.Time `gorm:"column:check_end_time" json:"checkEndTime"`
	ReviewerID     int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName   string     `gorm:"column:reviewer_name;size:64" json:"reviewerName"`
	ReviewTime     *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark   string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	Remark         string     `gorm:"column:remark;size:500" json:"remark"`
	DelFlag        string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateTime     time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime     *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 非表字段：明细与日志
	DetailList []WhCheckDetail `gorm:"-" json:"detailList,omitempty"`
	LogList    []WhCheckLog    `gorm:"-" json:"logList,omitempty"`
}

func (WhCheck) TableName() string { return "t_stock_check" }

// AfterFind 查询后填充兼容字段（Flutter 页面使用 warehouseName 字段）
func (c *WhCheck) AfterFind(tx *gorm.DB) error {
	c.WarehouseName = c.WhName
	return nil
}

// WhCheckDetail 盘点明细（映射 Java t_stock_check_detail）
type WhCheckDetail struct {
	ID            int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	CheckID       int64   `gorm:"column:check_id;not null" json:"checkId"`
	CheckNo       string  `gorm:"column:check_no;size:64" json:"checkNo"`
	MaterialID    int64   `gorm:"column:material_id;not null" json:"materialId"`
	MaterialNo    string  `gorm:"column:material_code;size:64" json:"materialNo"`
	MaterialName  string  `gorm:"column:material_name;size:200" json:"materialName"`
	Spec          string  `gorm:"column:specification;size:100" json:"spec"`
	Unit          string  `gorm:"column:unit;size:20" json:"unit"`
	StockLocation string  `gorm:"column:stock_location;size:100" json:"stockLocation"`
	BookQty       float64 `gorm:"column:book_quantity;type:decimal(18,2);default:0" json:"bookQty"`     // 账面数量
	ActualQty     float64 `gorm:"column:actual_quantity;type:decimal(18,2);default:0" json:"actualQty"` // 实际数量
	DiffQty       float64 `gorm:"column:diff_quantity;type:decimal(18,2);default:0" json:"diffQty"`     // 差异数量
	DiffType      string  `gorm:"column:diff_type;size:1;default:0" json:"diffType"`                    // 0无差异 1盘盈 2盘亏
	UnitPrice     float64 `gorm:"column:unit_price;type:decimal(18,4);default:0" json:"unitPrice"`      // 单价
	DiffAmount    float64 `gorm:"column:diff_amount;type:decimal(18,2);default:0" json:"diffAmount"`    // 差异金额
	DiffReason    string  `gorm:"column:diff_reason;size:500" json:"diffReason"`
	Remark        string  `gorm:"column:remark;size:500" json:"remark"`
}

func (WhCheckDetail) TableName() string { return "t_stock_check_detail" }

// WhCheckLog 盘点操作日志（映射 Java t_stock_check_log）
type WhCheckLog struct {
	ID             int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	CheckID        int64     `gorm:"column:check_id;not null" json:"checkId"`
	CheckNo        string    `gorm:"column:check_no;size:64" json:"checkNo"`
	OperateType    string    `gorm:"column:operate_type;size:50" json:"operateType"`
	OperateContent string    `gorm:"column:operate_content;size:500" json:"operateContent"`
	OldStatus      string    `gorm:"column:old_status;size:1" json:"oldStatus"`
	NewStatus      string    `gorm:"column:new_status;size:1" json:"newStatus"`
	OperatorID     int64     `gorm:"column:operator_id" json:"operatorId"`
	OperatorName   string    `gorm:"column:operator_name;size:50" json:"operatorName"`
	OperateTime    time.Time `gorm:"column:operate_time" json:"operateTime"`
}

func (WhCheckLog) TableName() string { return "t_stock_check_log" }
