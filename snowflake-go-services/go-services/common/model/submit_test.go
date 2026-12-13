package model

import (
	"reflect"
	"strings"
	"testing"
)

// 状态机测试的作用不是"覆盖一下"，而是钉住这次合并的等价性：
// 转移表是从 warehouse 原来散在 handler 里的 if 分支抄出来的，
// 一旦有人往表里多加一条放行，或者改了 CanConfirmInbound 的口径，
// 下面这几条断言会立刻炸——因为原 handler 的分支条件是逐条对照写死的。

func TestSubmitTransitions_MatchLegacyHandlerBranches(t *testing.T) {
	// legacy = 改造前 handler 里实际放行的组合（含"再次确认仍有差异"的 4→4）
	legacy := []struct{ from, to, where string }{
		{SubmitStatusPendingConfirm, SubmitStatusConfirmed, "ConfirmSubmit：仅 status=0 可确认"},
		{SubmitStatusConfirmed, SubmitStatusReviewed, "ReviewSubmit 通过"},
		{SubmitStatusConfirmed, SubmitStatusRejected, "ReviewSubmit 驳回"},
		{SubmitStatusReviewed, SubmitStatusInbound, "ConfirmAndInbound 无差异"},
		{SubmitStatusReviewed, SubmitStatusDiscrepancy, "ConfirmAndInbound 有差异"},
		{SubmitStatusDiscrepancy, SubmitStatusInbound, "差异处理完 / 核销关闭"},
		{SubmitStatusDiscrepancy, SubmitStatusDiscrepancy, "再次确认仍有差异"},
	}
	for _, tr := range legacy {
		if !CanTransit(tr.from, tr.to) {
			t.Errorf("转移 %s>%s 原本放行（%s），现在被拒 —— 合并把功能改小了", tr.from, tr.to, tr.where)
		}
	}
	// 反方向：表里不能多出 legacy 没有的放行
	allowed := make(map[string]bool, len(legacy))
	for _, tr := range legacy {
		allowed[tr.from+">"+tr.to] = true
	}
	for k := range submitTransitions {
		if !allowed[k] {
			t.Errorf("转移 %s 是这次合并新引入的放行，未经确认", k)
		}
	}
}

func TestCanTransit_UnknownStatusRejected(t *testing.T) {
	// 脏数据（历史行可能是空串或意料外的值）一律拒绝，不能因为查表 miss 就放行
	for _, from := range []string{"", "5", "x", "00"} {
		if CanTransit(from, SubmitStatusInbound) {
			t.Errorf("未知状态 %q 竟然允许转移到 3", from)
		}
	}
}

func TestCanConfirmInbound_EquivalentToLegacyStatusCheck(t *testing.T) {
	// 原 handler 写的是 `status == "2" || status == "4"`，收敛后必须完全等价
	for _, s := range []string{SubmitStatusPendingConfirm, SubmitStatusConfirmed, SubmitStatusReviewed,
		SubmitStatusInbound, SubmitStatusDiscrepancy, SubmitStatusRejected, "", "8"} {
		want := s == SubmitStatusReviewed || s == SubmitStatusDiscrepancy
		if got := CanConfirmInbound(s); got != want {
			t.Errorf("CanConfirmInbound(%q) = %v，原口径应为 %v", s, got, want)
		}
	}
}

func TestSubmitStatusValues_MatchDBCharColumn(t *testing.T) {
	// 状态在库里是 char(1)，常量值必须是单字符；改成多字符会静默截断
	for name, v := range map[string]string{
		"SubmitStatusPendingConfirm": SubmitStatusPendingConfirm,
		"SubmitStatusConfirmed":      SubmitStatusConfirmed,
		"SubmitStatusReviewed":       SubmitStatusReviewed,
		"SubmitStatusInbound":        SubmitStatusInbound,
		"SubmitStatusDiscrepancy":    SubmitStatusDiscrepancy,
		"SubmitStatusRejected":       SubmitStatusRejected,
		"SubmitCheckUnchecked":       SubmitCheckUnchecked,
		"SubmitCheckNoDiff":          SubmitCheckNoDiff,
		"SubmitCheckHasDiff":         SubmitCheckHasDiff,
		"SubmitReplenishNone":        SubmitReplenishNone,
		"SubmitReplenishPending":     SubmitReplenishPending,
		"SubmitReplenishDone":        SubmitReplenishDone,
		"SubmitReplenishWriteOff":    SubmitReplenishWriteOff,
		"SubmitReplenishWrittenOff":  SubmitReplenishWrittenOff,
	} {
		if len(v) != 1 {
			t.Errorf("%s = %q，长度 %d，char(1) 列会被截断", name, v, len(v))
		}
	}
}

