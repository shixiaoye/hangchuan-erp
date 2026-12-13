package model

import "time"

// =====================================================================
// 出库单 + 明细 + 操作日志（t_outbound_order / t_outbound_order_detail / t_outbound_order_log）
// —— 唯一权威定义（Phase 1 第十四组）
//
// t_outbound_order 由 warehouse 服务全量读写（出库单主流程），production 服务的
// RelatedOutbounds（生产订单详情「关联出库单」）也 **只读** 它。故按 Phase 1 规则把主表结构体
// 上收 common/model，warehouse 与 production 都改类型别名。明细/日志结构体只有 warehouse 用
// （其它服务 0 引用），但主表 DetailList/LogList 关联引用它们，一并上收（common 不能反向依赖 warehouse）。
//
// 权威取 warehouse 侧定义并 **逐字搬运**（不做补列/改 size 的"顺手治理"）：
//   - warehouse 的映射是对 DB 的**有意子集**（t_outbound_order 约 36 列，本结构体只映射其中 26 个，
//     未映射 inbound_order_id/target_warehouse_*/receiver_*/outbound_quantity/remaining_quantity/
//     create_by/update_by 等），且带若干 size 标签偏离（如 outbound_no size:64 vs DB varchar(50)）。
//   - 本项目不跑运行期 AutoMigrate → size/default 标签对读写零影响（见 AGENTS.md / 第十二组记录）；
//     而擅自补列或改字段会动到 warehouse 的 PC 出库页**活契约**，超出"权威化搬运"的范围，故保持原样。
//   - json 键名沿用 warehouse 口径（applicantId←customer_id、totalVariety←material_types、
//     outboundTime←actual_outbound_time、whId←warehouse_id 等），warehouse 响应逐字节不变。
//
// 对 production 的影响：旧的 6 字段 OutboundOrder（id/outboundNo/productionOrderId/productionOrderNo/
// status/createTime）是本权威的**同名子集**（这 6 个 json 键名与列映射完全一致），别名后其
// related-outbounds 响应变为**纯增量**（增键不改名、原 6 键值不变）。且该接口当前无任一客户端消费
// （生产 APP 的入口是「功能开发中」桩），增键零风险。production 对该表只读、无写入字面量 → 无需
// 第十三组那种指针化适配。
// =====================================================================

// OutboundOrder 出库单主表（t_outbound_order）
// 状态：0待审核 1审核通过(待出库) 2已出库 9已取消
type OutboundOrder struct {
	ID                 int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID           int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	OutboundNo         string     `gorm:"column:outbound_no;size:64;not null" json:"outboundNo"` // 格式 OB+yyyyMMdd+4位序号
	WhID               int64      `gorm:"column:warehouse_id;not null" json:"whId"`
	WhName             string     `gorm:"column:warehouse_name;size:100" json:"whName"`
	OutboundType       string     `gorm:"column:outbound_type;size:1;default:0" json:"outboundType"` // 0领料出库 1销售出库 2调拨出库 3盘亏出库 4其他出库
	OutboundDate       time.Time  `gorm:"column:outbound_date" json:"outboundDate"`
	ProductionOrderID  int64      `gorm:"column:production_order_id" json:"productionOrderId"`
	ProductionOrderNo  string     `gorm:"column:production_order_no;size:64" json:"productionOrderNo"`
	TotalQuantity      float64    `gorm:"column:total_quantity;type:decimal(18,2);default:0" json:"totalQuantity"`
	TotalVariety       int        `gorm:"column:material_types;default:0" json:"totalVariety"`
	Status             string     `gorm:"column:status;size:1;default:0" json:"status"`
	ApplicantID        int64      `gorm:"column:customer_id" json:"applicantId"`
	ApplicantName      string     `gorm:"column:customer_name;size:100" json:"applicantName"`
	ReviewerID         int64      `gorm:"column:reviewer_id" json:"reviewerId"`
	ReviewerName       string     `gorm:"column:reviewer_name;size:64" json:"reviewerName"`
	ReviewTime         *time.Time `gorm:"column:review_time" json:"reviewTime"`
	ReviewRemark       string     `gorm:"column:review_remark;size:500" json:"reviewRemark"`
	OutboundPersonID   int64      `gorm:"column:outbound_person_id" json:"outboundPersonId"`
	OutboundPersonName string     `gorm:"column:outbound_person_name;size:64" json:"outboundPersonName"`
	OutboundTime       *time.Time `gorm:"column:actual_outbound_time" json:"outboundTime"`
	CancelReason       string     `gorm:"-" json:"cancelReason"`
	Remark             string     `gorm:"column:remark;size:500" json:"remark"`
	DelFlag            string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateTime         time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime         *time.Time `gorm:"column:update_time" json:"updateTime"`

	// 非表字段（warehouse 手工装载；DetailList/LogList 为 gorm:"-"，无 Preload 依赖）
	DetailList []OutboundOrderDetail `gorm:"-" json:"detailList,omitempty"`
	LogList    []OutboundOrderLog    `gorm:"-" json:"logList,omitempty"`
}

