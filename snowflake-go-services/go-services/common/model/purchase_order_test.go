package model

import (
	"reflect"
	"strings"
	"testing"
)

// 本文件钉住 t_purchase_order / t_purchase_order_detail 权威定义的**响应契约**（键集合 + 顺序）
// 与几处易踩的列语义。purchase 管理端与供应商 APP 都直接 dump 这两个模型、按 key 取值，
// 改一个 json 标签不会报错，只会让对应字段静默消失，所以固化成测试。
// helper（declaredJSONKeys/wireJSONKeys/assertKeyContract）复用同包 material_test.go。

// PurchaseOrder 有 4 个 omitempty 字段（detailList/logs/purchaserName/purchaserPhone）：
// 零值 marshal 时它们缺席，故声明键序（35）与零值线上键序（31）不等，不能直接套 assertKeyContract，
// 这里分别钉两态。
func TestContract_PurchaseOrderKeys(t *testing.T) {
	// 声明态全序：31 个真实列 + 4 个非表字段，相对合并前只新增 orderType（+ purchaser* 可选）。
	declared := declaredJSONKeys(t, PurchaseOrder{})
	wantDeclared := []string{
		"id", "tenantId", "orderNo", "orderType", "purchaseRequestId", "supplierId", "supplierName",
		"orderDate", "expectedDeliveryDate", "actualDeliveryDate", "totalAmount", "paymentMethod",
		"paymentTerms", "deliveryAddress", "contactPerson", "contactPhone", "status", "reviewerId",
		"reviewerName", "reviewTime", "reviewRemark", "cancelReason", "cancelBy", "cancelTime",
		"attachmentUrls", "delFlag", "createBy", "createTime", "updateBy", "updateTime", "remark",
		"detailList", "logs", "purchaserName", "purchaserPhone",
	}
	if got := strings.Join(declared, ","); got != strings.Join(wantDeclared, ",") {
		t.Errorf("PurchaseOrder 声明键序与契约不符\n  契约: %s\n  实际: %s", strings.Join(wantDeclared, ","), got)
	}

	// 零值序列化态：4 个 omitempty 字段缺席，其余 31 列全在（含 orderType/createTime/updateTime）。
	wire := wireJSONKeys(t, PurchaseOrder{})
	wantWire := wantDeclared[:len(wantDeclared)-4] // 去掉 detailList/logs/purchaserName/purchaserPhone
	if got := strings.Join(wire, ","); got != strings.Join(wantWire, ",") {
		t.Errorf("PurchaseOrder 零值序列化键序不符（omitempty 字段应缺席）\n  期望: %s\n  实际: %s", strings.Join(wantWire, ","), got)
	}
}

func TestContract_PurchaseOrderItemKeys(t *testing.T) {
	// 21 键 = t_purchase_order_detail 的 21 个真实列，逐列对过 information_schema。
	// 采 purchase 侧定义（含 createTime/updateTime）；supplier 改别名后明细响应随之多出这两键（宽松解码忽略）。
	assertKeyContract(t, "PurchaseOrderItem", PurchaseOrderItem{}, []string{
		"id", "orderId", "materialId", "materialName", "specification", "materialLength",
		"unitWeight", "totalWeight", "materialType", "unit", "orderQuantity", "receivedQuantity",
		"pendingQuantity", "unitPrice", "amount", "deliveryStatus", "expectedDeliveryDate",
		"actualDeliveryDate", "createTime", "updateTime", "remark",
	})
}

// TestPurchaseOrderAuthority_PointerNullableColumns 钉 §坑1：purchase_request_id/reviewer_id 有 NULL 行，
// 必须 *int64。改回非指针会把"未设置"读成 0 再写回覆盖真实 NULL（supplier 旧定义正是非指针，是错的）。
func TestPurchaseOrderAuthority_PointerNullableColumns(t *testing.T) {
	rt := reflect.TypeOf(PurchaseOrder{})
	for _, name := range []string{"PurchaseRequestID", "ReviewerID"} {
		f, ok := rt.FieldByName(name)
		if !ok {
			t.Fatalf("PurchaseOrder 缺少 %s 字段", name)
		}
		if f.Type.Kind() != reflect.Ptr {
			t.Errorf("PurchaseOrder.%s 必须是指针（*int64）以保留 NULL 三态，实际 %s", name, f.Type.Kind())
		}
	}
}

// TestPurchaseOrderAuthority_OrderTypeExposed 钉住 order_type 是真实列且必须进响应：
// supplier 读 po.OrderType、供应商 APP 显示它；purchase 旧定义漏映射，合并不能把它弄丢。
func TestPurchaseOrderAuthority_OrderTypeExposed(t *testing.T) {
	f, ok := reflect.TypeOf(PurchaseOrder{}).FieldByName("OrderType")
	if !ok {
		t.Fatal("PurchaseOrder 缺少 OrderType 字段（supplier 侧依赖它，且它是 DB 真实列）")
	}
	if f.Tag.Get("json") != "orderType" {
		t.Errorf(`PurchaseOrder.OrderType 的 json 标签应为 "orderType"，实际 %q`, f.Tag.Get("json"))
	}
	if !strings.Contains(f.Tag.Get("gorm"), "column:order_type") {
		t.Errorf(`PurchaseOrder.OrderType 应映射真实列 order_type，实际 gorm=%q`, f.Tag.Get("gorm"))
	}
}

// TestPurchaseOrderAuthority_AssociationsAreNotColumns 钉 §坑3：detailList/logs/purchaserName/purchaserPhone
// 都是非表字段（gorm:"-"）且 omitempty，零值不污染响应；若哪天被当成正文列或去掉 omitempty，dump 形态会变。
func TestPurchaseOrderAuthority_AssociationsAreNotColumns(t *testing.T) {
	rt := reflect.TypeOf(PurchaseOrder{})
	for _, name := range []string{"DetailList", "Logs", "PurchaserName", "PurchaserPhone"} {
		f, ok := rt.FieldByName(name)
		if !ok {
			t.Fatalf("PurchaseOrder 缺少 %s 字段", name)
		}
		if f.Tag.Get("gorm") != "-" {
			t.Errorf(`PurchaseOrder.%s 必须是 gorm:"-"（非表列、手工装载/填充），实际 %q`, name, f.Tag.Get("gorm"))
		}
		if !strings.Contains(f.Tag.Get("json"), "omitempty") {
			t.Errorf(`PurchaseOrder.%s 的 json 应带 omitempty（未装载时不进响应），实际 %q`, name, f.Tag.Get("json"))
		}
	}
}

// TestPurchaseOrderAuthority_FieldCount 钉住字段数：31 列 + 4 非表字段 = 35，增删字段须同步 DB schema 与本测试。
func TestPurchaseOrderAuthority_FieldCount(t *testing.T) {
	if n := reflect.TypeOf(PurchaseOrder{}).NumField(); n != 35 {
		t.Errorf("PurchaseOrder 字段数应为 35（31 真实列 + detailList/logs/purchaserName/purchaserPhone），实际 %d", n)
	}
	if n := reflect.TypeOf(PurchaseOrderItem{}).NumField(); n != 21 {
		t.Errorf("PurchaseOrderItem 字段数应为 21（对照 t_purchase_order_detail 列数），实际 %d", n)
	}
}
