package nacos

import (
	"log"

	"github.com/nacos-group/nacos-sdk-go/v2/clients"
	"github.com/nacos-group/nacos-sdk-go/v2/clients/naming_client"
	"github.com/nacos-group/nacos-sdk-go/v2/common/constant"
	"github.com/nacos-group/nacos-sdk-go/v2/vo"
	"github.com/snowflake/erp/common/config"
)

var (
	// NamingClient Nacos 服务注册与发现客户端
	NamingClient naming_client.INamingClient
	// IsEnabled Nacos 是否可用
	IsEnabled = false
)

// Init 初始化 Nacos 客户端
func Init(cfg *config.NacosConfig) {
	if cfg.Host == "" || cfg.Port == 0 {
		log.Println("[Nacos] 未配置，跳过服务注册")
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

	client, err := clients.NewNamingClient(
		vo.NacosClientParam{
			ClientConfig:  &clientConfig,
			ServerConfigs: serverConfig,
		},
	)
	if err != nil {
		log.Printf("[Nacos] 客户端创建失败: %v", err)
		return
	}

	NamingClient = client
	IsEnabled = true
	log.Printf("[Nacos] 已连接 %s:%d", cfg.Host, cfg.Port)
}

// RegisterService 注册服务到 Nacos
func RegisterService(serviceName string, ip string, port int) {
	if !IsEnabled || NamingClient == nil {
		log.Printf("[Nacos] 跳过服务注册: %s", serviceName)
		return
	}

	_, err := NamingClient.RegisterInstance(vo.RegisterInstanceParam{
		Ip:          ip,
		Port:        uint64(port),
		ServiceName: serviceName,
		Weight:      10,
		Enable:      true,
		Healthy:     true,
		Ephemeral:   true,
	})
	if err != nil {
		log.Printf("[Nacos] 服务注册失败 %s: %v", serviceName, err)
		return
	}
	log.Printf("[Nacos] 服务注册成功: %s -> %s:%d", serviceName, ip, port)
}

// DeregisterService 从 Nacos 注销服务
func DeregisterService(serviceName string, ip string, port int) {
	if !IsEnabled || NamingClient == nil {
		return
	}
	_, err := NamingClient.DeregisterInstance(vo.DeregisterInstanceParam{
		Ip:          ip,
		Port:        uint64(port),
		ServiceName: serviceName,
		Ephemeral:   true,
	})
	if err != nil {
		log.Printf("[Nacos] 服务注销失败 %s: %v", serviceName, err)
	}
}

// GetServiceAddress 从 Nacos 获取服务地址
// 返回 "ip:port" 格式的地址
func GetServiceAddress(serviceName string) (string, error) {
	if !IsEnabled || NamingClient == nil {
		return "", nil
	}

	instance, err := NamingClient.SelectOneHealthyInstance(vo.SelectOneHealthInstanceParam{
		ServiceName: serviceName,
		GroupName:   "DEFAULT_GROUP",
	})
	if err != nil {
		return "", err
	}

	return instance.Ip + ":" + itoa64(int64(instance.Port)), nil
}

// ListServiceAddresses 获取服务的所有实例地址
func ListServiceAddresses(serviceName string) ([]string, error) {
	if !IsEnabled || NamingClient == nil {
		return nil, nil
	}

	instances, err := NamingClient.SelectInstances(vo.SelectInstancesParam{
		ServiceName: serviceName,
		GroupName:   "DEFAULT_GROUP",
		HealthyOnly: true,
	})
	if err != nil {
		return nil, err
	}

	var addresses []string
	for _, inst := range instances {
		addresses = append(addresses, inst.Ip+":"+itoa64(int64(inst.Port)))
	}
	return addresses, nil
}

func itoa64(i int64) string {
	if i == 0 {
		return "0"
	}
	var buf [20]byte
	pos := len(buf)
	neg := i < 0
	if neg {
		i = -i
	}
	for i > 0 {
		pos--
		buf[pos] = byte('0' + i%10)
		i /= 10
	}
	if neg {
		pos--
		buf[pos] = '-'
	}
	return string(buf[pos:])
}
