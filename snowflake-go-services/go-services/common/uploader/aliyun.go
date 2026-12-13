package uploader

import (
	"fmt"
	"io"
	"mime/multipart"
	"strings"

	alioss "github.com/aliyun/aliyun-oss-go-sdk/oss"
)

func init() {
	Register("aliyun-oss", newAliyun)
}

// aliyunUploader 阿里云 OSS 上传器
type aliyunUploader struct {
	client *alioss.Client
	cfg    Config
}

func newAliyun(cfg Config) (Uploader, error) {
	client, err := alioss.New(cfg.Endpoint, cfg.AccessKey, cfg.AccessSecret)
	if err != nil {
		return nil, fmt.Errorf("创建阿里云 OSS 客户端失败: %w", err)
	}
	return &aliyunUploader{client: client, cfg: cfg}, nil
}

func (u *aliyunUploader) Provider() string { return "aliyun-oss" }

// StorageConfig 供文件管理页显示「当前看的是哪个桶」
func (u *aliyunUploader) StorageConfig() Config { return u.cfg }

// ObjectURL OSS 是虚拟主机风格，bucket_url 已含桶名，直接拼 key
func (u *aliyunUploader) ObjectURL(key string) string {
	return fmt.Sprintf("%s/%s", resolveBaseURL(u.cfg.BucketURL, u.cfg.Endpoint), key)
}

// ListObjects 列举桶内对象（Marker 翻页，凑够 max 就停）
func (u *aliyunUploader) ListObjects(prefix string, max int) ([]ObjectInfo, error) {
	bucket, err := u.client.Bucket(u.cfg.Bucket)
	if err != nil {
		return nil, fmt.Errorf("获取 OSS bucket 失败: %w", err)
	}
	out := make([]ObjectInfo, 0, 128)
	marker := ""
	for len(out) < max {
		res, err := bucket.ListObjects(alioss.Prefix(prefix), alioss.Marker(marker), alioss.MaxKeys(1000))
		if err != nil {
			return nil, fmt.Errorf("列举 OSS 对象失败: %w", err)
		}
		for _, o := range res.Objects {
			// 目录占位对象（key 以 / 结尾）不是用户上传的文件，与 MinIO 保持一致
			if strings.HasSuffix(o.Key, "/") {
				continue
			}
			out = append(out, ObjectInfo{Key: o.Key, Size: o.Size, LastModified: o.LastModified, URL: u.ObjectURL(o.Key)})
			if len(out) >= max {
				break
			}
		}
		// 某些实现不回 NextMarker，用最后一条 key 兜底推进，否则会卡在同一页
		if !res.IsTruncated {
			break
		}
		next := res.NextMarker
		if next == "" && len(res.Objects) > 0 {
			next = res.Objects[len(res.Objects)-1].Key
		}
		if next == "" || next == marker {
			break
		}
		marker = next
	}
	return out, nil
}

// DeleteObject 物理删除，不可恢复
func (u *aliyunUploader) DeleteObject(key string) error {
	bucket, err := u.client.Bucket(u.cfg.Bucket)
	if err != nil {
		return fmt.Errorf("获取 OSS bucket 失败: %w", err)
	}
	if err := bucket.DeleteObject(key); err != nil {
		return fmt.Errorf("删除 OSS 对象 %s 失败: %w", key, err)
	}
	return nil
}

// ProbeBucket 只读探桶，给管理页「测试连接」用。
// 无权访问时 OSS 也回「不存在」，所以文案不假装能区分这两种错。
func (u *aliyunUploader) ProbeBucket() (string, error) {
	exists, err := u.client.IsBucketExist(u.cfg.Bucket)
	if err != nil {
		return "", fmt.Errorf("连不上 OSS（endpoint=%s）: %w", u.cfg.Endpoint, err)
	}
	if !exists {
		return "", fmt.Errorf("桶 %q 不存在或当前密钥无权访问", u.cfg.Bucket)
	}
	return fmt.Sprintf("桶 %s 可达，访问地址 %s", u.cfg.Bucket, resolveBaseURL(u.cfg.BucketURL, u.cfg.Endpoint)), nil
}

func (u *aliyunUploader) Upload(file multipart.File, header *multipart.FileHeader, folder string) (string, error) {
	bucket, err := u.client.Bucket(u.cfg.Bucket)
	if err != nil {
		return "", fmt.Errorf("获取 OSS bucket 失败: %w", err)
	}

	objectKey := genObjectKey(header, folder)

	content, err := io.ReadAll(file)
	if err != nil {
		return "", fmt.Errorf("读取文件内容失败: %w", err)
	}

	if err := bucket.PutObject(objectKey, strings.NewReader(string(content))); err != nil {
		return "", fmt.Errorf("上传到 OSS 失败: %w", err)
	}

	// 设置文件公开读
	if err := bucket.SetObjectACL(objectKey, alioss.ACLPublicRead); err != nil {
		// 非致命错误，仅记录
		fmt.Printf("[Uploader] 设置 OSS 文件 ACL 失败: %v\n", err)
	}

	return u.ObjectURL(objectKey), nil
}
