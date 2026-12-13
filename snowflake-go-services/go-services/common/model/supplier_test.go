package model

import (
	"encoding/json"
	"reflect"
	"strings"
	"testing"
)

// 本文件钉住 t_supplier 权威定义的**响应契约**（键集合 + 顺序）与几处易踩的列语义。
// purchase 管理端列表/详情直接 dump 该模型，客户端按 key 取值，改一个 json 标签不会报错，
// 只会让对应字段静默消失，所以固化成测试。helper（declaredJSONKeys/wireJSONKeys/
// assertKeyContract）复用同包 material_test.go。

func TestContract_SupplierKeys(t *testing.T) {
	// 48 个键 = t_supplier 49 列去掉 password（json:"-"，凭据只写不读）。
	// 合并采用 purchase 侧定义，两侧原本键名一致（都按列名转 camelCase），故契约不变。
	assertKeyContract(t, "Supplier", Supplier{}, []string{
		"id", "tenantId", "supplierCode", "supplierName", "account",
		"accountStatus", "lastLoginTime", "lastLoginIp", "pwdUpdateDate", "loginFailCount",
		"lockTime", "openid", "unionid", "wechatBoundStatus", "wechatBoundTime",
		"contactPerson", "contactPhone", "contactMobile", "contactEmail", "contactAddress",
		"province", "city", "district", "bankName", "bankAccount", "bankAccountName",
		"taxNumber", "businessLicense", "mainProducts", "cooperationStatus", "creditLevel",
		"creditScore", "paymentTerms", "deliveryCycle", "settlementMethod", "qualityLevel",
		"serviceLevel", "cooperationStartDate", "cooperationEndDate", "attachmentUrls",
		"sortOrder", "status", "delFlag", "createBy", "createTime", "updateBy", "updateTime",
		"remark",
	})
}

// TestSupplierAuthority_PasswordHidden 钉住 §坑3：password（bcrypt 哈希）绝不能进响应。
// 谁把它从 json:"-" 改回具名键，等于把凭据公开给采购端列表/详情。
func TestSupplierAuthority_PasswordHidden(t *testing.T) {
	f, ok := reflect.TypeOf(Supplier{}).FieldByName("Password")
	if !ok {
		t.Fatal("Supplier 缺少 Password 字段")
	}
	if tag := f.Tag.Get("json"); tag != "-" {
		t.Errorf(`Supplier.Password 的 json 标签必须是 "-"（凭据只写不读），实际 %q`, tag)
	}
	b, err := json.Marshal(Supplier{})
	if err != nil {
		t.Fatalf("marshal 失败: %v", err)
	}
	if strings.Contains(string(b), "password") {
		t.Errorf("序列化结果仍包含 password 键，凭据已泄露: %s", string(b))
	}
}

// TestSupplierAuthority_DeliveryCycleIsPointer 钉住 §坑1：delivery_cycle 可空（DB 有 NULL 行），
// 必须 *int。改回非指针 int 会把 NULL 读成 0 再写回，覆盖真实"未设置"。
func TestSupplierAuthority_DeliveryCycleIsPointer(t *testing.T) {
	f, ok := reflect.TypeOf(Supplier{}).FieldByName("DeliveryCycle")
	if !ok {
		t.Fatal("Supplier 缺少 DeliveryCycle 字段")
	}
	if f.Type.Kind() != reflect.Ptr {
		t.Errorf("Supplier.DeliveryCycle 必须是指针（*int）以保留 NULL 三态，实际 %s", f.Type.Kind())
	}
}

// TestSupplierAuthority_FieldCount 钉住列数：49 列一一对应，增删字段必须同步 DB schema 与本测试。
func TestSupplierAuthority_FieldCount(t *testing.T) {
	if n := reflect.TypeOf(Supplier{}).NumField(); n != 49 {
		t.Errorf("Supplier 字段数应为 49（对照 t_supplier 列数），实际 %d", n)
	}
}
