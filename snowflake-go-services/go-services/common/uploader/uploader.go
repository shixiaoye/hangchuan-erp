package uploader

import (
	"fmt"
	"log"
	"mime/multipart"
	"net"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/snowflake/erp/common/config"
	"github.com/snowflake/erp/common/model"
	"gorm.io/gorm"
)

// Config 构造上传器所需的参数（值对象，不是表映射）。
// 表列的权威定义在 common/model.FileStorageConfig，loadFromDB 负责转换，不要在本结构里重复声明列。
type Config struct {
	Provider     string
	Endpoint     string
	Bucket       string
	BucketURL    string
	AccessKey    string
	AccessSecret string
	Region       string
}

// Uploader 文件上传器接口（支持多厂商：阿里云OSS / 华为云OBS / 本地存储等）
// 新增厂商：实现本接口 + 在 init() 中调用 Register 注册即可，业务层无需改动
type Uploader interface {
	// Upload 上传文件，folder 为对象存储子目录（image / voice / avatar / CAD），返回完整访问 URL
	Upload(file multipart.File, header *multipart.FileHeader, folder string) (string, error)
	// Provider 返回厂商标识（aliyun-oss / huawei-obs）
	Provider() string
}

// Factory 上传器构造工厂
type Factory func(cfg Config) (Uploader, error)

var (
	factoriesMu sync.RWMutex
	factories   = make(map[string]Factory)
)

// Register 注册存储厂商实现（新厂商在此注册后，只需在 file_storage_config 表加一条配置即可切换）
func Register(provider string, f Factory) {
	factoriesMu.Lock()
	defer factoriesMu.Unlock()
	factories[provider] = f
}

// Providers 已注册的厂商标识（管理端下拉直接用，新厂商上线不需要改前端）
func Providers() []string {
	factoriesMu.RLock()
	defer factoriesMu.RUnlock()
	list := make([]string, 0, len(factories))
	for p := range factories {
		list = append(list, p)
	}
	sort.Strings(list)
	return list
}

// Supports 厂商是否已注册（保存配置前先校这个，不然后果是“上传全部报错”而不是“保存失败”）
func Supports(provider string) bool {
	factoriesMu.RLock()
	defer factoriesMu.RUnlock()
	_, ok := factories[provider]
	return ok
}

// create 按配置创建上传器
func create(cfg Config) (Uploader, error) {
	factoriesMu.RLock()
	f, ok := factories[cfg.Provider]
	factoriesMu.RUnlock()
	if !ok {
		return nil, fmt.Errorf("未注册的存储厂商: %s", cfg.Provider)
	}
	return f(cfg)
}

// dbConfigRefreshInterval 数据库配置刷新间隔
const dbConfigRefreshInterval = 60 * time.Second

// manager 全局上传器管理器（配置来自 file_storage_config 表，支持动态切换厂商）
type manager struct {
	mu      sync.RWMutex
	current Uploader
}

var global = &manager{}

// Init 初始化：从 file_storage_config 表加载启用中的配置并创建上传器，
// 之后每 60 秒自动刷新一次，更换厂商/密钥后无需重启服务即可生效。
// 数据库无配置或创建失败时回退到环境变量 OSS_*（阿里云 OSS）。
func Init(db *gorm.DB) {
	if u := loadFromDB(db); u != nil {
		global.set(u)
	}
	go func() {
		ticker := time.NewTicker(dbConfigRefreshInterval)
		defer ticker.Stop()
		for range ticker.C {
			if u := loadFromDB(db); u != nil {
				global.set(u)
			}
		}
	}()
}

// loadFromDB 从数据库加载启用中的上传配置并创建上传器
func loadFromDB(db *gorm.DB) Uploader {
	if db == nil {
		return fallback()
	}
	var row model.FileStorageConfig
	err := db.Where("enabled = ?", "1").Order("id ASC").First(&row).Error
	if err != nil {
		log.Printf("[Uploader] 读取存储配置失败: %v", err)
		return fallback()
	}
	cfg := ConfigFromRow(row)
	u, err := create(cfg)
	if err != nil {
		log.Printf("[Uploader] 创建上传器失败: %v", err)
		return fallback()
	}
	log.Printf("[Uploader] 文件上传使用: %s (bucket=%s url=%s)", cfg.Provider, cfg.Bucket, cfg.BucketURL)
	return u
}

// ConfigFromRow 把 file_storage_config 记录转成构造参数，是列到字段的唯一一处映射。
// 管理端（探桶 / 启用前校验）也要按同一份口径取值，否则加一列必然出现“热刷新读得到、
// 管理端探不到”这种只对不上号的错。
func ConfigFromRow(r model.FileStorageConfig) Config {
	return Config{
		Provider:     r.Provider,
		Endpoint:     r.Endpoint,
		Bucket:       r.Bucket,
		BucketURL:    r.BucketURL,
		AccessKey:    r.AccessKey,
		AccessSecret: r.AccessSecret,
		Region:       r.Region,
	}
}

