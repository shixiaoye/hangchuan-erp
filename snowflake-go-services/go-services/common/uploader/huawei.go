package uploader

import (
	"fmt"
	"io"
	"mime/multipart"
	"strings"

	obs "github.com/huaweicloud/huaweicloud-sdk-go-obs/obs"
)

func init() {
	Register("huawei-obs", newHuawei)
}

// huaweiUploader 华为云 OBS 上传器
type huaweiUploader struct {
	client *obs.ObsClient
	cfg    Config
}

func newHuawei(cfg Config) (Uploader, error) {
	// OBS Endpoint 需带协议，如 https://obs.cn-north-4.myhuaweicloud.com
	if !strings.HasPrefix(cfg.Endpoint, "http") {
		cfg.Endpoint = "https://" + cfg.Endpoint
	}
	client, err := obs.New(cfg.AccessKey, cfg.AccessSecret, cfg.Endpoint)
	if err != nil {
		return nil, fmt.Errorf("创建华为云 OBS 客户端失败: %w", err)
	}
	return &huaweiUploader{client: client, cfg: cfg}, nil
}

func (u *huaweiUploader) Provider() string { return "huawei-obs" }

// StorageConfig 供文件管理页显示「当前看的是哪个桶」
func (u *huaweiUploader) StorageConfig() Config { return u.cfg }

// ObjectURL OBS 是虚拟主机风格，bucket_url 已含桶名，直接拼 key
func (u *huaweiUploader) ObjectURL(key string) string {
	return fmt.Sprintf("%s/%s", resolveBaseURL(u.cfg.BucketURL, u.cfg.Endpoint), key)
}

// ListObjects 列举桶内对象（Marker 翻页，凑够 max 就停）
func (u *huaweiUploader) ListObjects(prefix string, max int) ([]ObjectInfo, error) {
	out := make([]ObjectInfo, 0, 128)
	marker := ""
	for len(out) < max {
		res, err := u.client.ListObjects(&obs.ListObjectsInput{
			ListObjsInput: obs.ListObjsInput{Prefix: prefix, MaxKeys: 1000},
			Bucket:        u.cfg.Bucket,
			Marker:        marker,
		})
		if err != nil {
			return nil, fmt.Errorf("列举 OBS 对象失败: %w", err)
		}
		for _, o := range res.Contents {
			// 目录占位对象（key 以 / 结尾）不是用户上传的文件，与 MinIO 保持一致
			if strings.HasSuffix(o.Key, "/") {
				continue
			}
			out = append(out, ObjectInfo{Key: o.Key, Size: o.Size, LastModified: o.LastModified, URL: u.ObjectURL(o.Key)})
			if len(out) >= max {
				break
			}
		}
		if !res.IsTruncated {
			break
		}
		// NextMarker 在未带 delimiter 时可能为空，用最后一条 key 兜底推进
		next := res.NextMarker
		if next == "" && len(res.Contents) > 0 {
			next = res.Contents[len(res.Contents)-1].Key
		}
		if next == "" || next == marker {
			break
		}
		marker = next
	}
	return out, nil
}

// DeleteObject 物理删除，不可恢复
func (u *huaweiUploader) DeleteObject(key string) error {
	if _, err := u.client.DeleteObject(&obs.DeleteObjectInput{Bucket: u.cfg.Bucket, Key: key}); err != nil {
		return fmt.Errorf("删除 OBS 对象 %s 失败: %w", key, err)
	}
	return nil
}

// ProbeBucket 只读探桶（GetBucketMetadata 需要 GetBucketMetadata 权限，
// 比一个纯列举接口更接近“本密钥能不能写这个桶”的真实条件）。
func (u *huaweiUploader) ProbeBucket() (string, error) {
	if _, err := u.client.GetBucketMetadata(&obs.GetBucketMetadataInput{Bucket: u.cfg.Bucket}); err != nil {
		return "", fmt.Errorf("探测 OBS 桶 %s 失败（endpoint/密钥/桶名 之一不对）: %w", u.cfg.Bucket, err)
	}
	return fmt.Sprintf("桶 %s 可达，访问地址 %s", u.cfg.Bucket, resolveBaseURL(u.cfg.BucketURL, u.cfg.Endpoint)), nil
}

func (u *huaweiUploader) Upload(file multipart.File, header *multipart.FileHeader, folder string) (string, error) {
	objectKey := genObjectKey(header, folder)

	content, err := io.ReadAll(file)
	if err != nil {
		return "", fmt.Errorf("读取文件内容失败: %w", err)
	}

	input := &obs.PutObjectInput{
		PutObjectBasicInput: obs.PutObjectBasicInput{
			ObjectOperationInput: obs.ObjectOperationInput{
				Bucket: u.cfg.Bucket,
				Key:    objectKey,
				ACL:    obs.AclPublicRead,
			},
		},
		Body: strings.NewReader(string(content)),
	}
	if _, err := u.client.PutObject(input); err != nil {
		return "", fmt.Errorf("上传到 OBS 失败: %w", err)
	}

	return u.ObjectURL(objectKey), nil
}
