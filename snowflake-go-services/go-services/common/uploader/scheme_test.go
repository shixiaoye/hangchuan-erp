package uploader

import (
	"sort"
	"testing"
)

// 访问地址的协议是「存 IP 还是存域名」直接决定的：IP 补 https 会连不上（自签/根本没 TLS），
// 域名补 http 会在 https 页面里被混合内容拦掉。两种都是静默失败，所以这块单独钉住。
func TestEnsureScheme(t *testing.T) {
	cases := []struct {
		name string
		raw  string
		want string
	}{
		{name: "IPv4 补 http", raw: "127.0.0.1:9000", want: "http://127.0.0.1:9000"},
		{name: "IPv4 不带端口也补 http", raw: "127.0.0.1", want: "http://127.0.0.1"},
		{name: "测试机公网 IP 补 http", raw: "127.0.0.1:9000", want: "http://127.0.0.1:9000"},
		{name: "localhost 补 http", raw: "localhost:9000", want: "http://localhost:9000"},
		{name: "域名补 https", raw: "www.example.com", want: "https://www.example.com"},
		{name: "已写 http 不改动", raw: "http://127.0.0.1:9000", want: "http://127.0.0.1:9000"},
		{name: "已写 https 不改动", raw: "https://oss.example.com", want: "https://oss.example.com"},
		{name: "OSS 虚拟主机域名仍补 https", raw: "bucket.example.com", want: "https://bucket.example.com"},
		{name: "空串原样返回", raw: "", want: ""},
		{name: "两侧空白被去掉", raw: "  127.0.0.1:9000  ", want: "http://127.0.0.1:9000"},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if got := EnsureScheme(c.raw); got != c.want {
				t.Errorf("EnsureScheme(%q) = %q, 期望 %q", c.raw, got, c.want)
			}
		})
	}
}

// IPv6 的 host:port 里冒号不是端口分隔符，拆错会把整串当 host 判成非 IP
func TestIsIPLikeIPv6(t *testing.T) {
	cases := []struct {
		raw  string
		want bool
	}{
		{raw: "[::1]:9000", want: true},
		{raw: "::1", want: true},
		{raw: "10.0.0.1", want: true},
		{raw: "10.0.0.1:9000", want: true},
		{raw: "minio.internal:9000", want: false},
		{raw: "127.0.0.1.kvm.local", want: false},
		{raw: "999.999.1.1", want: false},
	}
	for _, c := range cases {
		if got := isIPLike(c.raw); got != c.want {
			t.Errorf("isIPLike(%q) = %v, 期望 %v", c.raw, got, c.want)
		}
	}
}

// endpoint 的协议决定 minio-go 走明文还是 TLS：和访问地址同一口径，否则会出现
// “用 https 去连只听明文的 IP”这种两边对不上的配置
func TestSplitEndpointUsesSameSchemeRuleAsAccessURL(t *testing.T) {
	cases := []struct {
		name       string
		raw        string
		wantHost   string
		wantSecure bool
	}{
		{name: "IP 走明文", raw: "127.0.0.1:9000", wantHost: "127.0.0.1:9000", wantSecure: false},
		{name: "域名走 TLS", raw: "www.example.com", wantHost: "www.example.com", wantSecure: true},
		{name: "显式 http 走明文", raw: "http://127.0.0.1:9000", wantHost: "127.0.0.1:9000", wantSecure: false},
		{name: "末尾斜杠被剥掉", raw: "http://127.0.0.1:9000/", wantHost: "127.0.0.1:9000", wantSecure: false},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			host, secure, ok := splitEndpoint(c.raw)
			if !ok {
				t.Fatalf("splitEndpoint(%q) 回 ok=false", c.raw)
			}
			if host != c.wantHost || secure != c.wantSecure {
				t.Errorf("splitEndpoint(%q) = (%q, %v), 期望 (%q, %v)", c.raw, host, secure, c.wantHost, c.wantSecure)
			}
		})
	}
}

// 管理端下拉直接取 Providers()，所以注册表必须完整且稳定（乱序会让下拉每次不一样）
func TestProvidersRegistered(t *testing.T) {
	got := Providers()
	want := []string{"aliyun-oss", "huawei-obs", "minio"}
	if !sort.StringsAreSorted(got) {
		t.Errorf("Providers() 未排序: %v", got)
	}
	if len(got) != len(want) {
		t.Fatalf("Providers() = %v, 期望 %d 个厂商", got, len(want))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("Providers()[%d] = %q, 期望 %q", i, got[i], want[i])
		}
		if !Supports(want[i]) {
			t.Errorf("Supports(%q) = false", want[i])
		}
	}
	if Supports("qiniu-kodo") {
		t.Error("Supports 对未注册厂商回了 true")
	}
}

// Probe 对未注册厂商必须报错，而不是"参数校验通过"这种误导文案
func TestProbeUnknownProvider(t *testing.T) {
	if _, err := Probe(Config{Provider: "qiniu-kodo", Bucket: "b", Endpoint: "127.0.0.1:9000"}); err == nil {
		t.Fatal("未注册厂商期望报错，实际 err = nil")
	}
}
