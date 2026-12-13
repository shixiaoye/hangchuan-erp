package uploader

import (
	"mime/multipart"
	"net/textproto"
	"testing"
)

func TestNewMinioEndpointParsing(t *testing.T) {
	base := Config{Provider: "minio", Bucket: "erppublic", AccessKey: "ak", AccessSecret: "sk"}

	cases := []struct {
		name       string
		endpoint   string
		wantSecure bool
		wantErr    bool
	}{
		{name: "http 前缀走明文", endpoint: "http://127.0.0.1:9000", wantSecure: false},
		{name: "IP 带端口走明文", endpoint: "http://127.0.0.1:9000", wantSecure: false},
		{name: "https 前缀走 TLS", endpoint: "https://www.example.com", wantSecure: true},
		{name: "不带 scheme 默认 TLS", endpoint: "minio.internal:9000", wantSecure: true},
		{name: "末尾斜杠被剥掉", endpoint: "http://127.0.0.1:9000/", wantSecure: false},
		{name: "endpoint 为空报错", endpoint: "", wantErr: true},
		{name: "只有 scheme 报错", endpoint: "http://", wantErr: true},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			cfg := base
			cfg.Endpoint = c.endpoint
			u, err := newMinio(cfg)
			if c.wantErr {
				if err == nil {
					t.Fatalf("期望报错，实际返回了 uploader")
				}
				return
			}
			if err != nil {
				t.Fatalf("newMinio 报错: %v", err)
			}
			mu := u.(*minioUploader)
			if mu.secure != c.wantSecure {
				t.Errorf("secure = %v, 期望 %v", mu.secure, c.wantSecure)
			}
		})
	}
}

// bucket 名只出现在 endpoint 里、不在 bucket_url 里，path-style URL 必须由 objectURL 补出来；
// 补错不会报错，只会让前端拿到 404 图片，所以这块单独钉住
func TestMinioObjectURL(t *testing.T) {
	cases := []struct {
		name      string
		bucketURL string
		endpoint  string
		want      string
	}{
		{
			name:      "线上域名形态：补桶名",
			bucketURL: "https://www.example.com",
			want:      "https://www.example.com/erppublic/image/1.png",
		},
		{
			name:      "开发测试 IP 形态：补桶名并保留端口",
			bucketURL: "http://127.0.0.1:9000",
			want:      "http://127.0.0.1:9000/erppublic/image/1.png",
		},
		{
			name:      "域名已含桶名：不重复拼",
			bucketURL: "https://www.example.com/erppublic",
			want:      "https://www.example.com/erppublic/image/1.png",
		},
		{
			name:      "bucket_url 末尾斜杠不影响",
			bucketURL: "https://www.example.com/",
			want:      "https://www.example.com/erppublic/image/1.png",
		},
		{
			name:      "bucket_url 为空回落 endpoint，IP 形补 http",
			bucketURL: "",
			endpoint:  "127.0.0.1:9000",
			want:      "http://127.0.0.1:9000/erppublic/image/1.png",
		},
		{
			name:      "bucket_url 不带协议时域名补 https",
			bucketURL: "www.example.com",
			want:      "https://www.example.com/erppublic/image/1.png",
		},
		{
			name:      "bucket_url 不带协议时 IP 补 http（补成 https 会直接连不上）",
			bucketURL: "127.0.0.1:9000",
			want:      "http://127.0.0.1:9000/erppublic/image/1.png",
		},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			u := &minioUploader{cfg: Config{Bucket: "erppublic", BucketURL: c.bucketURL, Endpoint: c.endpoint}}
			if got := u.objectURL("image/1.png"); got != c.want {
				t.Errorf("objectURL = %q, 期望 %q", got, c.want)
			}
		})
	}
}

// Content-Type 留空会被存成 octet-stream，浏览器变成下载而不是预览
func TestGuessContentType(t *testing.T) {
	cases := []struct {
		name     string
		fileName string
		headerCT string
		want     string
	}{
		{name: "multipart 头里的类型优先", fileName: "a.bin", headerCT: "image/jpeg", want: "image/jpeg"},
		{name: "octet-stream 视为无效、按扩展名推", fileName: "a.png", headerCT: "application/octet-stream", want: "image/png"},
		{name: "无类型按扩展名推", fileName: "照片.PNG", want: "image/png"},
		{name: "未知扩展名兜底 octet-stream", fileName: "model.zqx", want: "application/octet-stream"},
		{name: "无扩展名兜底 octet-stream", fileName: "README", want: "application/octet-stream"},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			h := &multipart.FileHeader{Filename: c.fileName}
			if c.headerCT != "" {
				h.Header = textproto.MIMEHeader{"Content-Type": []string{c.headerCT}}
			}
			if got := guessContentType(h); got != c.want {
				t.Errorf("guessContentType = %q, 期望 %q", got, c.want)
			}
		})
	}
}
