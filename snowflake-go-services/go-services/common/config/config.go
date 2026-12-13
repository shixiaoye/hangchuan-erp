package config

import (
	"fmt"
	"os"
	"strconv"
	"time"

	"gopkg.in/yaml.v3"
)

// Config 应用配置
type Config struct {
	App      AppConfig      `yaml:"app"`
	Server   ServerConfig   `yaml:"server"`
	Database DatabaseConfig `yaml:"database"`
	Redis    RedisConfig    `yaml:"redis"`
	JWT      JWTConfig      `yaml:"jwt"`
	Nacos    NacosConfig    `yaml:"nacos"`
	Log      LogConfig      `yaml:"log"`
	OSS      OSSConfig      `yaml:"oss"`
	JPush    JPushConfig    `yaml:"jpush"`
}

type AppConfig struct {
	Name    string `yaml:"name"`
	Env     string `yaml:"env"`
	Version string `yaml:"version"`
}

type ServerConfig struct {
	Host         string   `yaml:"host"`
	Port         int      `yaml:"port"`
	ReadTimeout  Duration `yaml:"read_timeout"`
	WriteTimeout Duration `yaml:"write_timeout"`
	Mode         string   `yaml:"mode"` // debug, release, test
}

type DatabaseConfig struct {
	Driver   string `yaml:"driver"` // mysql, postgres
	Host     string `yaml:"host"`
	Port     int    `yaml:"port"`
	Username string `yaml:"username"`
	Password string `yaml:"password"`
	DBName   string `yaml:"db_name"`
	Charset  string `yaml:"charset"`
	MaxIdle  int    `yaml:"max_idle"`
	MaxOpen  int    `yaml:"max_open"`
}

type RedisConfig struct {
	Host     string `yaml:"host"`
	Port     int    `yaml:"port"`
	Password string `yaml:"password"`
	DB       int    `yaml:"db"`
}

type JWTConfig struct {
	Secret     string   `yaml:"secret"`
	Expire     Duration `yaml:"expire"`
	Issuer     string   `yaml:"issuer"`
	RefreshExp Duration `yaml:"refresh_exp"`
}

type NacosConfig struct {
	Host      string `yaml:"host"`
	Port      int    `yaml:"port"`
	Namespace string `yaml:"namespace"`
	Group     string `yaml:"group"`
	DataID    string `yaml:"data_id"`
}

type LogConfig struct {
	Level    string `yaml:"level"`  // debug, info, warn, error
	Format   string `yaml:"format"` // json, text
	Output   string `yaml:"output"` // stdout, file
	FilePath string `yaml:"file_path"`
}

type OSSConfig struct {
	Endpoint     string `yaml:"endpoint"`
	Bucket       string `yaml:"bucket"`
	BucketURL    string `yaml:"bucket_url"`
	AccessKey    string `yaml:"access_key"`
	AccessSecret string `yaml:"access_secret"`
	Region       string `yaml:"region"`
}

// JPushConfig 极光推送配置
// APIBase 可配置为极光北京机房地址 https://bjapi.push.jiguang.cn/v3
// PushURL 默认 https://api.jpush.cn/v3/push（APP 位于非北京机房时使用）
// 五端 APP 各自独立极光应用：顶层 app_key/master_secret 为默认应用（/push 不带 app 时使用），
// Apps 按应用名（business/purchase/supplier 等）配置各端凭据，/push 带 app=<name> 时选用
type JPushConfig struct {
	AppKey       string                    `yaml:"app_key"`
	MasterSecret string                    `yaml:"master_secret"`
	PushURL      string                    `yaml:"push_url"`
	Apps         map[string]JPushAppConfig `yaml:"apps"`
}

// JPushAppConfig 单个端应用的极光凭据（apps 子配置项）
type JPushAppConfig struct {
	AppKey       string `yaml:"app_key"`
	MasterSecret string `yaml:"master_secret"`
	PushURL      string `yaml:"push_url"`
}

// Duration 支持 YAML 字符串形式的时间段（如 "24h"），同时兼容数字纳秒
type Duration time.Duration

// UnmarshalYAML 解析 yaml 节点为 Duration
// 支持 "24h" 字符串与整数（纳秒）
func (d *Duration) UnmarshalYAML(value *yaml.Node) error {
	if value.Kind == yaml.ScalarNode {
		var s string
		if err := value.Decode(&s); err == nil {
			if dur, err := time.ParseDuration(s); err == nil {
				*d = Duration(dur)
				return nil
			}
			// 尝试数字（秒）
			if sec, err := strconv.ParseFloat(s, 64); err == nil {
				*d = Duration(time.Duration(sec * float64(time.Second)))
				return nil
			}
		}
		var n int64
		if err := value.Decode(&n); err == nil {
			*d = Duration(n)
			return nil
		}
	}
	return fmt.Errorf("invalid duration: %v", value.Value)
}

