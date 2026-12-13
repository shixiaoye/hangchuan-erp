package uploader

import (
	"context"
	"errors"
	"fmt"
	"log"
	"mime"
	"mime/multipart"
	"net/http"
	"path/filepath"
	"strings"
	"time"

	"github.com/minio/minio-go/v7"
	"github.com/minio/minio-go/v7/pkg/credentials"
)

func init() {
	Register("minio", newMinio)
}

// minioUploader MinIO / 任意 S3 兼容对象存储上传器
//
// 配置口径与 OSS/OBS 有两处不同，配错不会报错、只会静默拿到打不开的 URL，这里逐条写明：
//
//  1. endpoint 是“网关往哪写对象”的地址（可带 scheme）：http://127.0.0.1:9000 走明文，
//     https://minio.example.com 或不带 scheme 时走 TLS。
//  2. bucket_url 是“客户端往哪读对象”的地址、**不含桶名**：开发/测试一般是
//     http://<IP>:9000，线上是 https://<域名>。OSS/OBS 的 bucket_url 是虚拟主机风格、
//     已经把桶名拼进域名里，MinIO 是 path-style，最终 URL = {bucket_url}/{bucket}/{objectKey}，
//     桶名由 objectURL 补。
//
// 两个地址都建议把协议写完整：bucket_url 不带 scheme 时 resolveBaseURL 会补 https，
// 而 IP + 自签证书 = 浏览器直接拒掉；反过来 https 页面里嵌 http 地址会被按混合内容拦截
// （表现为图片位空白、控制台一条 warning）。所以 IP 形态写 http://，域名形态写 https://。
//
// 桶必须预先创建并放开匿名 GetObject（见 deploy/docker/setup-minio.sh）：MinIO 没有 OSS
// 那种 per-object ACL，策略没配好时上传成功但图片 403，这两类错误都在下面显式提示。
type minioUploader struct {
	client *minio.Client
	cfg    Config
	secure bool
}

func newMinio(cfg Config) (Uploader, error) {
	if strings.TrimSpace(cfg.Bucket) == "" {
		return nil, fmt.Errorf("MinIO bucket 为空")
	}

	host, secure, ok := splitEndpoint(strings.TrimSpace(cfg.Endpoint))
	if !ok || host == "" {
		return nil, fmt.Errorf("MinIO endpoint 为空或无法解析，应配置如 http://127.0.0.1:9000")
	}

	client, err := minio.New(host, &minio.Options{
		Creds:  credentials.NewStaticV4(cfg.AccessKey, cfg.AccessSecret, ""),
		Secure: secure,
		Region: cfg.Region,
		// 必须显式 path-style（v7 里字段是 BucketLookup，不是 v6 的 PathStyle bool）：
		// 否则 endpoint 给的是域名时 minio-go 会改用 bucket.<host> 虚拟主机形式，
		// 而桶名没进 DNS，请求直接解析失败
		BucketLookup: minio.BucketLookupPath,
	})
	if err != nil {
		return nil, fmt.Errorf("创建 MinIO 客户端失败: %w", err)
	}
	return &minioUploader{client: client, cfg: cfg, secure: secure}, nil
}

// splitEndpoint 拆出 minio.New 需要的 host:port 并判断走不走 TLS（它只收 host:port，不收 scheme）。
// 协议缺失时交给 ensureScheme：IP 按 http、域名按 https，跟拼给前端的访问地址同一口径，
// 否则会出现“用 https 去连一个只听明文的 IP”这种对不上的错。
func splitEndpoint(raw string) (host string, secure bool, ok bool) {
	raw = ensureScheme(strings.TrimSpace(raw))
	if raw == "" {
		return "", true, false
	}
	secure = true
	host = raw
	switch {
	case strings.HasPrefix(raw, "http://"):
		secure = false
		host = strings.TrimPrefix(raw, "http://")
	case strings.HasPrefix(raw, "https://"):
		host = strings.TrimPrefix(raw, "https://")
	}
	host = strings.TrimRight(host, "/")
	if host == "" {
		return "", secure, false
	}
	return host, secure, true
}

