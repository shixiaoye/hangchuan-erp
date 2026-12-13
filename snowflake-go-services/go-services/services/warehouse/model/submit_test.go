package model

import (
	"testing"
	"time"

	cmnmodel "github.com/snowflake/erp/common/model"
)

// 这一层的唯一职责是"键名不改、值不错位"。
// 仓库 APP 读 submitQty/receiptQty/whId 这些键（Dart 取不到就 `?? 0`），
// 权威结构体读 quantity/actual_quantity/warehouse_id 这些列。
// 名字相近的字段（submitQty/receiptQty、quantity/actualQuantity、
// diffQty/discrepancyQuantity）一旦映射写串，编译器和键名清单都发现不了，
// 只会让 APP 上"送货数量"和"实收数量"互换 —— 所以下面逐对钉死。

func TestSubmitVOMapping_CriticalRenamePairs(t *testing.T) {
	submit := cmnmodel.OutboundSubmit{
		WarehouseID: 11, WarehouseName: "WH名",
		InboundReceiptID: 22, InboundReceiptNo: "IRN",
	}
	vo := SubmitToVO(submit)
	if vo.WhID != 11 {
		t.Errorf("warehouse_id 应映射到 whId，得到 %d", vo.WhID)
	}
	if vo.WhName != "WH名" {
		t.Errorf("warehouse_name 应映射到 whName，得到 %q", vo.WhName)
	}
	if vo.InboundOrderID != 22 {
		t.Errorf("inbound_receipt_id 应映射到 inboundOrderId，得到 %d", vo.InboundOrderID)
	}

	back := WhSubmitVO{WhID: 11, WhName: "WH名", InboundOrderID: 22}.ToSubmit()
	if back.WarehouseID != 11 || back.WarehouseName != "WH名" {
		t.Errorf("建单入参 whId/whName 未写回 warehouse_id/warehouse_name：%+v", back)
	}
	if back.InboundReceiptID != 22 {
		t.Errorf("建单入参 inboundOrderId 未写回 inbound_receipt_id：%+v", back)
	}

	detail := cmnmodel.OutboundSubmitDetail{
		MaterialCode: "M001", Specification: "20x30",
		Quantity: 100, ActualQuantity: 90, DiscrepancyQuantity: 10,
		ReplenishedQuantity: 5,
	}
	dvo := DetailToVO(detail)
	if dvo.MaterialNo != "M001" || dvo.Spec != "20x30" {
		t.Errorf("material_code/specification 应映射到 materialNo/spec，得到 %q/%q", dvo.MaterialNo, dvo.Spec)
	}
	// 这三个数字互不相同：任何两两互换都会被下面的断言抓到
	if dvo.SubmitQty != 100 || dvo.ReceiptQty != 90 || dvo.DiffQty != 10 || dvo.ReplenishedQty != 5 {
		t.Errorf("数量族错位：submitQty=%v receiptQty=%v diffQty=%v replenishedQuantity=%v",
			dvo.SubmitQty, dvo.ReceiptQty, dvo.DiffQty, dvo.ReplenishedQty)
	}

	dback := WhSubmitDetailVO{
		MaterialNo: "M001", Spec: "20x30",
		SubmitQty: 100, ReceiptQty: 90, DiffQty: 10, ReplenishedQty: 5,
	}.ToDetail()
	if dback.MaterialCode != "M001" || dback.Specification != "20x30" {
		t.Errorf("建单入参 materialNo/spec 未写回 material_code/specification：%+v", dback)
	}
	if dback.Quantity != 100 || dback.ActualQuantity != 90 ||
		dback.DiscrepancyQuantity != 10 || dback.ReplenishedQuantity != 5 {
		t.Errorf("建单方向数量族错位：quantity=%v actual_quantity=%v discrepancy_quantity=%v replenished_quantity=%v",
			dback.Quantity, dback.ActualQuantity, dback.DiscrepancyQuantity, dback.ReplenishedQuantity)
	}

	logs := cmnmodel.SubmitLog{
		OperationType: "确认送货", OperationContent: "内容", OperationTime: time.Now(),
	}
	lvo := LogToVO(logs)
	if lvo.OperateType != "确认送货" || lvo.OperateContent != "内容" || !lvo.OperateTime.Equal(logs.OperationTime) {
		t.Errorf("operation_* 应映射到 operateType/operateContent/operateTime，得到 %+v", lvo)
	}
}