func (OutboundOrder) TableName() string { return "t_outbound_order" }

// OutboundOrderDetail 出库单明细（t_outbound_order_detail）
type OutboundOrderDetail struct {
	ID            int64   `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	OutboundID    int64   `gorm:"column:outbound_order_id;not null" json:"outboundId"`
	OutboundNo    string  `gorm:"column:outbound_order_no;size:64" json:"outboundNo"`
	MaterialID    int64   `gorm:"column:material_id;not null" json:"materialId"`
	BomDetailID   int64   `gorm:"column:bom_detail_id" json:"bomDetailId"`            // 构件明细ID(t_bom_detail)，发货按构件编号时填写
	ComponentCode string  `gorm:"column:component_code;size:64" json:"componentCode"` // 构件编号
	MaterialNo    string  `gorm:"column:material_code;size:64" json:"materialNo"`
	MaterialName  string  `gorm:"column:material_name;size:200" json:"materialName"`
	Spec          string  `gorm:"column:specification;size:100" json:"spec"`
	Unit          string  `gorm:"column:unit;size:20" json:"unit"`
	UnitWeight    float64 `gorm:"column:unit_weight;type:decimal(10,4)" json:"unitWeight"`                   // 单重(kg)
	TotalWeight   float64 `gorm:"column:total_weight;type:decimal(10,4)" json:"totalWeight"`                 // 总重(kg)
	RequiredQty   float64 `gorm:"column:requested_quantity;type:decimal(18,2);default:0" json:"requiredQty"` // 申请数量
	ActualQty     float64 `gorm:"column:actual_quantity;type:decimal(18,2);default:0" json:"actualQty"`      // 实际出库数量
	StockLocation string  `gorm:"column:stock_location;size:100" json:"stockLocation"`
	Remark        string  `gorm:"column:remark;size:500" json:"remark"`
}

func (OutboundOrderDetail) TableName() string { return "t_outbound_order_detail" }

// OutboundOrderLog 出库单操作日志（t_outbound_order_log）
type OutboundOrderLog struct {
	ID             int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	OutboundID     int64     `gorm:"column:outbound_order_id;not null" json:"outboundId"`
	OutboundNo     string    `gorm:"column:outbound_order_no;size:64" json:"outboundNo"`
	OperateType    string    `gorm:"column:operate_type;size:50" json:"operateType"`
	OperateContent string    `gorm:"column:operate_content;size:500" json:"operateContent"`
	OldStatus      string    `gorm:"column:old_status;size:1" json:"oldStatus"`
	NewStatus      string    `gorm:"column:new_status;size:1" json:"newStatus"`
	OperatorID     int64     `gorm:"column:operator_id" json:"operatorId"`
	OperatorName   string    `gorm:"column:operator_name;size:50" json:"operatorName"`
	OperateTime    time.Time `gorm:"column:operate_time" json:"operateTime"`
}

func (OutboundOrderLog) TableName() string { return "t_outbound_order_log" }
