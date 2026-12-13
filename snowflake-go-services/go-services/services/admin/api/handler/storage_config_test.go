package handler

import "testing"

// 密钥脱敏是这张表唯一的「读出去也不可用」保障：够判断配没配、是不是那把，
// 不够拼出凭证。4 位及以下必须整串打星，否则短密钥会整把漏出去。
func TestMaskSecret(t *testing.T) {
	cases := []struct {
		name string
		in   string
		want string
	}{
		{name: "空串", in: "", want: ""},
		{name: "全空白视为未配置", in: "   ", want: ""},
		{name: "短于等于 4 位整串打星", in: "abc", want: "****"},
		{name: "刚好 4 位整串打星", in: "abcd", want: "****"},
		{name: "5 位起只留后 4 位", in: "abcde", want: "****bcde"},
		{name: "真实长度只留后 4 位", in: "EXAMPLEaccessSecretNotARealOne9527", want: "****9527"},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			got := maskSecret(c.in)
			if got != c.want {
				t.Errorf("maskSecret(%q) = %q, 期望 %q", c.in, got, c.want)
			}
			// 除空串外的结果都不得带出原密钥主体
			if c.in != "" && len(got) > 8 {
				t.Errorf("maskSecret(%q) 结果过长，可能漏出原文: %q", c.in, got)
			}
		})
	}
}
