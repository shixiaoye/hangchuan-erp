package model

import (
	"reflect"
	"testing"
)

// 本文件钉住 t_purchase_order_log 权威定义的**响应契约**（11 键）与 operator_id 指针语义。
// purchase 的 PurchaseOrder.Logs 关联会把日志 dump 进 PC 订单详情响应，客户端按 key 取值；
// supplier 只写不 dump。helper 复用同包 material_test.go。

func TestContract_PurchaseOrderLogKeys(t *testing.T) {
	// 11 个键 = t_purchase_order_log 的 11 列，全部具名（无 json:"-"）。
	assertKeyContract(t, "PurchaseOrderLog", PurchaseOrderLog{}, []string{
		"id", "orderId", "orderNo", "operationType", "operationContent",
		"oldStatus", "newStatus", "operatorId", "operatorName", "operationTime",
		"remark",
	})
}

// TestPurchaseOrderLogAuthority_OperatorIDIsPointer 钉住 §坑1：operator_id 可空（DB 实测有 NULL 行），
// 必须 *int64。非指针会把"没记操作人"伪造成 0 覆盖真实 NULL。两侧此前已统一为指针，此处防回退。
func TestPurchaseOrderLogAuthority_OperatorIDIsPointer(t *testing.T) {
	f, ok := reflect.TypeOf(PurchaseOrderLog{}).FieldByName("OperatorID")
	if !ok {
		t.Fatal("PurchaseOrderLog 缺少 OperatorID 字段")
	}
	if f.Type.Kind() != reflect.Ptr {
		t.Errorf("PurchaseOrderLog.OperatorID 必须是指针（*int64）以保留 NULL，实际 %s", f.Type.Kind())
	}
}

// TestPurchaseOrderLogAuthority_FieldCount 钉住列数：11 列一一对应。
func TestPurchaseOrderLogAuthority_FieldCount(t *testing.T) {
	if n := reflect.TypeOf(PurchaseOrderLog{}).NumField(); n != 11 {
		t.Errorf("PurchaseOrderLog 字段数应为 11（对照 t_purchase_order_log 列数），实际 %d", n)
	}
}
