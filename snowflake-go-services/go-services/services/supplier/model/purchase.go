package model

import cmnmodel "github.com/snowflake/erp/common/model"

// 采购订单可见状态（供应商端）：1已审核 3执行中 4部分到货 5全部到货 6已完成
var VisibleStatus = map[string]bool{"1": true, "3": true, "4": true, "5": true, "6": true}

// 默认列表状态：未指定 status 时仅返回这些状态
var DefaultListStatus = []string{"1", "3", "4"}

// 待发货状态（pendingCount 统计）
var PendingDeliveryStatus = []string{"1", "3", "4"}

// PurchaseOrder 是 t_purchase_order 权威定义的别名（Phase 1 第十二组）。
//
// 权威本体在 `common/model/purchase_order.go`（已含 order_type 真实列与 purchaserName/Phone
// 非表字段）。本服务 PurchaseDetail 手工装载明细、JOIN bff_user 填采购员后 dump，
// submit 出货按同名字段推进状态，行为不变。别名不能在本包再定义方法，
// TableName 由 cmnmodel.PurchaseOrder 自带。
type PurchaseOrder = cmnmodel.PurchaseOrder

// PurchaseOrderDetail 是 t_purchase_order_detail 权威定义（PurchaseOrderItem）的别名（Phase 1 第十二组）。
// 两侧明细元素类型统一后，本服务读/扣减明细（MaterialID/PendingQuantity/MaterialName/ID）
// 都命中同一结构体；响应因此比旧定义多出 createTime/updateTime 两键（客户端宽松解码忽略）。
type PurchaseOrderDetail = cmnmodel.PurchaseOrderItem

// PurchaseOrderLog 是 t_purchase_order_log 权威定义的别名（Phase 1 第十一组）。
//
// 权威本体在 `common/model/purchase_order_log.go`：本服务提交出货时 `Create(&PurchaseOrderLog{...})`
// 只写不 dump，字段名与权威定义同名（OrderID/OrderNo/OperationType/OperationContent/OldStatus/
// NewStatus/OperatorName/OperationTime），改别名不影响编译与写入。
// 别名指向包外类型，TableName 由 cmnmodel.PurchaseOrderLog 自带，不能在本包再定义方法。
type PurchaseOrderLog = cmnmodel.PurchaseOrderLog
