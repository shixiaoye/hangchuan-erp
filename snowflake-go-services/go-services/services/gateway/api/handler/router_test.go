package handler

import (
	"testing"
)

// TestLongestPrefixMatch 长前缀必须优先：/api/warehouse/inner 若先匹配到 /api/warehouse
// 就没法把某个子路径单独灰度到新服务上了。
func TestLongestPrefixMatch(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{
		{Prefix: "/api/warehouse", Upstreams: []Upstream{{Address: "10.0.0.1:8086", Weight: 1}}},
		{Prefix: "/api/warehouse/inner", Upstreams: []Upstream{{Address: "10.0.0.9:9001", Weight: 1}}},
	})

	for path, want := range map[string]string{
		"/api/warehouse/list":       "10.0.0.1:8086",
		"/api/warehouse/inner/stat": "10.0.0.9:9001",
		"/api/purchase/order":       "",
		"/api/materials":            "",
	} {
		addr, _, ok := rt.pick(path, nil)
		if want == "" {
			if ok {
				t.Errorf("%s 不该命中任何路由，实际命中 %s", path, addr)
			}
			continue
		}
		if !ok || addr != want {
			t.Errorf("%s 应命中 %s，实际 %s (ok=%v)", path, want, addr, ok)
		}
	}
}

// TestPrefixMatchIsRawStringPrefix 故意记录一个现有行为（不是期望行为）：
// 匹配是裸的 strings.HasPrefix，所以 /api/warehouse 会连带命中 /api/warehousedash/list。
// 当前路由表里没有互相包含的前缀，因此不会误路由；但新增路由时必须先想到这一点
// （要么把前缀写到带结尾 / 的粒度，要么保证不存在同名前缀的另一个服务）。
func TestPrefixMatchIsRawStringPrefix(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{Prefix: "/api/warehouse", Upstreams: []Upstream{{Address: "10.0.0.1:8086"}}}})

	addr, _, ok := rt.pick("/api/warehousedash/list", nil)
	if !ok || addr != "10.0.0.1:8086" {
		t.Errorf("裸前缀匹配下 /api/warehousedash 会被 /api/warehouse 抢走，实际 ok=%v addr=%s", ok, addr)
	}
}

// TestWeightedDistribution 权重 9:1 必须在 10 次里正好 9:1。
// 灰度切流靠的就是这个比例，随机分流做不到稳定，扎堆分配会让观察结果失真。
func TestWeightedDistribution(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{
		Prefix: "/api/x",
		Upstreams: []Upstream{
			{Address: "old:1", Weight: 9},
			{Address: "new:1", Weight: 1},
		},
	}})

	counts := map[string]int{}
	for i := 0; i < 10; i++ {
		addr, _, ok := rt.pick("/api/x/a", nil)
		if !ok {
			t.Fatalf("第 %d 次选择失败", i)
		}
		counts[addr]++
	}
	if counts["old:1"] != 9 || counts["new:1"] != 1 {
		t.Errorf("10 次应为 9:1，实际 %v", counts)
	}

	// 再跑 10 次仍保持比例，说明 current 没有被"用完一次就重置"
	for i := 0; i < 10; i++ {
		addr, _, _ := rt.pick("/api/x/a", nil)
		counts[addr]++
	}
	if counts["old:1"] != 18 || counts["new:1"] != 2 {
		t.Errorf("20 次应为 18:2，实际 %v", counts)
	}
}

// TestFailoverExclusion exclude 里的实例不能再被选中，全排除时必须返回失败，
// 上层据此区分"换个实例还有机会"和"整个后端不可用"。
func TestFailoverExclusion(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{
		Prefix:    "/api/x",
		Upstreams: []Upstream{{Address: "a:1", Weight: 1}, {Address: "b:1", Weight: 1}},
	}})

	first, _, ok := rt.pick("/api/x", nil)
	if !ok {
		t.Fatal("首次选择应成功")
	}
	second, _, ok := rt.pick("/api/x", map[string]bool{first: true})
	if !ok {
		t.Fatal("排除一个后仍应有一个可选")
	}
	if second == first {
		t.Errorf("重试不能选回同一个已失败的实例")
	}
	if _, _, ok := rt.pick("/api/x", map[string]bool{first: true, second: true}); ok {
		t.Error("全部实例都已试过时应返回 false")
	}
}

// TestDiscoveredReplacesStaleInstance 实例从 Nacos 下线后必须被摘掉。
// 曾经 declared 与 discovered 混成一份，下线的实例会被当成"人工声明的后端"永久保留，
// 结果是每次重启都会留下一个死后端接流量。
func TestDiscoveredReplacesStaleInstance(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{
		Prefix:    "/api/x",
		Service:   "svc",
		Upstreams: []Upstream{{Address: "declared:1", Weight: 5}},
	}})

	rt.setDiscovered("/api/x", map[string]bool{"disc-a:1": true, "disc-b:1": true})
	if got := len(rt.snapshot()["/api/x"]); got != 3 {
		t.Fatalf("声明 1 个 + 发现 2 个应为 3 个后端，实际 %d", got)
	}

	// disc-b 下线
	rt.setDiscovered("/api/x", map[string]bool{"disc-a:1": true})
	remain := rt.snapshot()["/api/x"]
	if len(remain) != 2 {
		t.Fatalf("下线实例应被摘除，剩 2 个，实际 %d: %+v", len(remain), remain)
	}
	for _, u := range remain {
		if u.Address == "disc-b:1" {
			t.Error("已下线的 disc-b:1 仍在后端列表里")
		}
		if u.Address == "declared:1" && u.Weight != 5 {
			t.Errorf("人工声明的权重必须保留（灰度配比靠它），实际 %d", u.Weight)
		}
	}

	// 自动发现的实例权重恒为 1
	for _, u := range remain {
		if u.Address == "disc-a:1" && u.Weight != 1 {
			t.Errorf("发现实例权重应为 1，实际 %d", u.Weight)
		}
	}
}

