package model

import (
	"reflect"
	"strings"
	"testing"
)

// 客户端契约冻结测试。
//
// 仓库 APP（Flutter）是按 JSON 键名取值的，取不到不报错、只会 `?? 0` 静默显示零，
// 所以这几个 VO 的键名和顺序就是**契约**：改任何一个键名都等于让现网旧版本 APP 少一个字段。
// 这份清单来自 Phase 1 合并前对旧模型的逐列抓取（旧定义见 git HEAD 之前的
// services/warehouse/model/submit.go），当时还额外用 HTTP 快照确认过响应体逐字节相同。
//
// 顺序也钉住：Go 的 json 编码按字段声明顺序输出，重排声明会让响应体字节序变化
// （键集合相同、但 diff 工具会报，客户端不受影响 —— 钉住是为了让"我只改了顺序"这种
// 变更在 review 时必须被显式承认，而不是混在其他改动里看不见）。

func jsonKeysInOrder(v any) []string {
	typ := reflect.TypeOf(v)
	out := make([]string, 0, typ.NumField())
	for i := 0; i < typ.NumField(); i++ {
		tag := typ.Field(i).Tag.Get("json")
		if tag == "" || tag == "-" {
			continue
		}
		name, _, _ := strings.Cut(tag, ",")
		if name == "" {
			continue
		}
		out = append(out, name)
	}
	return out
}

func assertKeyContract(t *testing.T, label string, v any, want []string) {
	t.Helper()
	got := jsonKeysInOrder(v)
	if strings.Join(got, ",") != strings.Join(want, ",") {
		t.Errorf("%s 的 JSON 契约变了（键名或顺序）\n want: %s\n  got: %s",
			label, strings.Join(want, ","), strings.Join(got, ","))
	}
}

func TestContract_WhSubmitVO(t *testing.T) {
	assertKeyContract(t, "WhSubmitVO", WhSubmitVO{}, []string{
		"id", "tenantId", "submitNo", "supplierId", "supplierName",
		"purchaseOrderId", "purchaseOrderNo", "deliveryDate", "deliveryNoteNo",
		"licensePlate", "driverName", "driverPhone", "submitDate", "status",
		"checkStatus", "checkRemark", "discrepancyCount", "totalQuantity",
		"totalVariety", "whId", "whName", "reviewRemark", "inboundOrderId",
		"parentSubmitId", "replenishStatus", "writeOffType", "writeOffRemark",
		"remark", "delFlag", "createTime", "updateTime",
		"detailList", "logList", "totalAmount", "totalWeight",
	})
}

func TestContract_WhSubmitDetailVO(t *testing.T) {
	assertKeyContract(t, "WhSubmitDetailVO", WhSubmitDetailVO{}, []string{
		"id", "submitId", "parentDetailId", "submitNo", "materialId",
		"materialNo", "materialName", "spec", "unit", "unitWeight",
		"submitQty", "totalWeight", "receiptQty", "diffQty", "replenishedQuantity",
		"unitPrice", "amount", "remark", "qualifiedQty", "unqualifiedQty",
		"unqualifiedReason",
	})
}

func TestContract_WhSubmitLogVO(t *testing.T) {
	assertKeyContract(t, "WhSubmitLogVO", WhSubmitLogVO{}, []string{
		"id", "submitId", "submitNo", "operateType", "operateContent",
		"oldStatus", "newStatus", "operatorId", "operatorName", "operateTime",
	})
}
