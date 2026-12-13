package redis

import (
	"context"
	"log"
	"time"

	"github.com/redis/go-redis/v9"
	"github.com/snowflake/erp/common/config"
)

var (
	// Client 全局 Redis 客户端
	Client *redis.Client
)

// Init 初始化 Redis 连接
func Init(cfg *config.RedisConfig) *redis.Client {
	opts := &redis.Options{
		Addr:         cfg.Host + ":" + itoa(cfg.Port),
		Password:     cfg.Password,
		DB:           cfg.DB,
		DialTimeout:  5 * time.Second,
		ReadTimeout:  3 * time.Second,
		WriteTimeout: 3 * time.Second,
		PoolSize:     20,
		MinIdleConns: 5,
	}

	client := redis.NewClient(opts)

	// 测试连接
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	if err := client.Ping(ctx).Err(); err != nil {
		log.Printf("[Redis] 连接警告: %v (将在无Redis模式下运行)", err)
		Client = nil
		return nil
	}

	Client = client
	log.Printf("[Redis] 已连接 %s:%d", cfg.Host, cfg.Port)
	return client
}

// GetClient 获取 Redis 客户端
func GetClient() *redis.Client {
	return Client
}

// Close 关闭 Redis 连接
func Close() {
	if Client != nil {
		Client.Close()
	}
}

// ======================== Token 黑名单 ========================

// TokenBlacklistKey Redis key 前缀
const TokenBlacklistPrefix = "token:blacklist:"

// AddToBlacklist 将 Token 加入黑名单
func AddToBlacklist(ctx context.Context, token string, expiration time.Duration) error {
	if Client == nil {
		return nil
	}
	return Client.Set(ctx, TokenBlacklistPrefix+token, "1", expiration).Err()
}

// IsBlacklisted 检查 Token 是否在黑名单中
func IsBlacklisted(ctx context.Context, token string) (bool, error) {
	if Client == nil {
		return false, nil
	}
	exists, err := Client.Exists(ctx, TokenBlacklistPrefix+token).Result()
	return exists > 0, err
}

// ======================== 验证码缓存 ========================

const CaptchaPrefix = "captcha:"

// SetCaptcha 存储验证码
func SetCaptcha(ctx context.Context, uuid, code string, expiration time.Duration) error {
	if Client == nil {
		return nil
	}
	return Client.Set(ctx, CaptchaPrefix+uuid, code, expiration).Err()
}

// GetCaptcha 获取并删除验证码
func GetCaptcha(ctx context.Context, uuid string) (string, error) {
	if Client == nil {
		return "", nil
	}
	code, err := Client.GetDel(ctx, CaptchaPrefix+uuid).Result()
	if err == redis.Nil {
		return "", nil
	}
	return code, err
}

// ======================== 用户会话缓存 ========================

const SessionPrefix = "session:"

// SetUserSession 缓存用户信息
func SetUserSession(ctx context.Context, userID int64, data interface{}, expiration time.Duration) error {
	if Client == nil {
		return nil
	}
	return Client.Set(ctx, SessionPrefix+itoa64(userID), data, expiration).Err()
}

// GetUserSession 获取用户缓存
func GetUserSession(ctx context.Context, userID int64) (string, error) {
	if Client == nil {
		return "", nil
	}
	return Client.Get(ctx, SessionPrefix+itoa64(userID)).Result()
}

// ======================== 辅助函数 ========================

func itoa(i int) string {
	return itoa64(int64(i))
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
