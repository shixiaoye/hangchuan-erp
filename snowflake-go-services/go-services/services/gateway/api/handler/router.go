package handler

import (
	"net"
	"sort"
	"strings"
	"sync"

	"gopkg.in/yaml.v3"

	nacos "github.com/snowflake/erp/common/nacos"
)

// 路由表为什么要独立成一个文件：
// 原 gateway.go 里 serviceCache / serviceStaticMap / nacosServiceNames 三张表并存，
// 且 matchService 用「完整请求路径」去查「前缀键」的缓存（serviceCache["/api/warehouse"]
// 永远查不中 /api/warehouse/list），导致 Nacos 服务发现实际上是死代码——所有流量都走静态表。
// 要做到"重启一个服务不影响其他端"，前提是同一前缀能挂多个实例并按权重分流，
// 所以这里把三张表统一成一张可热更新、可多实例、带权重的路由表。

// Upstream 一个后端实例。Address 为 ip:port（不带 scheme）。
// Weight <= 0 时按 1 处理（漏写权重不至于让实例永远拿不到流量）；
// 要真正摘掉一个实例用 Disabled——蓝绿切流的最后一步需要"旧版本 0 流量"，
// 而把权重写 0 会被归一成 1，所以这里必须是个独立开关。
type Upstream struct {
	Address  string `yaml:"address"`
	Weight   int    `yaml:"weight"`
	Disabled bool   `yaml:"disabled"`
}

// RouteConfig 一个前缀的路由配置。
// Service 非空时，网关会把该服务在 Nacos 里的健康实例并入后端列表，
// "新实例上线"因此不需要改配置；Upstreams 用于蓝绿/灰度这类需要人工控制配比的场景。
type RouteConfig struct {
	Prefix    string     `yaml:"prefix"`
	Service   string     `yaml:"service"`
	Upstreams []Upstream `yaml:"upstreams"`
}

// routeFile 对应 Nacos 里 snowflake-gateway-routes-<env>.yml 的结构
type routeFile struct {
	Routes []RouteConfig `yaml:"routes"`
}

// instance 一个可选后端，current 是平滑加权轮询的临时权重
type instance struct {
	addr    string
	weight  int
	current int
}

// route 单前缀的后端集合。
// declared（配置里人工声明的）与 discovered（Nacos 发现的）必须分开存：
// 混成一份的话，实例从 Nacos 下线后仍会留在列表里被继续分流，等于摘不掉的死后端。
type route struct {
	prefix     string
	service    string
	mu         sync.Mutex
	declared   []Upstream
	discovered map[string]bool
	instances  []*instance
}

func effectiveWeight(w int) int {
	if w <= 0 {
		return 1
	}
	return w
}

// rebuild 按 declared + discovered 重算实例列表。调用方需持有 r.mu。
func (r *route) rebuild() {
	seen := make(map[string]bool, len(r.declared)+len(r.discovered))
	merged := make([]Upstream, 0, len(r.declared)+len(r.discovered))
	for _, u := range r.declared {
		if u.Address == "" || u.Disabled || seen[u.Address] {
			continue
		}
		seen[u.Address] = true
		merged = append(merged, u)
	}
	// 自动发现的实例权重固定为 1：灰度配比靠人工声明的 Upstreams 控制，
	// 发现的实例只负责"上线即接流量、下线即被摘"。
	for addr := range r.discovered {
		if seen[addr] {
			continue
		}
		seen[addr] = true
		merged = append(merged, Upstream{Address: addr, Weight: 1})
	}
	sort.Slice(merged, func(i, j int) bool { return merged[i].Address < merged[j].Address })

	ins := make([]*instance, 0, len(merged))
	for _, u := range merged {
		ins = append(ins, &instance{addr: u.Address, weight: effectiveWeight(u.Weight)})
	}
	r.instances = ins
}

// pick 平滑加权轮询（Nginx 算法）：每轮给各实例加上自身权重，取 current 最大者，
// 再把它减去总权重。结果是按权重比例均匀分布，而不是随机分流——
// 权重 9:1 时不会出现连续 10 次都打到同一实例的情况，灰度观察才有意义。
// exclude 是失败转移时已试过的实例，参与选择但不再返回。
func (r *route) pick(exclude map[string]bool) (string, bool) {
	r.mu.Lock()
	defer r.mu.Unlock()

	avail := make([]*instance, 0, len(r.instances))
	total := 0
	for _, in := range r.instances {
		if exclude != nil && exclude[in.addr] {
			continue
		}
		avail = append(avail, in)
		total += in.weight
	}
	if len(avail) == 0 {
		return "", false
	}

	var best *instance
	for _, in := range avail {
		in.current += in.weight
		if best == nil || in.current > best.current {
			best = in
		}
	}
	best.current -= total
	return best.addr, true
}