func TestSubmitTableNames(t *testing.T) {
	// 三张表名是两侧共用的物理事实，写错就是读写两张不同的表
	if got := (OutboundSubmit{}).TableName(); got != "t_supplier_outbound_submit" {
		t.Errorf("TableName = %q", got)
	}
	if got := (OutboundSubmitDetail{}).TableName(); got != "t_supplier_outbound_submit_detail" {
		t.Errorf("TableName = %q", got)
	}
	if got := (SubmitLog{}).TableName(); got != "t_supplier_submit_log" {
		t.Errorf("TableName = %q", got)
	}
}

// TestContract_SupplierSideKeys 钉住供应商 APP 的响应键名。
// supplier 侧 handler 直接序列化这三个结构体本身（没有投影层），所以权威定义
// 的 json 标签就是客户端契约；Dart 取不到键不报错，只会 `?? 0` 静默显示零。
// 下面三份清单是 Phase 1 合并前从旧 supplier 定义里逐列抓下来的（41/27/10）。
// 要改这里的任何一个名字，得先确认供应商 APP 已发版改完取值。
func TestContract_SupplierSideKeys(t *testing.T) {
	cases := []struct {
		label string
		v     any
		want  []string
	}{
		{"OutboundSubmit", OutboundSubmit{}, []string{
			"id", "tenantId", "submitNo", "supplierId", "supplierName",
			"purchaseOrderId", "purchaseOrderNo", "warehouseId", "warehouseName",
			"deliveryNoteNo", "deliveryDate", "licensePlate", "driverName", "driverPhone",
			"totalAmount", "imageUrl", "status", "checkStatus", "checkTime", "checkerId",
			"checkerName", "checkRemark", "discrepancyCount", "reviewerId", "reviewerName",
			"reviewTime", "reviewRemark", "inboundReceiptId", "inboundReceiptNo",
			"parentSubmitId", "replenishStatus", "writeOffType", "writeOffRemark",
			"writeOffTime", "remark", "delFlag", "createBy", "createTime", "updateBy",
			"updateTime", "detailList",
		}},
		{"OutboundSubmitDetail", OutboundSubmitDetail{}, []string{
			"id", "submitId", "parentDetailId", "materialId", "materialCode",
			"materialName", "specification", "length", "materialType", "quantity",
			"totalWeight", "actualQuantity", "discrepancyQuantity", "discrepancyType",
			"discrepancyRemark", "checkStatus", "replenishQuantity", "replenishedQuantity",
			"unit", "unitWeight", "unitPrice", "amount", "categoryId", "categoryName",
			"remark", "createBy", "createTime",
		}},
		{"SubmitLog", SubmitLog{}, []string{
			"id", "submitId", "submitNo", "operationType", "operationContent",
			"oldStatus", "newStatus", "operatorId", "operatorName", "operationTime",
		}},
	}
	for _, c := range cases {
		typ := reflect.TypeOf(c.v)
		got := make([]string, 0, typ.NumField())
		for i := 0; i < typ.NumField(); i++ {
			tag := typ.Field(i).Tag.Get("json")
			if tag == "" || tag == "-" {
				continue
			}
			name, _, _ := strings.Cut(tag, ",")
			got = append(got, name)
		}
		if strings.Join(got, ",") != strings.Join(c.want, ",") {
			t.Errorf("%s 的供应商端契约变了（键名或顺序）\n want: %s\n  got: %s",
				c.label, strings.Join(c.want, ","), strings.Join(got, ","))
		}
	}
}
