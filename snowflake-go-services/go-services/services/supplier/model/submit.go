package model

import (
	cmnmodel "github.com/snowflake/erp/common/model"
)

// 出货单三张表的定义已上收到 common/model（Phase 1 / 决策项 D1）：
// 这张表原本在 supplier 与 warehouse 各有一份结构体，且**两侧都在写同一行**
// （supplier 建单、warehouse 推进状态，warehouse 另有建单入口），两份列集合
// 各写各的会互相覆盖。权威定义见 common/model/submit.go，包括状态机与转移表。
//
// 这里保留旧名字做别名，是因为 supplier 侧的字段命名就是权威命名（它是主创建方、
// 也是列集合的完整持有者），别名可以零改动地把 handler 接过去；
// warehouse 侧的 json 键名与这里不同（那是它 APP 的契约），所以它额外有一层响应投影。

// SupplierOutboundSubmit 出货单主表（t_supplier_outbound_submit）
// 状态机常量在 common/model：SubmitStatusPendingConfirm 等。
type SupplierOutboundSubmit = cmnmodel.OutboundSubmit

// SupplierOutboundSubmitDetail 出货单明细（t_supplier_outbound_submit_detail）
type SupplierOutboundSubmitDetail = cmnmodel.OutboundSubmitDetail

// SupplierSubmitLog 出货单操作日志（t_supplier_submit_log）
type SupplierSubmitLog = cmnmodel.SubmitLog

// SubmitLogQuery 日志查询参数
type SubmitLogQuery struct {
	SubmitID int64 `form:"submitId" binding:"required"`
}