// fallback 环境变量兜底（阿里云 OSS，兼容直接部署场景）
func fallback() Uploader {
	o := config.Load().OSS
	u, err := create(Config{
		Provider:     "aliyun-oss",
		Endpoint:     o.Endpoint,
		Bucket:       o.Bucket,
		BucketURL:    o.BucketURL,
		AccessKey:    o.AccessKey,
		AccessSecret: o.AccessSecret,
		Region:       o.Region,
	})
	if err != nil {
		log.Printf("[Uploader] 环境变量兜底创建上传器失败: %v", err)
		return nil
	}
	return u
}

// Upload 上传文件（委托给当前生效的上传器）
func Upload(file multipart.File, header *multipart.FileHeader, folder string) (string, error) {
	global.mu.RLock()
	u := global.current
	global.mu.RUnlock()
	if u == nil {
		return "", fmt.Errorf("文件上传器未初始化")
	}
	return u.Upload(file, header, folder)
}

// Prober 可选能力：只读探测“这份配置能不能真用上”（桶在不在、凭证对不对）。
// 管理页保存前先跑一次，把“上传看着成功、图片 403”这一类静默失败提前抖出来。
type Prober interface {
	// ProbeBucket 返回一句给人看的结果（包含桶名、可读性结论）；探不出或不可用返回 error
	ProbeBucket() (string, error)
}

// Probe 按给定配置试构造上传器并探测，不落库、不写对象、不影响正在生效的上传链路。
func Probe(cfg Config) (string, error) {
	if !Supports(cfg.Provider) {
		return "", fmt.Errorf("未注册的存储厂商: %s（可用：%s）", cfg.Provider, strings.Join(Providers(), " / "))
	}
	u, err := create(cfg)
	if err != nil {
		return "", err
	}
	p, ok := u.(Prober)
	if !ok {
		return fmt.Sprintf("厂商 %s 参数校验通过（该厂商未实现探桶，只能确认地址格式合法）", cfg.Provider), nil
	}
	return p.ProbeBucket()
}

func (m *manager) set(u Uploader) {
	m.mu.Lock()
	m.current = u
	m.mu.Unlock()
}

// genObjectKey 生成对象 key: {folder}/{UnixMilli}{ext}
func genObjectKey(header *multipart.FileHeader, folder string) string {
	ext := strings.ToLower(filepath.Ext(header.Filename))
	if ext == "" {
		ext = ".bin"
	}
	return fmt.Sprintf("%s/%d%s", folder, time.Now().UnixMilli(), ext)
}

// resolveBaseURL 拼接访问 URL 前缀（bucket_url 优先，必要时补协议）
func resolveBaseURL(baseURL, endpoint string) string {
	if baseURL == "" {
		baseURL = endpoint
	}
	return strings.TrimSuffix(ensureScheme(baseURL), "/")
}

// ensureScheme 缺协议时按 host 形态补：
//   - IP 或 localhost（或带端口）补 http：这类形态基本是内网服务、本机调试或测试机，没正经证书，
//     一律补 https 会得到“图上不去、控制台只一行证书错误”；
//   - 域名补 https：线上对象存储都是 TLS。
//
// 历史行为是无条件补 https，对 OSS 的域名形恰好对，对 IP 形错 —— 本函数把这一条
// 只改 IP 分支，域名与已写协议的原样返回，所以存量 OSS 配置不受影响。
func ensureScheme(raw string) string {
	raw = strings.TrimSpace(raw)
	if raw == "" || strings.HasPrefix(raw, "http://") || strings.HasPrefix(raw, "https://") {
		return raw
	}
	if isIPLike(raw) {
		return "http://" + raw
	}
	return "https://" + raw
}

// EnsureScheme 对外暴露补协议规则，供管理端落库前归一化地址。
// 存归一化后的形态，页面看到的就是实际生效的，不至于“存了个 IP 运行时被当成 https”。
func EnsureScheme(raw string) string { return ensureScheme(raw) }

// isIPLike 判断“host 或 host:port”里的 host 是不是裸 IP（v4/v6）或 localhost。
// 这两类都是“本机/局域网直连”，只有一个 S3 明文端口，没证书。
func isIPLike(raw string) bool {
	host := raw
	if i := strings.Index(host, "://"); i >= 0 {
		host = host[i+3:]
	}
	if slash := strings.IndexByte(host, '/'); slash >= 0 {
		host = host[:slash]
	}
	// 先试带端口的拆分（IPv6 形如 [::1]:9000），失败再整体当 host 看
	if h, _, err := net.SplitHostPort(host); err == nil {
		host = h
	} else if i := strings.LastIndexByte(host, ':'); i >= 0 && !strings.Contains(host[:i], ":") {
		host = host[:i]
	}
	host = strings.Trim(host, "[]")
	if host == "localhost" {
		return true
	}
	return net.ParseIP(host) != nil
}
