package uploader

import (
	"fmt"
	"strings"
	"time"
)

// ObjectInfo 桶内对象的管理视图（PC「文件管理」页用）
//
// URL 由各厂商自己拼，因为 OSS/OBS 的 bucket_url 是虚拟主机风格（已含桶名），
// MinIO 是 path-style（要补桶名），调用方不该知道这个差异。
type ObjectInfo struct {
	Key          string    `json:"key"`
	Size         int64     `json:"size"`
	LastModified time.Time `json:"lastModified"`
	URL          string    `json:"url"`
}

// ObjectLister 可选能力：列出桶内对象。
//
// 三个内置厂商都已实现。日后新增厂商若不实现本接口，文件管理页会明确提示
// 「当前存储厂商不支持浏览」，而不是给一张空表让人误以为桶是空的。
type ObjectLister interface {
	ListObjects(prefix string, max int) ([]ObjectInfo, error)
}

// ObjectDeleter 可选能力：按对象 key 物理删除（对象存储没有回收站，删了不可恢复）
type ObjectDeleter interface {
	DeleteObject(key string) error
}

// ObjectURLer 可选能力：把对象 key 拼成客户端可访问地址（用于展示与删除前的引用比对）
type ObjectURLer interface {
	ObjectURL(key string) string
}

// Configurer 可选能力：返回上传器实际生效的配置（管理页用来显示「当前看的是哪个桶」）
type Configurer interface {
	StorageConfig() Config
}

// MaxListObjects 单次浏览最多扫描的对象数。
//
// 对象存储只能按字典序翻页，不扫完就无法按上传时间倒序，而文件管理页要的正是
// 「最新上传的在最前面」。所以一次最多取这么多，再在内存里排序、分页。
// 超出上限时列表接口会回 truncated=true，页面据此提示「更早的对象未纳入」。
const MaxListObjects = 5000

// ObjectKeyMaxLen S3 对象 key 上限；正常上传生成的 key 远小于此，这里防手改请求
const ObjectKeyMaxLen = 1024

// current 取当前生效的上传器
func current() Uploader {
	global.mu.RLock()
	defer global.mu.RUnlock()
	return global.current
}

// Describe 当前生效的厂商与桶名（没初始化时返回空串，页面显示成「未配置」）
func Describe() (provider, bucket string) {
	u := current()
	if u == nil {
		return "", ""
	}
	if c, ok := u.(Configurer); ok {
		cfg := c.StorageConfig()
		return cfg.Provider, cfg.Bucket
	}
	return u.Provider(), ""
}

// ListObjects 列出桶内对象（委托给当前生效的上传器）
func ListObjects(prefix string, max int) ([]ObjectInfo, error) {
	u := current()
	if u == nil {
		return nil, fmt.Errorf("文件上传器未初始化")
	}
	l, ok := u.(ObjectLister)
	if !ok {
		return nil, fmt.Errorf("当前存储厂商 %s 不支持浏览对象", u.Provider())
	}
	if max <= 0 || max > MaxListObjects {
		max = MaxListObjects
	}
	return l.ListObjects(prefix, max)
}

// DeleteObject 按 key 删除对象。key 来自前端，先校验再用。
func DeleteObject(key string) error {
	u := current()
	if u == nil {
		return fmt.Errorf("文件上传器未初始化")
	}
	if why := InvalidObjectKeyReason(key); why != "" {
		return fmt.Errorf("%s", why)
	}
	d, ok := u.(ObjectDeleter)
	if !ok {
		return fmt.Errorf("当前存储厂商 %s 不支持删除对象", u.Provider())
	}
	return d.DeleteObject(strings.TrimSpace(key))
}

// ObjectURL 把 key 拼成可访问地址；厂商不支持时返回空串
func ObjectURL(key string) string {
	u := current()
	if u == nil || key == "" {
		return ""
	}
	if b, ok := u.(ObjectURLer); ok {
		return b.ObjectURL(key)
	}
	return ""
}

// InvalidObjectKeyReason 校验对象 key，返回空串表示合法。
//
// 删除是把 key 直接交给对象存储，虽然 S3 不存在路径穿越，但空 key / 绝对路径 /
// 控制字符这类输入只可能来自手改请求，挡在入口比让 SDK 抛看不懂的错更好。
func InvalidObjectKeyReason(key string) string {
	key = strings.TrimSpace(key)
	switch {
	case key == "":
		return "对象 key 为空"
	case len(key) > ObjectKeyMaxLen:
		return "对象 key 过长"
	case strings.HasPrefix(key, "/"):
		return "对象 key 不能以 / 开头"
	case strings.Contains(key, ".."):
		return "对象 key 含非法路径片段"
	}
	for _, r := range key {
		if r < 0x20 || r == 0x7f {
			return "对象 key 含控制字符"
		}
	}
	return ""
}
