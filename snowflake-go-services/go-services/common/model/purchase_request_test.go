package model

import (
	"reflect"
	"strings"
	"testing"
)

// 本文件钉住 t_purchase_request / t_purchase_request_detail 权威定义的响应契约与列语义。
// purchase 管理端列表/详情直接 dump PurchaseRequest（按 key 取值），改一个 json 标签不报错、只会静默掉字段。
// production 服务也写这张主表但从不 dump 整个结构体，故其消费面是字段读写、非响应键。
// helper（declaredJSONKeys/wireJSONKeys/assertKeyContract）复用同包 material_test.go。

// TestContract_PurchaseRequestKeys 钉 PurchaseRequest 键序。
// 有 1 个 omitempty 字段（detailList）：零值 marshal 时缺席，故声明键序(36) 与零值线上键序(35) 不等，分两态钉。
func TestContract_PurchaseRequestKeys(t *testing.T) {
	declared := declaredJSONKeys(t, PurchaseRequest{})
	wantDeclared := []string{
		"id", "tenantId", "requestNo", "bomId", "bomNo", "productionOrderId", "productionOrderNo",
		"warehouseId", "requestType", "applicantId", "applicantName", "applicationDate", "department",
		"priority", "requiredDate", "totalItems", "totalQuantity", "estimatedAmount", "status",
		"reviewerId", "reviewerName", "reviewTime", "reviewRemark", "buyerId", "buyerName",
		"purchaseContact", "purchaseContactPhone", "purchaseStartTime", "purchaseCompleteTime",
		"remark", "createBy", "createTime", "updateBy", "updateTime", "delFlag", "detailList",
	}
	if got := strings.Join(declared, ","); got != strings.Join(wantDeclared, ",") {
		t.Errorf("PurchaseRequest 声明键序与契约不符\n  契约: %s\n  实际: %s", strings.Join(wantDeclared, ","), got)
	}

	// 零值序列化态：detailList（omitempty）缺席，其余 35 个真实列全在。
	wire := wireJSONKeys(t, PurchaseRequest{})
	wantWire := wantDeclared[:len(wantDeclared)-1]
	if got := strings.Join(wire, ","); got != strings.Join(wantWire, ",") {
		t.Errorf("PurchaseRequest 零值序列化键序不符（detailList 应缺席）\n  期望: %s\n  实际: %s", strings.Join(wantWire, ","), got)
	}
}

// TestContract_PurchaseRequestItemKeys 钉明细键序：25 键 = t_purchase_request_detail 的 25 个真实列（无 omitempty）。
func TestContract_PurchaseRequestItemKeys(t *testing.T) {
	assertKeyContract(t, "PurchaseRequestItem", PurchaseRequestItem{}, []string{
		"id", "requestId", "requestNo", "materialId", "materialCode", "materialName", "specification",
		"length", "materialType", "unitWeight", "unit", "requiredQuantity", "currentStock",
		"shortageQuantity", "totalWeight", "estimatedPrice", "estimatedAmount", "suggestedSupplier",
		"purchaseQuantity", "actualPrice", "actualAmount", "receivedQuantity", "status", "remark", "sortOrder",
	})
}

// TestPurchaseRequestAuthority_PointerNullableColumns 钉合并的核心动因：
// bom_id/production_order_id/warehouse_id/applicant_id/reviewer_id/buyer_id 都是可空 bigint，必须 *int64。
// production 旧定义把它们写成非指针 int64，"未设置"会读成 0 再写回覆盖真实 NULL（存量里 NULL 与 0 混杂正是两份定义造成）。
func TestPurchaseRequestAuthority_PointerNullableColumns(t *testing.T) {
	rt := reflect.TypeOf(PurchaseRequest{})
	for _, name := range []string{"BomID", "ProductionOrderID", "WarehouseID", "ApplicantID", "ReviewerID", "BuyerID"} {
		f, ok := rt.FieldByName(name)
		if !ok {
			t.Fatalf("PurchaseRequest 缺少 %s 字段", name)
		}
		if f.Type.Kind() != reflect.Ptr {
			t.Errorf("PurchaseRequest.%s 必须是指针（*int64）以保留 NULL 三态，实际 %s", name, f.Type.Kind())
		}
	}
}

// TestPurchaseRequestAuthority_FieldCount 钉字段数：35 列 + detailList = 36；明细 25 列。增删须同步 DB schema 与本测试。
func TestPurchaseRequestAuthority_FieldCount(t *testing.T) {
	if n := reflect.TypeOf(PurchaseRequest{}).NumField(); n != 36 {
		t.Errorf("PurchaseRequest 字段数应为 36（35 真实列 + detailList），实际 %d", n)
	}
	if n := reflect.TypeOf(PurchaseRequestItem{}).NumField(); n != 25 {
		t.Errorf("PurchaseRequestItem 字段数应为 25（对照 t_purchase_request_detail 列数），实际 %d", n)
	}
}

// TestPurchaseRequestAuthority_DetailListNotLoadedByGorm 钉 detailList 非表列、带 omitempty：
// 两侧都手工 Find 装载明细，未装载时不应污染响应。
func TestPurchaseRequestAuthority_DetailListNotLoadedByGorm(t *testing.T) {
	f, ok := reflect.TypeOf(PurchaseRequest{}).FieldByName("DetailList")
	if !ok {
		t.Fatal("PurchaseRequest 缺少 DetailList 字段")
	}
	if !strings.Contains(f.Tag.Get("json"), "omitempty") {
		t.Errorf(`PurchaseRequest.DetailList 的 json 应带 omitempty，实际 %q`, f.Tag.Get("json"))
	}
}
