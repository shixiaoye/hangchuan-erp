package uploader

import "testing"

// key 来自前端请求，删除前必须挡住畸形输入：空 key / 绝对路径 / 路径片段 / 控制字符
func TestInvalidObjectKeyReason(t *testing.T) {
	cases := []struct {
		name  string
		key   string
		valid bool
	}{
		{name: "正常 key", key: "image/1750000000000.png", valid: true},
		{name: "语音 key", key: "voice/1750000000001.mp3", valid: true},
		{name: "带空格但非空", key: "image/a b.png", valid: true},
		{name: "空 Key 拒绝", key: "", valid: false},
		{name: "全空白拒绝", key: "   ", valid: false},
		{name: "绝对路径拒绝", key: "/image/1.png", valid: false},
		{name: "路径片段拒绝", key: "image/../../etc/passwd", valid: false},
		{name: "控制字符拒绝", key: "image/a\x00b.png", valid: false},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			why := InvalidObjectKeyReason(c.key)
			if c.valid && why != "" {
				t.Errorf("期望合法，实际被拒: %s", why)
			}
			if !c.valid && why == "" {
				t.Errorf("期望拒绝，实际通过")
			}
		})
	}
}

// 文件管理页依赖这三个可选能力。任一厂商漏实现，页面就会在该厂商下静默变成
// 「不支持浏览/删除」，所以用编译期断言 + 构造实例双重钉住。
func TestBuiltinProvidersImplementObjectManagement(t *testing.T) {
	builders := map[string]func() (Uploader, error){
		"minio": func() (Uploader, error) {
			return newMinio(Config{
				Provider: "minio", Bucket: "erppublic",
				Endpoint: "http://127.0.0.1:9000", BucketURL: "http://127.0.0.1:9000",
				AccessKey: "ak", AccessSecret: "sk",
			})
		},
		"aliyun-oss": func() (Uploader, error) {
			return newAliyun(Config{
				Provider: "aliyun-oss", Bucket: "erppublic",
				Endpoint: "oss.example.com", BucketURL: "erppublic.oss.example.com",
				AccessKey: "ak", AccessSecret: "sk",
			})
		},
		"huawei-obs": func() (Uploader, error) {
			return newHuawei(Config{
				Provider: "huawei-obs", Bucket: "erppublic",
				Endpoint: "https://obs.cn-north-4.myhuaweicloud.com", BucketURL: "https://erppublic.obs.cn-north-4.myhuaweicloud.com",
				AccessKey: "ak", AccessSecret: "sk",
			})
		},
	}

	for name, build := range builders {
		t.Run(name, func(t *testing.T) {
			u, err := build()
			if err != nil {
				t.Fatalf("构造上传器失败: %v", err)
			}
			if _, ok := u.(ObjectLister); !ok {
				t.Error("未实现 ObjectLister（文件管理页无法列出对象）")
			}
			if _, ok := u.(ObjectDeleter); !ok {
				t.Error("未实现 ObjectDeleter（文件管理页无法删除）")
			}
			if _, ok := u.(ObjectURLer); !ok {
				t.Error("未实现 ObjectURLer（无法拼出展示地址/引用比对）")
			}
			if _, ok := u.(Configurer); !ok {
				t.Error("未实现 Configurer（页面无法显示当前桶）")
			}
		})
	}
}

// OSS/OBS 是虚拟主机风格，bucket_url 已含桶名：地址里不能再出现第二段桶名，
// 否则与上传时返回的 URL 不一致，引用检查会永远查不到
func TestVendorObjectURL(t *testing.T) {
	ali, err := newAliyun(Config{
		Provider: "aliyun-oss", Bucket: "snowflakeerp",
		Endpoint: "oss.example.com", BucketURL: "bucket.example.com",
		AccessKey: "ak", AccessSecret: "sk",
	})
	if err != nil {
		t.Fatalf("构造 OSS 上传器失败: %v", err)
	}
	if got, want := ali.(*aliyunUploader).ObjectURL("image/1.png"), "https://bucket.example.com/image/1.png"; got != want {
		t.Errorf("OSS ObjectURL = %q, 期望 %q", got, want)
	}

	obs, err := newHuawei(Config{
		Provider: "huawei-obs", Bucket: "erppublic",
		Endpoint: "https://obs.cn-north-4.myhuaweicloud.com", BucketURL: "https://erppublic.obs.cn-north-4.myhuaweicloud.com",
		AccessKey: "ak", AccessSecret: "sk",
	})
	if err != nil {
		t.Fatalf("构造 OBS 上传器失败: %v", err)
	}
	if got, want := obs.(*huaweiUploader).ObjectURL("voice/1.mp3"), "https://erppublic.obs.cn-north-4.myhuaweicloud.com/voice/1.mp3"; got != want {
		t.Errorf("OBS ObjectURL = %q, 期望 %q", got, want)
	}
}
