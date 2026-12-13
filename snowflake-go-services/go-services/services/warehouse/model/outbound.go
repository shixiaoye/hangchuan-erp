package model

import cmnmodel "github.com/snowflake/erp/common/model"

// WhOutboundOrder / WhOutboundDetail / WhOutboundLog 是 t_outbound_order(_detail/_log) 权威定义的别名
// （Phase 1 第十四组）。权威本体在 `common/model/outbound_order.go`：本包是这三张表的读写属主，
// production 服务只读主表（关联出库单）也已改引用同一权威，故按 Phase 1 规则上收 common/model。
// 别名保持本地名不变（wh.WhOutboundOrder 等 30+ 处引用无需改动），json 键逐字节沿用 warehouse 口径，
// PC 出库页响应契约零变化。别名不能在本包再定义方法，TableName 由 cmnmodel 自带。
type (
	WhOutboundOrder  = cmnmodel.OutboundOrder
	WhOutboundDetail = cmnmodel.OutboundOrderDetail
	WhOutboundLog    = cmnmodel.OutboundOrderLog
)
