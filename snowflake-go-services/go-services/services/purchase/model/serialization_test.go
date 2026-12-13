package model

import (
	"encoding/json"
	"strings"
	"testing"
)

// TestSupplierJSONHidesPassword 守住一条安全边界：Supplier 模型被列表/详情接口
// 直接返回，密码字段绝不能出现在响应里。
//
// 之所以写成序列化断言而不是查代码：这个泄露点就是 json tag 造成的，改回
// json:"password" 时编译器不会报错、业务测试也发现不了，只有这条断言会红。
// 写入路径不受影响——设置密码走的是 handler 里的匿名 DTO（见
// ResetSupplierPassword），与本模型无关。
func TestSupplierJSONHidesPassword(t *testing.T) {
	s := Supplier{
		ID:           1,
		SupplierCode: "S001",
		Account:      "s001",
		Password:     "$2a$10$notarealhashtest",
	}
	b, err := json.Marshal(s)
	if err != nil {
		t.Fatalf("序列化失败: %v", err)
	}
	out := string(b)

	if strings.Contains(out, "password") || strings.Contains(out, "Password") {
		t.Errorf("响应里出现了密码字段，泄露哈希: %s", out)
	}
	// 账号仍需正常返回，否则说明 tag 改错了位置
	if !strings.Contains(out, `"account"`) {
		t.Errorf("account 字段意外消失: %s", out)
	}
}
