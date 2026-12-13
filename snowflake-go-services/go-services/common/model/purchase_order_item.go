package model

import "time"

// =====================================================================
// 采购订单明细（t_purchase_order_detail）—— 唯一权威定义（Phase 1 第十二组）
//
// 这张表不只 purchase 服务在用：supplier 服务读它展示供应商 APP 的订单详情、
// 提交出货时按 pending_quantity 扣减并回写，warehouse 服务收货时按行回写
// received_quantity/delivery_status（走裸表 map，不依赖本结构体）。故按 Phase 1
// 规则上收到 common/model，purchase/supplier 两侧不再各自定义列集合。
//
// 取 purchase 侧为权威（逐列对过 information_schema，DB 恰好 21 列，一一对应）：
// supplier 侧旧定义在多处 size/decimal 偏离且**缺 create_time/update_time 两列**，
// 采 purchase 定义即与 DB 一致；supplier 改别名后其明细响应随之多出
// createTime/updateTime 两键（客户端宽松解码忽略）。size/decimal 只影响 AutoMigrate，
// 本项目不跑运行期迁移 → 改这些对读写零影响，但留分歧会在未来迁移时把列改窄丢数据。
// =====================================================================

type PurchaseOrderItem struct {
	ID                   int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	OrderID              int64      `gorm:"column:order_id;not null" json:"orderId"`
	MaterialID           int64      `gorm:"column:material_id" json:"materialId"`
	MaterialName         string     `gorm:"column:material_name;size:255;not null" json:"materialName"`
	Specification        string     `gorm:"column:specification;size:255" json:"specification"`
	MaterialLength       string     `gorm:"column:material_length;size:50" json:"materialLength"`
	UnitWeight           float64    `gorm:"column:unit_weight;type:decimal(18,4)" json:"unitWeight"`   // 单重(kg)
	TotalWeight          float64    `gorm:"column:total_weight;type:decimal(18,4)" json:"totalWeight"` // 总重(kg)
	MaterialType         string     `gorm:"column:material_type;size:50" json:"materialType"`
	Unit                 string     `gorm:"column:unit;size:20" json:"unit"`
	OrderQuantity        float64    `gorm:"column:order_quantity;type:decimal(10,2);not null" json:"orderQuantity"`
	ReceivedQuantity     float64    `gorm:"column:received_quantity;type:decimal(10,2);default:0" json:"receivedQuantity"`
	PendingQuantity      float64    `gorm:"column:pending_quantity;type:decimal(10,2);default:0" json:"pendingQuantity"`
	UnitPrice            float64    `gorm:"column:unit_price;type:decimal(10,2)" json:"unitPrice"`
	Amount               float64    `gorm:"column:amount;type:decimal(15,2)" json:"amount"`
	DeliveryStatus       string     `gorm:"column:delivery_status;size:1;default:0" json:"deliveryStatus"` // 0未到货 1部分到货 2全部到货
	ExpectedDeliveryDate *time.Time `gorm:"column:expected_delivery_date;type:date" json:"expectedDeliveryDate"`
	ActualDeliveryDate   *time.Time `gorm:"column:actual_delivery_date;type:date" json:"actualDeliveryDate"`
	CreateTime           time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateTime           time.Time  `gorm:"column:update_time" json:"updateTime"`
	Remark               string     `gorm:"column:remark;size:500" json:"remark"`
}

func (PurchaseOrderItem) TableName() string { return "t_purchase_order_detail" }
