package model

import "time"

// =====================================================================
// 供应商出货单 / 仓库送货单（t_supplier_outbound_submit*）
//
// 这里是这张表的**唯一权威定义**（Phase 1，决策项 D1）。它同时被 supplier 与
// warehouse 两个服务使用：supplier 建单，warehouse 推进状态并把差异闭环。
//
// 为什么必须是一份而不是一份"投影"：两侧都在写同一行——
//   - supplier：POST /wechat/supplier/outbound/submit 建单（status=0），申请核销改 replenish_status
//   - warehouse：确认/审核/入库/核销确认推进状态，另有 POST /api/warehouse/submit 也能建单
//     （开发库 22 行里 21 行 SO 前缀来自 supplier、1 行 SD 前缀来自 warehouse）
// 之前两份结构体各写各的列集合（warehouse 把存在的 total_amount 标成 gorm:"-"、
// 建单时把差异数量写成全部送货量），同一行经两条路径会得到不同结果，
// 这正是"合并成一份带完整状态机的结构体"要消除的问题。
//
// 字段名与 json 标签以 **supplier 侧为准**（它是主创建方，也是列集合的完整持有者），
// Go 字段名对 warehouse 只是重命名负担，因此给它一层响应投影
// （services/warehouse/model 的 *VO）——两侧 APP 读的是各自的 json 键名，
// 键名一变 Flutter 就静默显示 0，所以合并只发生在持久层，不发生在响应层。
//
// 列定义按 information_schema 逐列核对过（三张表 40/27/10 列）。注意：全仓没有
// AutoMigrate/Migrator 调用，tag 不建表也不改表，写准只为不误导下一个读代码的人。
// =====================================================================

