package handler

import (
	"time"

	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

// syncPurchaseOrderOnInbound 确认入库后联动关联采购订单：
// 按 materialId 回写明细已收/待收数量与到货状态，并推进订单整体状态。
// 规则对齐 Java SupplierOutboundSubmitServiceImpl.syncPurchaseOrderOnInbound：
//   - 仅 1已审核 / 3执行中 / 4部分到货 允许推进，其它状态不联动
//   - 明细全到 → 5全部到货；部分到 → 4部分到货；否则 → 3执行中
//
// 在确认入库事务内调用，失败回滚整个确认入库操作。
func (h *WarehouseHandler) syncPurchaseOrderOnInbound(tx *gorm.DB, submit *wh.WhSubmit, now time.Time, operator string) error {
	if submit.PurchaseOrderID <= 0 {
		return nil
	}
	// 关联采购订单（仅 1/3/4 推进）
	var po struct {
		ID      int64  `gorm:"column:id"`
		OrderNo string `gorm:"column:order_no"`
		Status  string `gorm:"column:status"`
	}
	if err := tx.Table("t_purchase_order").Select("id, order_no, status").
		Where("id = ? AND del_flag = '0' AND tenant_id = ?", submit.PurchaseOrderID, submit.TenantID).Take(&po).Error; err != nil {
		return nil // 订单不存在/不可见时不阻断入库
	}
	if po.Status != "1" && po.Status != "3" && po.Status != "4" {
		return nil
	}
	oldStatus := po.Status

	// 送货明细（实收优先，未收按送货数量）
	var submitDetails []wh.WhSubmitDetail
	if err := tx.Where("submit_id = ?", submit.ID).Find(&submitDetails).Error; err != nil {
		return err
	}
	if len(submitDetails) == 0 {
		return nil
	}

	// 采购订单明细
	var orderDetails []struct {
		ID            int64   `gorm:"column:id"`
		MaterialID    int64   `gorm:"column:material_id"`
		OrderQuantity float64 `gorm:"column:order_quantity"`
	}
	if err := tx.Table("t_purchase_order_detail").Select("id, material_id, order_quantity").
		Where("order_id = ?", po.ID).Find(&orderDetails).Error; err != nil {
		return err
	}
	if len(orderDetails) == 0 {
		return nil
	}

	// 按 materialId 累加本次实收
	receivedMap := make(map[int64]float64, len(orderDetails))
	for _, od := range orderDetails {
		var received float64
		tx.Table("t_purchase_order_detail").Select("received_quantity").
			Where("id = ?", od.ID).Take(&received)
		receivedMap[od.MaterialID] = received
	}
	for _, sd := range submitDetails {
		if sd.MaterialID <= 0 {
			continue
		}
		incoming := sd.ActualQuantity
		if incoming <= 0 {
			incoming = sd.Quantity
		}
		if incoming <= 0 {
			continue
		}
		receivedMap[sd.MaterialID] += incoming
	}

	// 回写明细已收/到货状态/实际到货日期
	// pending_quantity 是「待发数量」（下单=采购数量，供应商提交送货单时扣减），
	// 仓库收货不能再覆盖它，否则已发完的订单会被重新算成可发货
	arriveDate := now.Format("2006-01-02")
	for _, od := range orderDetails {
		received := receivedMap[od.MaterialID]
		deliveryStatus := "0"
		if od.OrderQuantity > 0 && received >= od.OrderQuantity {
			deliveryStatus = "2" // 全部到货
		} else if received > 0 {
			deliveryStatus = "1" // 部分到货
		}
		if err := tx.Table("t_purchase_order_detail").Where("id = ?", od.ID).Updates(map[string]interface{}{
			"received_quantity":    received,
			"delivery_status":      deliveryStatus,
			"actual_delivery_date": arriveDate,
		}).Error; err != nil {
			return err
		}
	}

	// 重新汇总决定订单整体状态
	var statuses []string
	tx.Table("t_purchase_order_detail").Select("delivery_status").
		Where("order_id = ?", po.ID).Pluck("delivery_status", &statuses)
	allFull, anyArrived := true, false
	for _, s := range statuses {
		if s != "2" {
			allFull = false
		}
		if s == "1" || s == "2" {
			anyArrived = true
		}
	}
	newStatus := "3"
	if allFull {
		newStatus = "5" // 全部到货
	} else if anyArrived {
		newStatus = "4" // 部分到货
	}
	if newStatus == oldStatus {
		return nil
	}

	// 推进订单状态
	if err := tx.Table("t_purchase_order").Where("id = ?", po.ID).Updates(map[string]interface{}{
		"status":      newStatus,
		"update_by":   operator,
		"update_time": now,
	}).Error; err != nil {
		return err
	}
	// 采购订单操作日志
	return tx.Table("t_purchase_order_log").Create(map[string]interface{}{
		"order_id":          po.ID,
		"order_no":          po.OrderNo,
		"operation_type":    "DELIVERY",
		"operation_content": "出货单 " + submit.SubmitNo + " 已确认入库，订单状态：" + oldStatus + " → " + newStatus,
		"old_status":        oldStatus,
		"new_status":        newStatus,
		"operator_id":       0,
		"operator_name":     operator,
		"operation_time":    now,
	}).Error
}