func (u *minioUploader) Provider() string { return "minio" }

// StorageConfig 供文件管理页显示「当前看的是哪个桶」
func (u *minioUploader) StorageConfig() Config { return u.cfg }

// ObjectURL 对外暴露地址拼接（文件管理页展示、删除前引用比对用）
func (u *minioUploader) ObjectURL(key string) string { return u.objectURL(key) }

// ListObjects 列举桶内对象。
// 用 channel 形态的 ListObjects：单页 1000 条由 SDK 自己翻，凑够 max 就停，
// 不必自己维护 continuation token（前缀透传，用于将来按文件夹筛选）。
func (u *minioUploader) ListObjects(prefix string, max int) ([]ObjectInfo, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	out := make([]ObjectInfo, 0, 128)
	for obj := range u.client.ListObjects(ctx, u.cfg.Bucket, minio.ListObjectsOptions{
		Prefix:    prefix,
		Recursive: true,
	}) {
		if obj.Err != nil {
			return nil, fmt.Errorf("列举 MinIO 对象失败: %w", obj.Err)
		}
		// 目录占位对象（key 以 / 结尾、0 字节）不是用户上传的文件
		if strings.HasSuffix(obj.Key, "/") {
			continue
		}
		out = append(out, ObjectInfo{
			Key:          obj.Key,
			Size:         obj.Size,
			LastModified: obj.LastModified,
			URL:          u.objectURL(obj.Key),
		})
		if len(out) >= max {
			break
		}
	}
	return out, nil
}

// DeleteObject 物理删除。S3 的删除是幂等的：key 不存在也返回成功，
// 所以页面刷新后消失即可，不需要额外区分「本来就不在」与「刚删掉」。
func (u *minioUploader) DeleteObject(key string) error {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if err := u.client.RemoveObject(ctx, u.cfg.Bucket, key, minio.RemoveObjectOptions{}); err != nil {
		return fmt.Errorf("删除 MinIO 对象 %s 失败: %w", key, err)
	}
	return nil
}

func (u *minioUploader) Upload(file multipart.File, header *multipart.FileHeader, folder string) (string, error) {
	objectKey := genObjectKey(header, folder)

	// multipart.File 本身是 io.Reader，header.Size 已知 → 流式上传，
	// 不像 OSS/OBS 那样先 io.ReadAll 进内存（CAD/图纸类大文件会直接顶到堆上）
	_, err := u.client.PutObject(context.Background(), u.cfg.Bucket, objectKey, file, header.Size, minio.PutObjectOptions{
		ContentType: guessContentType(header),
	})
	if err != nil {
		var resp minio.ErrorResponse
		if errors.As(err, &resp) {
			switch resp.Code {
			case "NoSuchBucket":
				return "", fmt.Errorf("上传到 MinIO 失败: 桶 %q 不存在，请先执行 deploy/docker/setup-minio.sh 建桶", u.cfg.Bucket)
			case "AccessDenied", "InvalidAccessKeyId", "SignatureDoesNotMatch":
				return "", fmt.Errorf("上传到 MinIO 失败: 凭证被拒（%s），请核对 file_storage_config 的 access_key/access_secret", resp.Code)
			}
			if resp.StatusCode == http.StatusNotFound && resp.Code == "" {
				// endpoint 指到了别的服务（端口占用/反代没配）时常见：404 但不是 S3 桶错误
				return "", fmt.Errorf("上传到 MinIO 失败: %s 返回 404，请确认 endpoint 指向 MinIO S3 端口（默认 9000）而非控制台", u.cfg.Endpoint)
			}
		}
		return "", fmt.Errorf("上传到 MinIO 失败: %w", err)
	}

	url := u.objectURL(objectKey)
	if !u.secure {
		// 明文地址在 https 页面里会被浏览器按混合内容拦掉，出网前先在日志里留痕
		log.Printf("[Uploader] MinIO 返回的是 http 地址，https 页面内嵌会被混合内容拦截: %s", url)
	}
	return url, nil
}

