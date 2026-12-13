package nacos

import (
	"log"

	"github.com/nacos-group/nacos-sdk-go/v2/clients"
	"github.com/nacos-group/nacos-sdk-go/v2/clients/config_client"
	"github.com/nacos-group/nacos-sdk-go/v2/common/constant"
	"github.com/nacos-group/nacos-sdk-go/v2/vo"
	"github.com/snowflake/erp/common/config"
)

var (
	// ConfigClient Nacos 配置中心客户端
	ConfigClient  config_client.IConfigClient
	configEnabled = false
)

// ConfigEnabled 配置中心是否可用
func ConfigEnabled() bool {
	return configEnabled && ConfigClient != nil
}

// InitConfigClient 初始化 Nacos 配置中心客户端
// 与注册客户端共用一个命名空间配置
func InitConfigClient(cfg *config.NacosConfig) {
	if cfg.Host == "" || cfg.Port == 0 {
		log.Println("[Nacos] 未配置，跳过配置中心初始化")
		return
	}

	serverConfig := []constant.ServerConfig{
		*constant.NewServerConfig(cfg.Host, uint64(cfg.Port)),
	}

	clientConfig := *constant.NewClientConfig(
		constant.WithNamespaceId(cfg.Namespace),
		constant.WithTimeoutMs(5000),
		constant.WithNotLoadCacheAtStart(true),
		constant.WithLogDir("/tmp/nacos/log"),
		constant.WithCacheDir("/tmp/nacos/cache"),
		constant.WithLogLevel("error"),
	)

	client, err := clients.NewConfigClient(
		vo.NacosClientParam{
			ClientConfig:  &clientConfig,
			ServerConfigs: serverConfig,
		},
	)
	if err != nil {
		log.Printf("[Nacos] 配置中心客户端创建失败: %v", err)
		return
	}

	ConfigClient = client
	configEnabled = true
	// 措辞修正：NewConfigClient 只是构造客户端，不会真的建连接，所以这里不能写"已连接"。
	// 更阴的是 nacos-sdk-go 会把拉到的配置缓存在 /tmp/nacos/cache/config/，地址填错/服务不可达
	// 时 GetConfig 仍会从快照返回旧内容，日志上只会看到"已加载 xxx.yml"而没有任何异常。
	// 排查"改了 Nacos 配置但不生效"时，先 rm -rf /tmp/nacos 再看。
	log.Printf("[Nacos] 配置中心客户端已初始化 %s:%d (namespace=%s，未校验连通性)", cfg.Host, cfg.Port, cfg.Namespace)
}

// LoadConfig 从 Nacos 拉取配置文件内容
// dataId 如 common-dev.yml、snowflake-auth-dev.yml
func LoadConfig(dataID, group string) (string, error) {
	if !ConfigEnabled() {
		return "", nil
	}
	content, err := ConfigClient.GetConfig(vo.ConfigParam{
		DataId: dataID,
		Group:  group,
	})
	if err != nil {
		return "", err
	}
	return content, nil
}

// ListenConfig 监听配置变更，onChange 接收最新配置内容
func ListenConfig(dataID, group string, onChange func(string)) {
	if !ConfigEnabled() {
		return
	}
	err := ConfigClient.ListenConfig(vo.ConfigParam{
		DataId: dataID,
		Group:  group,
		OnChange: func(namespace, group, dataId, data string) {
			log.Printf("[Nacos] 配置变更: %s (namespace=%s, group=%s)", dataId, namespace, group)
			onChange(data)
		},
	})
	if err != nil {
		log.Printf("[Nacos] 监听配置失败 %s: %v", dataID, err)
	}
}