// OutboundSubmit 出货单主表（t_supplier_outbound_submit，40 列）
//
// 状态见下方状态机常量；盘点状态：0未盘点 1无差异 2有差异；
// 补发状态：0无处理 1待补发 2已补发 3核销申请中 4已核销。
type OutboundSubmit struct {
	ID               int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID         int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	SubmitNo         string     `gorm:"column:submit_no;type:varchar(50);not null" json:"submitNo"`
	SupplierID       int64      `gorm:"column:supplier_id;not null" json:"supplierId"`
	SupplierName     string     `gorm:"column:supplier_name;size:100" json:"supplierName"`
	PurchaseOrderID  int64      `gorm:"column:purchase_order_id" json:"purchaseOrderId"`
	PurchaseOrderNo  string     `gorm:"column:purchase_order_no;size:50" json:"purchaseOrderNo"`
	WarehouseID      int64      `gorm:"column:warehouse_id" json:"warehouseId"`
	WarehouseName    string     `gorm:"column:warehouse_name;size:100" json:"warehouseName"`
	DeliveryNoteNo   string     `gorm:"column:delivery_note_no;size:50" json:"deliveryNoteNo"` // 手写送货单号
	DeliveryDate     *time.Time `gorm:"column:delivery_date;type:date" json:"deliveryDate"`
	LicensePlate     string     `gorm:"column:license_plate;size:20" json:"licensePlate"`
	DriverName       string     `gorm:"column:driver_name;size:50" json:"driverName"`
	DriverPhone      string     `gorm:"column:driver_phone;size:20" json:"driverPhone"`
	TotalAmount      float64    `gorm:"column:total_amount;type:decimal(18,2);default:0" json:"totalAmount"`
	ImageURL         string     `gorm:"column:image_url;size:500" json:"imageUrl"` // 送货单照片
	Status           string     `gorm:"column:status;type:char(1);default:0" json:"status"`
	CheckStatus      string     `gorm:"column:check_status;type:char(1);default:0" json:"checkStatus"`
	CheckTime        *time.Time `gorm:"column:check_time" json:"checkTime"`
	CheckerID        int64      `gorm:"column:checker_id" json:"checkerId"`
	CheckerName      string     `gorm:"column:checker_name;size:50" json:"checkerName"`
	CheckRemark      string     `gorm:"column:check_remark;size:500" json:"checkRemark"`
	DiscrepancyCount int        `gorm:"column:discrepancy_count;default:0" json:"discrepancyCount"`
	ReviewerID       int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName     string     `gorm:"column:reviewer_name;size:50" json:"reviewerName"`
	ReviewTime       *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark     string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	InboundReceiptID int64      `gorm:"column:inbound_receipt_id" json:"inboundReceiptId"` // 确认入库后关联的入库单
	InboundReceiptNo string     `gorm:"column:inbound_receipt_no;size:50" json:"inboundReceiptNo"`
	ParentSubmitID   int64      `gorm:"column:parent_submit_id" json:"parentSubmitId"` // 非空=补发单
	ReplenishStatus  string     `gorm:"column:replenish_status;type:varchar(1);default:0" json:"replenishStatus"`
	WriteOffType     string     `gorm:"column:write_off_type;type:varchar(1)" json:"writeOffType"` // 核销原因：1损坏 2规格不符 3已协商免补发
	WriteOffRemark   string     `gorm:"column:write_off_remark;size:500" json:"writeOffRemark"`    // 核销说明
	WriteOffTime     *time.Time `gorm:"column:write_off_time" json:"writeOffTime"`                 // 核销申请时间
	Remark           string     `gorm:"column:remark;size:500" json:"remark"`
	DelFlag          string     `gorm:"column:del_flag;type:char(1);default:0" json:"delFlag"`
	CreateBy         string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime       time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy         string     `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime       *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 关联字段（非表列）。只有 DetailList：建单时需要带着明细一起写，
	// 且 supplier 旧定义里就是这一个，多一个键就会改变供应商端响应契约。
	// 日志不挂在这里 —— 仓库端把日志装在自己的响应投影 VO 上（wh.WhSubmitVO.LogList），
	// 供应商端的日志走独立接口，因此权威结构体不带 LogList。
	DetailList []OutboundSubmitDetail `gorm:"-" json:"detailList,omitempty"`
}

func (OutboundSubmit) TableName() string { return "t_supplier_outbound_submit" }

// OutboundSubmitDetail 出货单明细（t_supplier_outbound_submit_detail，27 列）
type OutboundSubmitDetail struct {
	ID                  int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	SubmitID            int64     `gorm:"column:submit_id;not null" json:"submitId"`
	ParentDetailID      int64     `gorm:"column:parent_detail_id;not null;default:0" json:"parentDetailId"` // 捎带补发来源：原差异单明细ID（0=正常行）
	MaterialID          int64     `gorm:"column:material_id" json:"materialId"`
	MaterialCode        string    `gorm:"column:material_code;size:50" json:"materialCode"`
	MaterialName        string    `gorm:"column:material_name;size:100" json:"materialName"`
	Specification       string    `gorm:"column:specification;size:200" json:"specification"`
	Length              string    `gorm:"column:length;size:50" json:"length"` // 定长（DB 是 varchar(50)，旧标签写的 100）
	MaterialType        string    `gorm:"column:material_type;size:50" json:"materialType"`
	Quantity            float64   `gorm:"column:quantity;type:decimal(18,4);default:0" json:"quantity"`                        // 送货数量
	TotalWeight         float64   `gorm:"column:total_weight;type:decimal(18,4);default:0" json:"totalWeight"`                 // 总重(kg)=单重×发货数量
	ActualQuantity      float64   `gorm:"column:actual_quantity;type:decimal(18,4);default:0" json:"actualQuantity"`           // 实收数量
	DiscrepancyQuantity float64   `gorm:"column:discrepancy_quantity;type:decimal(18,4);default:0" json:"discrepancyQuantity"` // 差异数量
	DiscrepancyType     string    `gorm:"column:discrepancy_type;type:char(1);default:0" json:"discrepancyType"`               // 0无差异 1缺少 2多余 3损坏 4规格不符
	DiscrepancyRemark   string    `gorm:"column:discrepancy_remark;size:500" json:"discrepancyRemark"`
	CheckStatus         string    `gorm:"column:check_status;type:char(1);default:0" json:"checkStatus"` // 0未核查 1无差异 2有差异
	ReplenishQuantity   float64   `gorm:"column:replenish_quantity;type:decimal(20,2);default:0" json:"replenishQuantity"`
	ReplenishedQuantity float64   `gorm:"column:replenished_quantity;type:decimal(20,2);default:0" json:"replenishedQuantity"` // 已补发数量（DB 是 decimal(20,2)，旧标签写的 18,4）
	Unit                string    `gorm:"column:unit;size:20" json:"unit"`
	UnitWeight          float64   `gorm:"column:unit_weight;type:decimal(18,4);default:0" json:"unitWeight"` // 单重(kg)
	UnitPrice           float64   `gorm:"column:unit_price;type:decimal(18,2);default:0" json:"unitPrice"`
	Amount              float64   `gorm:"column:amount;type:decimal(18,2);default:0" json:"amount"`
	CategoryID          int64     `gorm:"column:category_id" json:"categoryId"`
	CategoryName        string    `gorm:"column:category_name;size:100" json:"categoryName"`
	Remark              string    `gorm:"column:remark;size:500" json:"remark"`
	CreateBy            string    `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime          time.Time `gorm:"column:create_time" json:"createTime"`
}