// snapshot 返回当前后端及权重，供 /__gateway/routes 排障接口使用
func (r *route) snapshot() []Upstream {
	r.mu.Lock()
	defer r.mu.Unlock()
	out := make([]Upstream, 0, len(r.instances))
	for _, in := range r.instances {
		out = append(out, Upstream{Address: in.addr, Weight: in.weight})
	}
	return out
}

// routerTable 前缀 -> 后端集合。按前缀长度降序匹配，保证 /api/warehouse/x 优先于 /api/warehouse。
type routerTable struct {
	mu     sync.RWMutex
	routes []*route
}

func newRouterTable() *routerTable {
	return &routerTable{}
}

// apply 整体替换路由表。热更新走"全量重建"而不是增量修改，
// 否则替换过程中会出现半张表，把流量打到刚被摘掉的实例上。
func (rt *routerTable) apply(configs []RouteConfig) {
	routes := make([]*route, 0, len(configs))
	for _, c := range configs {
		if c.Prefix == "" {
			continue
		}
		r := &route{prefix: c.Prefix, service: c.Service, declared: c.Upstreams}
		r.mu.Lock()
		r.rebuild()
		r.mu.Unlock()
		routes = append(routes, r)
	}
	// 长前缀优先；同长度按字典序，保证多次热更新后顺序稳定可预期
	sort.Slice(routes, func(i, j int) bool {
		if len(routes[i].prefix) != len(routes[j].prefix) {
			return len(routes[i].prefix) > len(routes[j].prefix)
		}
		return routes[i].prefix < routes[j].prefix
	})

	rt.mu.Lock()
	rt.routes = routes
	rt.mu.Unlock()
}

// services 返回 prefix -> serviceName，刷新时据此逐个查 Nacos
func (rt *routerTable) services() map[string]string {
	rt.mu.RLock()
	defer rt.mu.RUnlock()
	out := make(map[string]string, len(rt.routes))
	for _, r := range rt.routes {
		if r.service != "" {
			out[r.prefix] = r.service
		}
	}
	return out
}

// lookup 最长前缀匹配
func (rt *routerTable) lookup(path string) *route {
	rt.mu.RLock()
	defer rt.mu.RUnlock()
	for _, r := range rt.routes {
		if strings.HasPrefix(path, r.prefix) {
			return r
		}
	}
	return nil
}

// pick 为请求选一个后端。返回的 route 在未命中任何前缀时为 nil（上层据此区分
// "路径没配路由"=404 与"配了但实例全挂"=502）。
func (rt *routerTable) pick(path string, exclude map[string]bool) (string, *route, bool) {
	r := rt.lookup(path)
	if r == nil {
		return "", nil, false
	}
	addr, ok := r.pick(exclude)
	return addr, r, ok
}

// setDiscovered 更新某前缀的自动发现后端。
// 只在拿到非空结果时更新：Nacos 抖动返回空列表时不能把还在跑的实例全摘掉。
func (rt *routerTable) setDiscovered(prefix string, addrs map[string]bool) {
	r := rt.lookup(prefix)
	if r == nil || len(addrs) == 0 {
		return
	}
	r.mu.Lock()
	r.discovered = addrs
	r.rebuild()
	r.mu.Unlock()
}

// snapshot 排障用：当前每个前缀的后端与权重
func (rt *routerTable) snapshot() map[string][]Upstream {
	rt.mu.RLock()
	routes := rt.routes
	rt.mu.RUnlock()

	out := make(map[string][]Upstream, len(routes))
	for _, r := range routes {
		out[r.prefix] = r.snapshot()
	}
	return out
}

// parseRoutesYAML 解析 Nacos 里的路由表配置
func parseRoutesYAML(data []byte) ([]RouteConfig, error) {
	var f routeFile
	if err := yaml.Unmarshal(data, &f); err != nil {
		return nil, err
	}
	return f.Routes, nil
}

// discoverAddresses 查询一个服务在 Nacos 的健康实例。
// Nacos 未启用或查不到时返回 nil，调用方保持原有声明式后端不变。
func discoverAddresses(service string) map[string]bool {
	if !nacos.IsEnabled {
		return nil
	}
	addrs, err := nacos.ListServiceAddresses(service)
	if err != nil || len(addrs) == 0 {
		return nil
	}
	out := make(map[string]bool, len(addrs))
	for _, a := range addrs {
		// 本仓各服务注册时用 cfg.Server.Host，而它默认就是监听地址 0.0.0.0（见日志
		// “服务注册成功: snowflake-warehouse -> 0.0.0.0:8086”）。本机联得上不代表能路由，
		// 跨机器就是个黑洞，所以不能当后端实例使。根治要改注册侧上报真实 IP，
		// 在那之前网关这一层先拦住；全部地址都不可用时返回 nil，让声明式后端继续接管。
		// 不在这里打日志：刷新是 10s 一次，会直接刷屏。
		host, _, splitErr := net.SplitHostPort(a)
		if splitErr != nil || host == "0.0.0.0" || host == "::" {
			continue
		}
		out[a] = true
	}
	if len(out) == 0 {
		return nil
	}
	return out
}