// 往返一致性：VO 里所有被映射的字段，转成权威结构体再转回来必须原样。
// 只比对参与映射的字段（SubmitDate/TotalQuantity/TotalVariety/TotalWeight
// 与质检三键是调用处算出来的，不在映射范围内）。
func TestSubmitVORoundTrip(t *testing.T) {
	mark := time.Date(2026, 9, 13, 8, 30, 0, 0, time.UTC)
	date := mark
	src := WhSubmitVO{
		ID: 1, TenantID: 4, SubmitNo: "SD202609130001",
		SupplierID: 7, SupplierName: "供应商", PurchaseOrderID: 8, PurchaseOrderNo: "PO8",
		DeliveryDate:   &date,
		DeliveryNoteNo: "DN9", LicensePlate: "京A1", DriverName: "张某", DriverPhone: "138",
		Status:      cmnmodel.SubmitStatusReviewed,
		CheckStatus: cmnmodel.SubmitCheckHasDiff,
		CheckRemark: "核查备注", DiscrepancyCount: 3,
		WhID: 11, WhName: "WH名", ReviewRemark: "审核备注", InboundOrderID: 22,
		ParentSubmitID: 5, ReplenishStatus: cmnmodel.SubmitReplenishWriteOff,
		WriteOffType: "1", WriteOffRemark: "核销备注",
		Remark: "备注", DelFlag: "0",
		CreateTime: mark, UpdateTime: &mark, TotalAmount: 66.5,
		DetailList: []WhSubmitDetailVO{{
			ID: 2, SubmitID: 1, ParentDetailID: 9, MaterialID: 3,
			MaterialNo: "M", MaterialName: "物料", Spec: "S", Unit: "个",
			UnitWeight: 1.5, SubmitQty: 100, TotalWeight: 150, ReceiptQty: 90,
			DiffQty: 10, ReplenishedQty: 5, UnitPrice: 2.5, Amount: 250, Remark: "明细备注",
		}},
		LogList: []WhSubmitLogVO{{
			ID: 3, SubmitID: 1, SubmitNo: "SD1", OperateType: "T", OperateContent: "C",
			OldStatus: "1", NewStatus: "2", OperatorID: 6, OperatorName: "操作人", OperateTime: mark,
		}},
	}

	got := SubmitToVO(src.ToSubmit())

	// 关联数据不在映射范围内：SubmitToVO 永远不填 DetailList/LogList，
	// 由 handler 查完库用批量函数挂上去（见 GetSubmit）。这里把契约写死成断言，
	// 以后谁把明细塞进 SubmitToVO 导致 handler 再挂一次、出现两份，会被抓到。
	if got.DetailList != nil || got.LogList != nil {
		t.Errorf("SubmitToVO 不应自行装载关联数据：detailList=%v logList=%v", got.DetailList, got.LogList)
	}
	got.DetailList = DetailVOs(src.ToSubmit().DetailList)

	// 逐字段比对（不含调用处回填的那几个），漏映射的字段会以"零值 vs 原值"暴露
	checks := []struct {
		name      string
		want, got any
	}{
		{"id", src.ID, got.ID}, {"tenantId", src.TenantID, got.TenantID},
		{"submitNo", src.SubmitNo, got.SubmitNo},
		{"supplierId", src.SupplierID, got.SupplierID}, {"supplierName", src.SupplierName, got.SupplierName},
		{"purchaseOrderId", src.PurchaseOrderID, got.PurchaseOrderID},
		{"purchaseOrderNo", src.PurchaseOrderNo, got.PurchaseOrderNo},
		{"deliveryNoteNo", src.DeliveryNoteNo, got.DeliveryNoteNo},
		{"licensePlate", src.LicensePlate, got.LicensePlate},
		{"driverName", src.DriverName, got.DriverName}, {"driverPhone", src.DriverPhone, got.DriverPhone},
		{"status", src.Status, got.Status}, {"checkStatus", src.CheckStatus, got.CheckStatus},
		{"checkRemark", src.CheckRemark, got.CheckRemark},
		{"discrepancyCount", src.DiscrepancyCount, got.DiscrepancyCount},
		{"whId", src.WhID, got.WhID}, {"whName", src.WhName, got.WhName},
		{"reviewRemark", src.ReviewRemark, got.ReviewRemark},
		{"inboundOrderId", src.InboundOrderID, got.InboundOrderID},
		{"parentSubmitId", src.ParentSubmitID, got.ParentSubmitID},
		{"replenishStatus", src.ReplenishStatus, got.ReplenishStatus},
		{"writeOffType", src.WriteOffType, got.WriteOffType},
		{"writeOffRemark", src.WriteOffRemark, got.WriteOffRemark},
		{"remark", src.Remark, got.Remark}, {"delFlag", src.DelFlag, got.DelFlag},
		{"totalAmount", src.TotalAmount, got.TotalAmount},
		{"createTime", src.CreateTime, got.CreateTime},
	}
	for _, ck := range checks {
		if ck.want != ck.got {
			t.Errorf("主表往返丢/错位 %s: want %v got %v", ck.name, ck.want, ck.got)
		}
	}
	if src.DeliveryDate == nil || got.DeliveryDate == nil || !src.DeliveryDate.Equal(*got.DeliveryDate) {
		t.Errorf("deliveryDate 往返不等价：%v / %v", src.DeliveryDate, got.DeliveryDate)
	}
	if got.UpdateTime == nil || !mark.Equal(*got.UpdateTime) {
		t.Errorf("updateTime 往返不等价：%v", got.UpdateTime)
	}
	if len(got.DetailList) != 1 {
		t.Fatalf("明细往返后丢了行：%+v", got.DetailList)
	}
	d := got.DetailList[0]
	detailChecks := []struct {
		name      string
		want, got any
	}{
		{"id", src.DetailList[0].ID, d.ID}, {"submitId", src.DetailList[0].SubmitID, d.SubmitID},
		{"parentDetailId", src.DetailList[0].ParentDetailID, d.ParentDetailID},
		{"materialId", src.DetailList[0].MaterialID, d.MaterialID},
		{"materialNo", src.DetailList[0].MaterialNo, d.MaterialNo},
		{"materialName", src.DetailList[0].MaterialName, d.MaterialName},
		{"spec", src.DetailList[0].Spec, d.Spec}, {"unit", src.DetailList[0].Unit, d.Unit},
		{"unitWeight", src.DetailList[0].UnitWeight, d.UnitWeight},
		{"submitQty", src.DetailList[0].SubmitQty, d.SubmitQty},
		{"totalWeight", src.DetailList[0].TotalWeight, d.TotalWeight},
		{"receiptQty", src.DetailList[0].ReceiptQty, d.ReceiptQty},
		{"diffQty", src.DetailList[0].DiffQty, d.DiffQty},
		{"replenishedQuantity", src.DetailList[0].ReplenishedQty, d.ReplenishedQty},
		{"unitPrice", src.DetailList[0].UnitPrice, d.UnitPrice},
		{"amount", src.DetailList[0].Amount, d.Amount},
		{"remark", src.DetailList[0].Remark, d.Remark},
	}
	for _, ck := range detailChecks {
		if ck.want != ck.got {
			t.Errorf("明细往返丢/错位 %s: want %v got %v", ck.name, ck.want, ck.got)
		}
	}
	// 日志只出不进（建单不写日志），没有 VO→权威 的反向映射，
	// 正向逐字段已在 TestSubmitVOMapping_CriticalRenamePairs 里逐键比对过。
	if got.LogList != nil {
		t.Errorf("LogList 由 handler 装载，SubmitToVO 不应给出：%+v", got.LogList)
	}
}

// 批量函数不能给空输入返回 nil 以外的怪值，也不能漏行
func TestVOsBatchHelpers(t *testing.T) {
	if got := SubmitVOs(nil); len(got) != 0 {
		t.Errorf("SubmitVOs(nil) 应为空，得到 %v", got)
	}
	if got := DetailVOs(nil); len(got) != 0 {
		t.Errorf("DetailVOs(nil) 应为空，得到 %v", got)
	}
	if got := LogVOs(nil); len(got) != 0 {
		t.Errorf("LogVOs(nil) 应为空，得到 %v", got)
	}
	list := []cmnmodel.OutboundSubmit{{ID: 1}, {ID: 2}, {ID: 3}}
	if got := SubmitVOs(list); len(got) != 3 || got[2].ID != 3 {
		t.Errorf("SubmitVOs 漏行或错位：%+v", got)
	}
}
