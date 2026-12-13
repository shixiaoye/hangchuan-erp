package auth

import (
	"errors"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

var (
	ErrInvalidToken = errors.New("无效的令牌")
	ErrExpiredToken = errors.New("令牌已过期")
)

// Claims 自定义 JWT 声明
// TenantID：用户归属租户（网关注入 X-Tenant-Id 供下游服务隔离），0 表示无租户（超管）
type Claims struct {
	UserID   int64    `json:"userId"`
	Username string   `json:"username"`
	NickName string   `json:"nickName"`
	DeptID   int64    `json:"deptId"`
	TenantID int64    `json:"tenantId"`
	RoleKeys []string `json:"roleKeys"`
	Perms    []string `json:"perms"`
	jwt.RegisteredClaims
}

// TokenPair 令牌对
type TokenPair struct {
	AccessToken  string `json:"accessToken"`
	RefreshToken string `json:"refreshToken"`
	ExpiresIn    int64  `json:"expiresIn"`
}

// JWTService JWT 服务
type JWTService struct {
	secret     []byte
	issuer     string
	expire     time.Duration
	refreshExp time.Duration
}

// NewJWTService 创建 JWT 服务
func NewJWTService(secret string, expire, refreshExp time.Duration) *JWTService {
	return &JWTService{
		secret:     []byte(secret),
		issuer:     "snowflake-erp",
		expire:     expire,
		refreshExp: refreshExp,
	}
}

// GenerateToken 生成令牌（tenantID：用户归属租户，0 为无租户/超管）
func (s *JWTService) GenerateToken(userID int64, username, nickName string, deptID, tenantID int64, roleKeys, perms []string) (*TokenPair, error) {
	return s.GenerateTokenWithExpire(userID, username, nickName, deptID, tenantID, roleKeys, perms, s.expire)
}

// GenerateTokenWithExpire 生成令牌并指定访问令牌过期时长（expire<=0 时回退默认）
// 供 auth 服务按 bff_config 参数（sys.token.expireMinutes）动态控制过期时间
func (s *JWTService) GenerateTokenWithExpire(userID int64, username, nickName string, deptID, tenantID int64, roleKeys, perms []string, expire time.Duration) (*TokenPair, error) {
	if expire <= 0 {
		expire = s.expire
	}
	now := time.Now()
	claims := &Claims{
		UserID:   userID,
		Username: username,
		NickName: nickName,
		DeptID:   deptID,
		TenantID: tenantID,
		RoleKeys: roleKeys,
		Perms:    perms,
		RegisteredClaims: jwt.RegisteredClaims{
			ExpiresAt: jwt.NewNumericDate(now.Add(expire)),
			IssuedAt:  jwt.NewNumericDate(now),
			Issuer:    s.issuer,
		},
	}

	accessToken, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString(s.secret)
	if err != nil {
		return nil, err
	}

	refreshClaims := &jwt.RegisteredClaims{
		ExpiresAt: jwt.NewNumericDate(now.Add(s.refreshExp)),
		IssuedAt:  jwt.NewNumericDate(now),
		Issuer:    s.issuer,
	}
	refreshToken, err := jwt.NewWithClaims(jwt.SigningMethodHS256, refreshClaims).SignedString(s.secret)
	if err != nil {
		return nil, err
	}

	return &TokenPair{
		AccessToken:  accessToken,
		RefreshToken: refreshToken,
		ExpiresIn:    int64(expire.Seconds()),
	}, nil
}

// Expire 默认访问令牌过期时长（bff_config 未配置时的回退值）
func (s *JWTService) Expire() time.Duration { return s.expire }

// ParseToken 解析令牌
func (s *JWTService) ParseToken(tokenStr string) (*Claims, error) {
	token, err := jwt.ParseWithClaims(tokenStr, &Claims{}, func(token *jwt.Token) (interface{}, error) {
		if _, ok := token.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, ErrInvalidToken
		}
		return s.secret, nil
	})
	if err != nil {
		if errors.Is(err, jwt.ErrTokenExpired) {
			return nil, ErrExpiredToken
		}
		return nil, ErrInvalidToken
	}

	claims, ok := token.Claims.(*Claims)
	if !ok || !token.Valid {
		return nil, ErrInvalidToken
	}
	return claims, nil
}

// GetUserID 从 Claims 中获取用户ID
func (c *Claims) GetUserID() int64 {
	return c.UserID
}

// IsAdmin 判断是否为超级管理员
func (c *Claims) IsAdmin() bool {
	for _, role := range c.RoleKeys {
		if role == "admin" {
			return true
		}
	}
	return false
}

// HasPermission 判断是否有权限
func (c *Claims) HasPermission(perm string) bool {
	for _, p := range c.Perms {
		if p == "*:*:*" || p == perm {
			return true
		}
	}
	return false
}
