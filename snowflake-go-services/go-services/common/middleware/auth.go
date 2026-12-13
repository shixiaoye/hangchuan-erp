package middleware

import (
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/auth"
	"github.com/snowflake/erp/common/response"
)

// AuthMiddleware JWT 认证中间件
func AuthMiddleware(jwtService *auth.JWTService) gin.HandlerFunc {
	// 不需要认证的白名单路径
	whiteList := map[string]bool{
		"/api/auth/login":      true,
		"/api/auth/register":   true,
		"/api/auth/captcha":    true,
		"/api/auth/refresh":    true,
		"/api/auth/logout":     true,
		"/api/system/captcha":  true,
		"/api/system/register": true,
	}

	return func(c *gin.Context) {
		path := c.Request.URL.Path

		// 白名单路径跳过认证
		if whiteList[path] {
			c.Next()
			return
		}

		// 获取 token
		authHeader := c.GetHeader("Authorization")
		if authHeader == "" {
			response.Unauthorized(c, "未提供认证令牌")
			c.Abort()
			return
		}

		// 解析 Bearer token
		parts := strings.SplitN(authHeader, " ", 2)
		if len(parts) != 2 || parts[0] != "Bearer" {
			response.Unauthorized(c, "认证令牌格式错误")
			c.Abort()
			return
		}

		// 验证 token
		claims, err := jwtService.ParseToken(parts[1])
		if err != nil {
			if err == auth.ErrExpiredToken {
				response.Error(c, http.StatusUnauthorized, "令牌已过期，请重新登录")
			} else {
				response.Unauthorized(c, "无效的认证令牌")
			}
			c.Abort()
			return
		}

		// 将用户信息注入上下文
		c.Set("userId", claims.UserID)
		c.Set("username", claims.Username)
		c.Set("nickName", claims.NickName)
		c.Set("deptId", claims.DeptID)
		c.Set("tenantId", claims.TenantID)
		c.Set("roleKeys", claims.RoleKeys)
		c.Set("permissions", claims.Perms)

		c.Next()
	}
}

// PermissionMiddleware 权限校验中间件
func PermissionMiddleware(requiredPerm string) gin.HandlerFunc {
	return func(c *gin.Context) {
		perms, exists := c.Get("permissions")
		if !exists {
			response.Forbidden(c, "无权限访问")
			c.Abort()
			return
		}

		permList, ok := perms.([]string)
		if !ok {
			response.Forbidden(c, "无权限访问")
			c.Abort()
			return
		}

		// 检查是否有 *:*:* 超级权限或指定权限
		hasPerm := false
		for _, p := range permList {
			if p == "*:*:*" || p == requiredPerm {
				hasPerm = true
				break
			}
		}

		if !hasPerm {
			response.Forbidden(c, "无权限访问")
			c.Abort()
			return
		}

		c.Next()
	}
}