// Load 加载配置（优先级：环境变量 > 默认值）
func Load() *Config {
	return &Config{
		App: AppConfig{
			Name:    getEnv("APP_NAME", "snowflake-erp"),
			Env:     getEnv("APP_ENV", "development"),
			Version: getEnv("APP_VERSION", "1.0.0"),
		},
		Server: ServerConfig{
			Host:         getEnv("SERVER_HOST", "0.0.0.0"),
			Port:         getEnvInt("SERVER_PORT", 8080),
			ReadTimeout:  Duration(time.Second * 10),
			WriteTimeout: Duration(time.Second * 10),
			Mode:         getEnv("SERVER_MODE", "debug"),
		},
		Database: DatabaseConfig{
			Driver:   getEnv("DB_DRIVER", "mysql"),
			Host:     getEnv("DB_HOST", "127.0.0.1"),
			Port:     getEnvInt("DB_PORT", 3306),
			Username: getEnv("DB_USERNAME", "root"),
			Password: getEnv("DB_PASSWORD", ""),
			DBName:   getEnv("DB_NAME", "snowflake_erp"),
			Charset:  getEnv("DB_CHARSET", "utf8mb4"),
			MaxIdle:  getEnvInt("DB_MAX_IDLE", 10),
			MaxOpen:  getEnvInt("DB_MAX_OPEN", 100),
		},
		Redis: RedisConfig{
			Host:     getEnv("REDIS_HOST", "127.0.0.1"),
			Port:     getEnvInt("REDIS_PORT", 6379),
			Password: getEnv("REDIS_PASSWORD", ""),
			DB:       getEnvInt("REDIS_DB", 0),
		},
		JWT: JWTConfig{
			Secret:     getEnv("JWT_SECRET", "change-me-in-production"),
			Expire:     Duration(time.Hour * 24),
			Issuer:     "snowflake-erp",
			RefreshExp: Duration(time.Hour * 24 * 7),
		},
		Nacos: NacosConfig{
			Host:      getEnv("NACOS_HOST", "127.0.0.1"),
			Port:      getEnvInt("NACOS_PORT", 8848),
			Namespace: getEnv("NACOS_NAMESPACE", ""),
			Group:     getEnv("NACOS_GROUP", "DEFAULT_GROUP"),
			DataID:    getEnv("NACOS_DATAID", ""),
		},
		Log: LogConfig{
			Level:  getEnv("LOG_LEVEL", "debug"),
			Format: getEnv("LOG_FORMAT", "text"),
			Output: getEnv("LOG_OUTPUT", "stdout"),
		},
		OSS: OSSConfig{
			Endpoint:     getEnv("OSS_ENDPOINT", ""),
			Bucket:       getEnv("OSS_BUCKET", ""),
			BucketURL:    getEnv("OSS_BUCKET_URL", ""),
			AccessKey:    getEnv("OSS_ACCESS_KEY", ""),
			AccessSecret: getEnv("OSS_ACCESS_SECRET", ""),
			Region:       getEnv("OSS_REGION", "cn-beijing"),
		},
		JPush: JPushConfig{
			AppKey:       getEnv("JPUSH_APP_KEY", ""),
			MasterSecret: getEnv("JPUSH_MASTER_SECRET", ""),
			PushURL:      getEnv("JPUSH_PUSH_URL", "https://api.jpush.cn/v3/push"),
		},
	}
}