// objectURL 拼 path-style 访问地址：{bucket_url}/{bucket}/{objectKey}
// bucket_url 末尾若已经带桶名则不重复拼（容错，避免双桶路径）
func (u *minioUploader) objectURL(objectKey string) string {
	base := resolveBaseURL(u.cfg.BucketURL, u.cfg.Endpoint)
	if !strings.HasSuffix(base, "/"+u.cfg.Bucket) {
		base = base + "/" + u.cfg.Bucket
	}
	return base + "/" + objectKey
}

// ProbeBucket 只读探桶：桶在不在、凭证能不能用、公开读有没有放开。
// 分三步是因为这三类错在当前形态下都是“保存时不报错，用户传图才发现不可用”，
// 探测把它们全部前移到管理页的「测试连接」上。
func (u *minioUploader) ProbeBucket() (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	exists, err := u.client.BucketExists(ctx, u.cfg.Bucket)
	if err != nil {
		// AK/SK 不对、端口指错、服务没起都会到这里，minio-go 会把 S3 错误码带在 err 里
		return "", fmt.Errorf("连不上 %s 上的桶 %s：%w", u.cfg.Endpoint, u.cfg.Bucket, err)
	}
	if !exists {
		return "", fmt.Errorf("桶 %q 不存在：先建桶并放开匿名 GetObject（参考 deploy/docker/setup-minio.sh）", u.cfg.Bucket)
	}

	base := resolveBaseURL(u.cfg.BucketURL, u.cfg.Endpoint)
	msg := fmt.Sprintf("桶 %s 可达，写入地址 %s", u.cfg.Bucket, base+"/"+u.cfg.Bucket)
	if warn := probePublicRead(base + "/" + u.cfg.Bucket + "/.probe"); warn != "" {
		msg += "；" + warn
	}
	return msg, nil
}

// probePublicRead 用一个不存在的对象名匿名 GET 读地址，从状态码反推桶策略：
//   - 404 → 请求已过策略、只是对象不存在 → 公开读已放开
//   - 403 → 匿名读被拒 → 上传会成功但图片全部 403
//   - 其余/请求失败 → 读地址本身不可达（nginx location 没配、端口没放行、证书不对）
//
// 只报 warning 不报错：桶策略不属于本配置能不能保存的硬条件，而且 OSS 历史数据的
// 可读性由它自己的桶策略定，不该被 MinIO 的探测结果牵连。
func probePublicRead(readURL string) string {
	client := &http.Client{Timeout: 10 * time.Second}
	resp, err := client.Get(readURL) // 不塞 Authorization 头，模拟浏览器的匿名子资源请求
	if err != nil {
		return fmt.Sprintf("警告：读地址不可达（%v）——若 MinIO 只在服务内网可达，需反代放行 /<bucket>/ 路径并保证来源可访问", err)
	}
	defer resp.Body.Close()
	switch resp.StatusCode {
	case http.StatusNotFound:
		return ""
	case http.StatusForbidden, http.StatusUnauthorized:
		return fmt.Sprintf("警告：匿名读返回 %d，桶没放开公开读，上传后的图片/语音会全部 403", resp.StatusCode)
	default:
		return fmt.Sprintf("警告：匿名读返回 %d，非预期（本应 404），请核对读地址指向的是不是 MinIO S3 端口", resp.StatusCode)
	}
}

// guessContentType 推断 Content-Type：multipart 头里的 content-type 经常是空的，
// 留空会让 MinIO 存成 application/octet-stream，浏览器于是下载而不是预览图片
func guessContentType(header *multipart.FileHeader) string {
	if ct := header.Header.Get("Content-Type"); ct != "" && ct != "application/octet-stream" {
		return ct
	}
	if ct := mime.TypeByExtension(strings.ToLower(filepath.Ext(header.Filename))); ct != "" {
		return ct
	}
	return "application/octet-stream"
}
