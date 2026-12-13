package model

import (
	"encoding/json"
	"reflect"
	"regexp"
	"strings"
	"testing"
)

// 本文件钉住 t_material 权威定义与读投影的**响应契约**（键集合 + 顺序）。
// 客户端（PC 管理端、业务/采购/生产 APP）都是按 key 取值，改一个 json 标签不会报错，
// 只会让对应页面静默显示空/0，所以把它固化成测试而不是靠人工比对。

var jsonKeyRe = regexp.MustCompile(`"([A-Za-z0-9_]+)":`)

// declaredJSONKeys 按声明顺序取 json 键；内嵌且不带 tag 的结构体按 encoding/json 的规则平铺展开。
func declaredJSONKeys(t *testing.T, v any) []string {
	t.Helper()
	rt := reflect.TypeOf(v)
	if rt.Kind() != reflect.Struct {
		t.Fatalf("期望结构体，得到 %s", rt.Kind())
	}
	var keys []string
	add := func(f reflect.StructField) {
		tag := f.Tag.Get("json")
		if tag == "" || tag == "-" {
			return
		}
		name, _, _ := strings.Cut(tag, ",")
		if name != "" {
			keys = append(keys, name)
		}
	}
	for i := 0; i < rt.NumField(); i++ {
		f := rt.Field(i)
		if f.Anonymous && f.Tag.Get("json") == "" {
			for j := 0; j < f.Type.NumField(); j++ {
				add(f.Type.Field(j))
			}
			continue
		}
		add(f)
	}
	return keys
}

// wireJSONKeys 从真正 marshal 出来的字节里按出现顺序取键，用来验证"平铺"这个前提本身成立。
func wireJSONKeys(t *testing.T, v any) []string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatalf("marshal 失败: %v", err)
	}
	var keys []string
	for _, m := range jsonKeyRe.FindAllStringSubmatch(string(b), -1) {
		keys = append(keys, m[1])
	}
	return keys
}

func assertKeyContract(t *testing.T, label string, v any, want []string) {
	t.Helper()
	declared, wire := declaredJSONKeys(t, v), wireJSONKeys(t, v)
	got := strings.Join(want, ",")
	if strings.Join(declared, ",") != got {
		t.Errorf("%s 声明键序与契约不符\n  契约: %s\n  实际: %s", label, got, strings.Join(declared, ","))
	}
	if strings.Join(wire, ",") != got {
		t.Errorf("%s 实际序列化键序与契约不符\n  契约: %s\n  实际: %s", label, got, strings.Join(wire, ","))
	}
}

func TestContract_MaterialKeys(t *testing.T) {
	// 20 个键 = t_material 的 20 个真实列，逐列对照过 information_schema。
	// 相对合并前的 MatMaterial：新增 createBy/updateBy（补操作人留痕），stock 移出去（见下一条）。
	assertKeyContract(t, "Material", Material{}, []string{
		"id", "tenantId", "materialCode", "materialName", "categoryId", "categoryName",
		"specification", "length", "materialType", "unit", "barcode", "alias",
		"minStock", "maxStock", "status", "remark", "createBy", "createTime",
		"updateBy", "updateTime",
	})
}

func TestContract_MaterialWithStockKeys(t *testing.T) {
	// 读投影 = 权威 20 键 + stock 在最后。
	// 与合并前相比，stock 从 maxStock 之后移到了末尾：键集合只增不改，
	// 顺序变化只影响响应体字节序（JS/Dart 解析对象不依赖顺序），在此显式承认。
	assertKeyContract(t, "MaterialWithStock", MaterialWithStock{}, []string{
		"id", "tenantId", "materialCode", "materialName", "categoryId", "categoryName",
		"specification", "length", "materialType", "unit", "barcode", "alias",
		"minStock", "maxStock", "status", "remark", "createBy", "createTime",
		"updateBy", "updateTime", "stock",
	})
}

// TestMaterialAuthority_HasNoStockColumn 是 §3.8 的防回归闸：
// stock 不是 t_material 的列，只是列表/详情那条聚合查询的 `AS stock` 别名。
// 谁要是把它放回权威结构体，详情一类没有 JOIN 的读路径就会静默返回 0（GORM 不报错）。
func TestMaterialAuthority_HasNoStockColumn(t *testing.T) {
	rt := reflect.TypeOf(Material{})
	for i := 0; i < rt.NumField(); i++ {
		f := rt.Field(i)
		if strings.Contains(f.Tag.Get("gorm"), "column:stock") {
			t.Errorf("Material.%s 又把聚合别名当成表列了（应只存在于 MaterialWithStock）", f.Name)
		}
		if f.Name == "Stock" {
			t.Errorf("Material 不应有 Stock 字段：它是聚合值不是列")
		}
	}
	// 投影里必须有，且只以别名形式存在（不写进任何 INSERT 列集合的意图由类型使用面保证）
	pf := reflect.TypeOf(MaterialWithStock{})
	found := false
	for i := 0; i < pf.NumField(); i++ {
		if pf.Field(i).Name == "Stock" && strings.Contains(pf.Field(i).Tag.Get("gorm"), "column:stock") {
			found = true
		}
	}
	if !found {
		t.Error("MaterialWithStock 缺少带 column:stock 别名的 Stock 字段，列表/详情将拿不到库存")
	}
}

// TestMaterialWithStock_FlattensOnWire 钉住"内嵌结构体在 JSON 里是平铺的"这一前提：
// handler 直接把 MaterialWithStock 塞进响应，若哪天变成 {"Material":{...},"stock":0} 的嵌套形态，
// PC 端与 APP 端所有按 key 取的字段会一起失效。
func TestMaterialWithStock_FlattensOnWire(t *testing.T) {
	b, err := json.Marshal(MaterialWithStock{})
	if err != nil {
		t.Fatalf("marshal 失败: %v", err)
	}
	s := string(b)
	if strings.Contains(s, `"Material"`) {
		t.Errorf("内嵌结构体没有被平铺，响应形态已破坏客户端契约: %s", s)
	}
}