// MergeFromYAML 将 YAML 配置合并到当前配置（非零字段覆盖，配置中心优先）
// 多次调用会依次覆盖，后续配置优先级更高
func (c *Config) MergeFromYAML(data []byte) error {
	var src Config
	if err := yaml.Unmarshal(data, &src); err != nil {
		return err
	}
	if src.App.Name != "" {
		c.App.Name = src.App.Name
	}
	if src.App.Env != "" {
		c.App.Env = src.App.Env
	}
	if src.App.Version != "" {
		c.App.Version = src.App.Version
	}
	if src.Server.Host != "" {
		c.Server.Host = src.Server.Host
	}
	if src.Server.Port != 0 {
		c.Server.Port = src.Server.Port
	}
	if src.Server.ReadTimeout != 0 {
		c.Server.ReadTimeout = src.Server.ReadTimeout
	}
	if src.Server.WriteTimeout != 0 {
		c.Server.WriteTimeout = src.Server.WriteTimeout
	}
	if src.Server.Mode != "" {
		c.Server.Mode = src.Server.Mode
	}
	if src.Database.Driver != "" {
		c.Database.Driver = src.Database.Driver
	}
	if src.Database.Host != "" {
		c.Database.Host = src.Database.Host
	}
	if src.Database.Port != 0 {
		c.Database.Port = src.Database.Port
	}
	if src.Database.Username != "" {
		c.Database.Username = src.Database.Username
	}
	if src.Database.Password != "" {
		c.Database.Password = src.Database.Password
	}
	if src.Database.DBName != "" {
		c.Database.DBName = src.Database.DBName
	}
	if src.Database.Charset != "" {
		c.Database.Charset = src.Database.Charset
	}
	if src.Database.MaxIdle != 0 {
		c.Database.MaxIdle = src.Database.MaxIdle
	}
	if src.Database.MaxOpen != 0 {
		c.Database.MaxOpen = src.Database.MaxOpen
	}
	if src.Redis.Host != "" {
		c.Redis.Host = src.Redis.Host
	}
	if src.Redis.Port != 0 {
		c.Redis.Port = src.Redis.Port
	}
	if src.Redis.Password != "" {
		c.Redis.Password = src.Redis.Password
	}
	if src.Redis.DB != 0 {
		c.Redis.DB = src.Redis.DB
	}
	if src.JWT.Secret != "" {
		c.JWT.Secret = src.JWT.Secret
	}
	if src.JWT.Expire != 0 {
		c.JWT.Expire = src.JWT.Expire
	}
	if src.JWT.Issuer != "" {
		c.JWT.Issuer = src.JWT.Issuer
	}
	if src.JWT.RefreshExp != 0 {
		c.JWT.RefreshExp = src.JWT.RefreshExp
	}
	if src.Nacos.Host != "" {
		c.Nacos.Host = src.Nacos.Host
	}
	if src.Nacos.Port != 0 {
		c.Nacos.Port = src.Nacos.Port
	}
	if src.Nacos.Namespace != "" {
		c.Nacos.Namespace = src.Nacos.Namespace
	}
	if src.Nacos.Group != "" {
		c.Nacos.Group = src.Nacos.Group
	}
	if src.Nacos.DataID != "" {
		c.Nacos.DataID = src.Nacos.DataID
	}
	if src.Log.Level != "" {
		c.Log.Level = src.Log.Level
	}
	if src.Log.Format != "" {
		c.Log.Format = src.Log.Format
	}
	if src.Log.Output != "" {
		c.Log.Output = src.Log.Output
	}
	if src.Log.FilePath != "" {
		c.Log.FilePath = src.Log.FilePath
	}
	if src.OSS.Endpoint != "" {
		c.OSS.Endpoint = src.OSS.Endpoint
	}
	if src.OSS.Bucket != "" {
		c.OSS.Bucket = src.OSS.Bucket
	}
	if src.OSS.BucketURL != "" {
		c.OSS.BucketURL = src.OSS.BucketURL
	}
	if src.OSS.AccessKey != "" {
		c.OSS.AccessKey = src.OSS.AccessKey
	}
	if src.OSS.AccessSecret != "" {
		c.OSS.AccessSecret = src.OSS.AccessSecret
	}
	if src.OSS.Region != "" {
		c.OSS.Region = src.OSS.Region
	}
	if src.JPush.AppKey != "" {
		c.JPush.AppKey = src.JPush.AppKey
	}
	if src.JPush.MasterSecret != "" {
		c.JPush.MasterSecret = src.JPush.MasterSecret
	}
	if src.JPush.PushURL != "" {
		c.JPush.PushURL = src.JPush.PushURL
	}
	if len(src.JPush.Apps) > 0 {
		c.JPush.Apps = src.JPush.Apps
	}
	return nil
}

// DSN 获取数据库连接字符串
func (c *DatabaseConfig) DSN() string {
	return fmt.Sprintf("%s:%s@tcp(%s:%d)/%s?charset=%s&parseTime=True&loc=Local",
		c.Username, c.Password, c.Host, c.Port, c.DBName, c.Charset)
}

func getEnv(key, defaultVal string) string {
	if val := os.Getenv(key); val != "" {
		return val
	}
	return defaultVal
}

func getEnvInt(key string, defaultVal int) int {
	if val := os.Getenv(key); val != "" {
		if i, err := strconv.Atoi(val); err == nil {
			return i
		}
	}
	return defaultVal
}