// TestEmptyDiscoveryKeepsBackends Nacos 抖动返回空列表时不能把还在跑的后端全摘光，
// 否则注册中心一次抖动就等于全站下线。
func TestEmptyDiscoveryKeepsBackends(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{Prefix: "/api/x", Service: "svc", Upstreams: []Upstream{{Address: "a:1"}}}})
	rt.setDiscovered("/api/x", map[string]bool{})
	if got := rt.snapshot()["/api/x"]; len(got) != 1 {
		t.Errorf("空发现结果不应改变后端列表，实际 %+v", got)
	}
}

// TestApplyReplacesCompletely 热更新换权重后立即生效，且旧前缀不会残留。
func TestApplyReplacesCompletely(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{
		{Prefix: "/api/a", Upstreams: []Upstream{{Address: "a:1"}}},
		{Prefix: "/api/b", Upstreams: []Upstream{{Address: "b:1"}}},
	})
	rt.apply([]RouteConfig{
		{Prefix: "/api/a", Upstreams: []Upstream{{Address: "a-new:1"}, {Address: "a-old:1", Weight: 0}}},
	})

	if _, _, ok := rt.pick("/api/b/x", nil); ok {
		t.Error("整表替换后已被删除的 /api/b 不应仍可路由")
	}
	got := rt.snapshot()["/api/a"]
	if len(got) != 2 {
		t.Fatalf("/api/a 应有 2 个后端，实际 %+v", got)
	}
	// Weight<=0 归一为 1，避免误配置把实例变成零流量或触发除零
	for _, u := range got {
		if u.Weight < 1 {
			t.Errorf("权重应被归一为 >=1，实际 %+v", u)
		}
	}
}

// TestDrainedInstanceTakesNoTraffic 蓝绿切流的最后一步：旧实例必须能降到 0 流量。
// 权重写 0 会被归一成 1（防止漏写权重就把实例排空），所以摘流靠 disabled 开关。
func TestDrainedInstanceTakesNoTraffic(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{
		Prefix: "/api/x",
		Upstreams: []Upstream{
			{Address: "old:1", Weight: 90, Disabled: true},
			{Address: "new:1", Weight: 10},
		},
	}})

	for i := 0; i < 20; i++ {
		addr, _, ok := rt.pick("/api/x", nil)
		if !ok || addr != "new:1" {
			t.Fatalf("已摘流的实例不应再接流量，第 %d 次得到 %s (ok=%v)", i, addr, ok)
		}
	}

	// 回滚：把 disabled 取消即可把流量打回旧实例，不需要重启网关
	rt.apply([]RouteConfig{{
		Prefix: "/api/x",
		Upstreams: []Upstream{
			{Address: "old:1", Weight: 1},
			{Address: "new:1", Weight: 1},
		},
	}})
	seen := map[string]bool{}
	for i := 0; i < 4; i++ {
		addr, _, _ := rt.pick("/api/x", nil)
		seen[addr] = true
	}
	if !seen["old:1"] {
		t.Errorf("取消摘流后旧实例应重新接流量，4 次内未命中，实际 %v", seen)
	}
}

// TestAllDisabledGivesNoCandidate 一个前缀全被摘流时应报“无可用实例”，
// 而不是默默退回到已禁用的实例上。
func TestAllDisabledGivesNoCandidate(t *testing.T) {
	rt := newRouterTable()
	rt.apply([]RouteConfig{{Prefix: "/api/x", Upstreams: []Upstream{{Address: "a:1", Disabled: true}}}})
	if r := rt.lookup("/api/x"); r == nil {
		t.Fatal("前缀仍应被匹配到，上层要靠它区分 404 与 502")
	}
	if _, _, ok := rt.pick("/api/x", nil); ok {
		t.Error("全部实例被摘流时不应给出候选")
	}
}

func TestParseRoutesYAML(t *testing.T) {
	cfgs, err := parseRoutesYAML([]byte(`
routes:
  - prefix: /api/warehouse
    service: snowflake-warehouse
    upstreams:
      - address: 127.0.0.1:8086
        weight: 90
      - address: 127.0.0.1:8186
        weight: 10
`))
	if err != nil {
		t.Fatalf("解析失败: %v", err)
	}
	if len(cfgs) != 1 || cfgs[0].Prefix != "/api/warehouse" || cfgs[0].Service != "snowflake-warehouse" {
		t.Fatalf("解析结果不符: %+v", cfgs)
	}
	if len(cfgs[0].Upstreams) != 2 || cfgs[0].Upstreams[0].Weight != 90 || cfgs[0].Upstreams[1].Weight != 10 {
		t.Errorf("权重未正确解析: %+v", cfgs[0].Upstreams)
	}
}

// TestParseRoutesYAMLEmptyIsNotError 未发布/空配置要让调用方走降级，不能当异常
func TestParseRoutesYAMLEmptyIsNotError(t *testing.T) {
	cfgs, err := parseRoutesYAML([]byte("routes: []"))
	if err != nil || len(cfgs) != 0 {
		t.Errorf("空路由表应返回空切片无错误，实际 len=%d err=%v", len(cfgs), err)
	}
}