func (OutboundSubmitDetail) TableName() string { return "t_supplier_outbound_submit_detail" }

// SubmitLog 出货单操作日志（t_supplier_submit_log，10 列）
type SubmitLog struct {
	ID               int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	SubmitID         int64     `gorm:"column:submit_id;not null" json:"submitId"`
	SubmitNo         string    `gorm:"column:submit_no;size:50" json:"submitNo"`
	OperationType    string    `gorm:"column:operation_type;size:50" json:"operationType"`
	OperationContent string    `gorm:"column:operation_content;size:500" json:"operationContent"`
	OldStatus        string    `gorm:"column:old_status;type:char(1)" json:"oldStatus"`
	NewStatus        string    `gorm:"column:new_status;type:char(1)" json:"newStatus"`
	OperatorID       int64     `gorm:"column:operator_id" json:"operatorId"`
	OperatorName     string    `gorm:"column:operator_name;size:50" json:"operatorName"`
	OperationTime    time.Time `gorm:"column:operation_time" json:"operationTime"`
}

func (SubmitLog) TableName() string { return "t_supplier_submit_log" }

// ========== 状态机 ==========

// 出货单主表状态。跨两个服务推进：supplier 只建单（0），warehouse 负责后续全部转移。
const (
	SubmitStatusPendingConfirm = "0" // 待确认：供应商已提交，仓库未确认到货
	SubmitStatusConfirmed      = "1" // 已确认：仓库确认到货
	SubmitStatusReviewed       = "2" // 已审核
	SubmitStatusInbound        = "3" // 已入库（差异已关闭也回到这里）
	SubmitStatusDiscrepancy    = "4" // 差异待处理
	SubmitStatusRejected       = "9" // 已驳回/取消
)

// 盘点（核查）状态
const (
	SubmitCheckUnchecked = "0" // 未盘点
	SubmitCheckNoDiff    = "1" // 无差异
	SubmitCheckHasDiff   = "2" // 有差异
)

// 补发状态
const (
	SubmitReplenishNone       = "0" // 无处理
	SubmitReplenishPending    = "1" // 待补发
	SubmitReplenishDone       = "2" // 已补发
	SubmitReplenishWriteOff   = "3" // 核销申请中（供应商已申请，等仓库确认）
	SubmitReplenishWrittenOff = "4" // 已核销（免补发，差异关闭）
)

// submitTransitions 允许的状态转移。键是 "from>to"，不在表里的一律拒绝。
//
// 这张表是从 warehouse 现有分支里逐条抄出来的，没有新增任何放行：
// 0→1 确认到货、1→2 审核通过、1→9 审核驳回、
// 2→3 入库无差异、2→4 入库有差异、4→3 差异处理完/核销关闭、4→4 再次确认仍有差异。
var submitTransitions = map[string]bool{
	SubmitStatusPendingConfirm + ">" + SubmitStatusConfirmed: true,
	SubmitStatusConfirmed + ">" + SubmitStatusReviewed:       true,
	SubmitStatusConfirmed + ">" + SubmitStatusRejected:       true,
	SubmitStatusReviewed + ">" + SubmitStatusInbound:         true,
	SubmitStatusReviewed + ">" + SubmitStatusDiscrepancy:     true,
	SubmitStatusDiscrepancy + ">" + SubmitStatusInbound:      true,
	SubmitStatusDiscrepancy + ">" + SubmitStatusDiscrepancy:  true,
}

// CanTransit 判断状态转移是否被允许。未知状态（脏数据）一律 false。
func CanTransit(from, to string) bool { return submitTransitions[from+">"+to] }

// CanConfirmInbound 是否允许执行"确认收货并入库"。
// 等价于原先散在 handler 里的 `status == "2" || status == "4"`，收敛到转移表一处。
func CanConfirmInbound(from string) bool {
	return CanTransit(from, SubmitStatusInbound) || CanTransit(from, SubmitStatusDiscrepancy)
}
