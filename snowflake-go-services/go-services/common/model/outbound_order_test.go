package model

import (
	"reflect"
	"strings"
	"testing"
)

// 本文件钉住 t_outbound_order(_detail/_log) 权威定义的响应契约。
// warehouse PC 出库页直接 dump 这三个模型（按 key 取值），production related-outbounds 亦复用主表别名。
// 权威是 warehouse 定义逐字搬运，故这里钉的就是 warehouse 现网键集——任何 json 改动都会静默改变 PC 显示。
// helper（declaredJSONKeys/wireJSONKeys/assertKeyContract）复用同包 material_test.go。

// TestContract_OutboundOrderKeys 钉主表键序。
// 有 2 个 omitempty 非表字段（detailList/logList）：零值 marshal 时缺席，故声明键序(28) 与零值线上键序(26) 不等，分两态钉。
// cancelReason 虽是 gorm:"-" 非表列，但 json 未带 omitempty → 零值也在响应里（warehouse 现网即如此，不能改）。
func TestContract_OutboundOrderKeys(t *testing.T) {
	declared := declaredJSONKeys(t, OutboundOrder{})
	wantDeclared := []string{
		"id", "tenantId", "outboundNo", "whId", "whName", "outboundType", "outboundDate",
		"productionOrderId", "productionOrderNo", "totalQuantity", "totalVariety", "status",
		"applicantId", "applicantName", "reviewerId", "reviewerName", "reviewTime", "reviewRemark",
		"outboundPersonId", "outboundPersonName", "outboundTime", "cancelReason", "remark",
		"delFlag", "createTime", "updateTime", "detailList", "logList",
	}
	if got := strings.Join(declared, ","); got != strings.Join(wantDeclared, ",") {
		t.Errorf("OutboundOrder 声明键序与契约不符\n  契约: %s\n  实际: %s", strings.Join(wantDeclared, ","), got)
	}

	wire := wireJSONKeys(t, OutboundOrder{})
	wantWire := wantDeclared[:len(wantDeclared)-2] // 去掉 detailList/logList
	if got := strings.Join(wire, ","); got != strings.Join(wantWire, ",") {
		t.Errorf("OutboundOrder 零值序列化键序不符（detailList/logList 应缺席、cancelReason 应在）\n  期望: %s\n  实际: %s", strings.Join(wantWire, ","), got)
	}
}

// TestContract_OutboundOrderDetailKeys 钉明细键序：16 键（warehouse 现网名，如 materialNo/spec/requiredQty/actualQty）。
func TestContract_OutboundOrderDetailKeys(t *testing.T) {
	assertKeyContract(t, "OutboundOrderDetail", OutboundOrderDetail{}, []string{
		"id", "outboundId", "outboundNo", "materialId", "bomDetailId", "componentCode", "materialNo",
		"materialName", "spec", "unit", "unitWeight", "totalWeight", "requiredQty", "actualQty",
		"stockLocation", "remark",
	})
}

// TestContract_OutboundOrderLogKeys 钉日志键序：10 键。
func TestContract_OutboundOrderLogKeys(t *testing.T) {
	assertKeyContract(t, "OutboundOrderLog", OutboundOrderLog{}, []string{
		"id", "outboundId", "outboundNo", "operateType", "operateContent", "oldStatus", "newStatus",
		"operatorId", "operatorName", "operateTime",
	})
}

// TestOutboundOrderAuthority_NonColumnFields 钉非表列：DetailList/LogList 是 gorm:"-"&omitempty，
// cancelReason 是 gorm:"-" 但无 omitempty（会进响应）。若哪天被当成正文列或改 omitempty，warehouse dump 形态会变。
func TestOutboundOrderAuthority_NonColumnFields(t *testing.T) {
	rt := reflect.TypeOf(OutboundOrder{})
	for _, name := range []string{"DetailList", "LogList"} {
		f, ok := rt.FieldByName(name)
		if !ok {
			t.Fatalf("OutboundOrder 缺少 %s 字段", name)
		}
		if f.Tag.Get("gorm") != "-" {
			t.Errorf(`OutboundOrder.%s 必须是 gorm:"-"（手工装载），实际 %q`, name, f.Tag.Get("gorm"))
		}
		if !strings.Contains(f.Tag.Get("json"), "omitempty") {
			t.Errorf(`OutboundOrder.%s 的 json 应带 omitempty，实际 %q`, name, f.Tag.Get("json"))
		}
	}
	if f, ok := rt.FieldByName("CancelReason"); !ok || f.Tag.Get("gorm") != "-" || strings.Contains(f.Tag.Get("json"), "omitempty") {
		t.Errorf(`OutboundOrder.CancelReason 应为 gorm:"-" 且 json 不带 omitempty（现网会输出该键），实际 gorm=%q json=%q`, f.Tag.Get("gorm"), f.Tag.Get("json"))
	}
}

// TestOutboundOrderAuthority_FieldCount 钉字段数：主表 24 列映射 + cancelReason + 2 关联 = 28；明细 16；日志 10。
func TestOutboundOrderAuthority_FieldCount(t *testing.T) {
	if n := reflect.TypeOf(OutboundOrder{}).NumField(); n != 28 {
		t.Errorf("OutboundOrder 字段数应为 28，实际 %d", n)
	}
	if n := reflect.TypeOf(OutboundOrderDetail{}).NumField(); n != 16 {
		t.Errorf("OutboundOrderDetail 字段数应为 16，实际 %d", n)
	}
	if n := reflect.TypeOf(OutboundOrderLog{}).NumField(); n != 10 {
		t.Errorf("OutboundOrderLog 字段数应为 10，实际 %d", n)
	}
}
