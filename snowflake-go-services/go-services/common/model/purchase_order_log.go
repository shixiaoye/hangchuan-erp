package model

import "time"

// =====================================================================
// 采购订单操作日志（t_purchase_order_log）—— 唯一权威定义（Phase 1 第十一组）
//
// 列集合对照过 DB：t_purchase_order_log 恰好 11 列，本结构体 11 字段一一对应。
// 合并前 purchase 与 supplier 两侧各有一份 PurchaseOrderLog，字段名与 json 键完全一致，
// 只有 size 有分歧，权威取 **purchase 侧**（它对 DB）：
//   - operation_content DB=varchar(1000)：purchase size:1000 ✓，supplier size:500 ✗；
//   - operator_name   DB=varchar(64)  ：purchase size:64 ✓，supplier size:50 ✗。
//   size 只影响 AutoMigrate；本项目不在运行期跑迁移，故改 size 对读写零影响，
//   但留分歧会在将来启用迁移时把列改窄丢数据，故统一取 DB 真值。
//
// 两侧的写入行为（都是结构体字面量 Create，字段名同名，合并后不破编译）：
//   - purchase：审核/取消/拆单多处 `Create(&PurchaseOrderLog{...})`，并经 PurchaseOrder
//     的 `Logs []PurchaseOrderLog` 关联预加载 dump 进 PC 详情响应（11 键契约冻结）；
//   - supplier：提交出货时 `Create(&PurchaseOrderLog{...})`（submit.go），只写不 dump。
//
// 防回归闸（purchase_order_log_test.go）：
//  1. OperatorID 必须 *int64：列可空（DB 实测 96 行里有 1 行 NULL、15 行 0）。非指针会把
//     "没记操作人"伪造成 0 覆盖真实 NULL；两侧此前都已统一为指针，此处钉住不再回退。
//  2. OperationTime time.Time（非指针）：列 nullable 但 DEFAULT CURRENT_TIMESTAMP，且两个写入方
//     都显式赋值（purchase 用 now、supplier 用 now），无 NULL 落到扫描路径。
// =====================================================================

// PurchaseOrderLog 采购订单操作日志（t_purchase_order_log 全 11 列）
type PurchaseOrderLog struct {
	ID               int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	OrderID          int64     `gorm:"column:order_id;not null" json:"orderId"`
	OrderNo          string    `gorm:"column:order_no;size:50" json:"orderNo"`
	OperationType    string    `gorm:"column:operation_type;size:50;not null" json:"operationType"`
	OperationContent string    `gorm:"column:operation_content;size:1000" json:"operationContent"`
	OldStatus        string    `gorm:"column:old_status;size:1" json:"oldStatus"`
	NewStatus        string    `gorm:"column:new_status;size:1" json:"newStatus"`
	OperatorID       *int64    `gorm:"column:operator_id" json:"operatorId"` // 可空：列有 NULL 行，必须指针（见头注第 1 条）
	OperatorName     string    `gorm:"column:operator_name;size:64" json:"operatorName"`
	OperationTime    time.Time `gorm:"column:operation_time" json:"operationTime"`
	Remark           string    `gorm:"column:remark;size:500" json:"remark"`
}

func (PurchaseOrderLog) TableName() string { return "t_purchase_order_log" }
