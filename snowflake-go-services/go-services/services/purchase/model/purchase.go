package model

import cmnmodel "github.com/snowflake/erp/common/model"

// PurchaseOrder 是 t_purchase_order 权威定义的别名（Phase 1 第十二组）。
//
// 权威本体在 `common/model/purchase_order.go`：supplier 服务也读这张表给供应商 APP 展示
// 订单列表/详情，故上收到 common/model。本包 ListOrders/GetOrder/CreateOrder 直接引用本
// 别名（同一类型）；GetOrder 手工装载 DetailList/Logs 再 dump 的行为不变（权威里两者是
// gorm:"-"，本就不走 Preload）。别名不能在本包再定义方法，TableName 由 cmnmodel 自带。
type PurchaseOrder = cmnmodel.PurchaseOrder

// PurchaseOrderItem 是 t_purchase_order_detail 权威定义的别名（Phase 1 第十二组）。
// 权威取 purchase 侧定义（逐列对过 DB，含 create_time/update_time），见 common/model/purchase_order_item.go。
type PurchaseOrderItem = cmnmodel.PurchaseOrderItem

// PurchaseOrderLog 是 t_purchase_order_log 权威定义的别名（Phase 1 第十一组）。
//
// 权威本体在 `common/model/purchase_order_log.go`：supplier 提交出货时也会写这张日志表，
// 故上收到 common/model。本包的 PurchaseOrder.Logs 关联仍引用本别名（同一类型），预加载行为不变。
// 别名指向包外类型，TableName 由 cmnmodel.PurchaseOrderLog 自带，不能在本包再定义方法。
type PurchaseOrderLog = cmnmodel.PurchaseOrderLog

// Supplier 是 t_supplier 权威定义的别名（Phase 1 第十组）。
//
// 权威本体在 `common/model/supplier.go`：这张表不只本服务在用 —— supplier 服务登录/改密/
// 记录登录信息也会读写它，所以按 Phase 1 规则归到跨服务共享的 common/model，本包不再重复定义列集合。
// 别名指向包外类型，TableName 由 cmnmodel.Supplier 自带，不需也不能在本包再定义方法。
type Supplier = cmnmodel.Supplier

// PurchaseRequest 是 t_purchase_request 权威定义的别名（Phase 1 第十三组）。
//
// 权威本体在 `common/model/purchase_request.go`（逐列对 DB 的 purchase 定义）：production 服务
// 在 BOM 缺料/提料转单时也写这张主表，故上收 common/model。本包列表/详情直接 dump 本别名（同一
// 类型），契约不变。别名不能在本包再定义方法，TableName 由 cmnmodel 自带。
type PurchaseRequest = cmnmodel.PurchaseRequest

// PurchaseRequestItem 是 t_purchase_request_detail 权威定义的别名（Phase 1 第十三组）。
// PurchaseRequest.DetailList 关联引用本别名（同一类型），手工装载行为不变。
type PurchaseRequestItem = cmnmodel.PurchaseRequestItem
