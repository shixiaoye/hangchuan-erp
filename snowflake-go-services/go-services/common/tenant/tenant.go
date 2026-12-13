package tenant

import (
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
)

// 默认租户 ID：Flutter 端（snowflake token 无租户信息）与未指定租户的请求归属
const DefaultTenantID = int64(1)

// FromRequest 从请求上下文推导租户过滤条件（各服务列表/统计接口统一使用）
// 返回 (tenantID, enforce)：
//   - enforce=true：查询必须附加 tenant_id = tenantID 条件
//   - enforce=false：不做租户过滤（超级管理员查看全部）
//
// 规则：
//   - 超级管理员（网关注入 X-User-Roles 含 "S"）：按 query tenantId（>0）过滤，否则看全部
//   - 其他用户：强制使用网关注入的 X-Tenant-Id，缺省默认租户
func FromRequest(c *gin.Context) (tenantID int64, enforce bool) {
	if isSuperAdmin(c) {
		if v := c.Query("tenantId"); v != "" {
			if id, err := strconv.ParseInt(v, 10, 64); err == nil && id > 0 {
				return id, true
			}
		}
		return 0, false
	}
	return userTenantID(c), true
}

// BodyTenantID 创建/更新数据时确定归属租户：
//   - 超级管理员：body 显式指定（>0）优先，否则默认租户
//   - 其他用户：强制请求租户（网关注入的 X-Tenant-Id，缺省默认租户）
func BodyTenantID(c *gin.Context, bodyTenantID int64) int64 {
	if isSuperAdmin(c) && bodyTenantID > 0 {
		return bodyTenantID
	}
	return userTenantID(c)
}

// TenantAccessible 校验单条记录是否属于当前用户可访问的租户（详情/更新/删除接口用）
// enforce=false（超级管理员查看全部）时始终放行
func TenantAccessible(c *gin.Context, recordTenantID int64) bool {
	_, enforce := FromRequest(c)
	if !enforce {
		return true
	}
	id, _ := FromRequest(c)
	return recordTenantID == id
}

// userTenantID 非超级管理员用户的强制租户
func userTenantID(c *gin.Context) int64 {
	if v := c.GetHeader("X-Tenant-Id"); v != "" {
		if id, err := strconv.ParseInt(v, 10, 64); err == nil && id > 0 {
			return id
		}
	}
	return DefaultTenantID
}

// IsSuperAdmin 当前请求是否来自超级管理员（网关注入的 X-User-Roles 含 "S"）。
//
// 供「不属任何租户、但改一下就影响全部租户」的平台级能力做门禁（如文件存储配置）。
// 身份头由网关在校验 token 之后注入，所以只能经网关进来的请求可信 ——
// 本方法不做二次鉴权，服务端口本身不得对外监听。
func IsSuperAdmin(c *gin.Context) bool { return isSuperAdmin(c) }

// isSuperAdmin 网关注入 X-User-Roles 为 JSON 数组字符串（如 ["S"] 或 ["L"]）
func isSuperAdmin(c *gin.Context) bool {
	rolesRaw := c.GetHeader("X-User-Roles")
	if rolesRaw == "" {
		return false
	}
	for _, part := range strings.Split(rolesRaw, ",") {
		if strings.Trim(part, " []\"") == "S" {
			return true
		}
	}
	return false
}
