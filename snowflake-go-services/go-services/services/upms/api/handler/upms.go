package handler

import (
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/middleware"
	"github.com/snowflake/erp/common/model"
	"github.com/snowflake/erp/common/response"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

// UPMSHandler 用户权限处理器
type UPMSHandler struct {
	db *gorm.DB
}

// NewUPMSHandler 创建处理器
func NewUPMSHandler(db *gorm.DB) *UPMSHandler {
	return &UPMSHandler{db: db}
}

// RegisterRoutes 注册路由
func (h *UPMSHandler) RegisterRoutes(rg *gin.RouterGroup, authMiddleware gin.HandlerFunc) {
	// 用户管理
	user := rg.Group("/system/user")
	user.Use(authMiddleware)
	{
		user.GET("/list", h.GetUserList)
		user.GET("/:userId", h.GetUserInfo)
		user.POST("", middleware.PermissionMiddleware("system:user:add"), h.CreateUser)
		user.PUT("", middleware.PermissionMiddleware("system:user:edit"), h.UpdateUser)
		user.DELETE("/:userId", middleware.PermissionMiddleware("system:user:remove"), h.DeleteUser)
	}

	// 角色管理
	role := rg.Group("/system/role")
	role.Use(authMiddleware)
	{
		role.GET("/list", h.GetRoleList)
		role.POST("", middleware.PermissionMiddleware("system:role:add"), h.CreateRole)
		role.PUT("", middleware.PermissionMiddleware("system:role:edit"), h.UpdateRole)
		role.DELETE("/:roleId", middleware.PermissionMiddleware("system:role:remove"), h.DeleteRole)
	}

	// 菜单管理
	menu := rg.Group("/system/menu")
	menu.Use(authMiddleware)
	{
		menu.GET("/treeselect", h.GetMenuTree)
		menu.GET("", h.GetMenuList)
		menu.POST("", middleware.PermissionMiddleware("system:menu:add"), h.CreateMenu)
		menu.PUT("", middleware.PermissionMiddleware("system:menu:edit"), h.UpdateMenu)
		menu.DELETE("/:menuId", middleware.PermissionMiddleware("system:menu:remove"), h.DeleteMenu)
	}

	// 密码修改（无需特殊权限）
	rg.PUT("/system/user/profile/updatePwd", authMiddleware, h.UpdatePassword)
	// 头像修改（仅修改当前登录用户本人）
	rg.PUT("/system/user/profile/avatar", authMiddleware, h.UpdateAvatar)
}

// ======================== 用户管理 ========================

func (h *UPMSHandler) GetUserList(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	offset := (page - 1) * size

	username := c.Query("userName")
	status := c.Query("status")
	deptID := c.Query("deptId")

	var total int64
	var users []model.SysUser

	query := h.db.Model(&model.SysUser{})
	if username != "" {
		query = query.Where("username LIKE ?", "%"+username+"%")
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if deptID != "" {
		query = query.Where("dept_id = ?", deptID)
	}
	query.Count(&total)
	query.Offset(offset).Limit(size).Order("create_time DESC").Find(&users)

	// 隐藏密码
	for i := range users {
		users[i].Password = ""
	}

	response.SuccessPage(c, users, total, page, size)
}

func (h *UPMSHandler) GetUserInfo(c *gin.Context) {
	userID, _ := strconv.ParseInt(c.Param("userId"), 10, 64)
	if userID == 0 {
		uid, _ := c.Get("userId")
		userID = uid.(int64)
	}

	var user model.SysUser
	if err := h.db.First(&user, userID).Error; err != nil {
		response.Error(c, 500, "用户不存在")
		return
	}

	user.Password = ""

	var roles []model.SysRole
	roleIDs := parseIDs(user.RoleIDs)
	if len(roleIDs) > 0 {
		h.db.Where("id IN ?", roleIDs).Find(&roles)
	}

	var dept model.SysDept
	h.db.First(&dept, user.DeptID)

	// 查询权限标识
	var perms []string
	isAdmin := false
	for _, r := range roles {
		if r.RoleKey == "admin" {
			isAdmin = true
			break
		}
	}
	if isAdmin {
		perms = append(perms, "*:*:*")
	} else {
		// 汇总各角色 menu_ids，去重查询 perms
		var menuIDs []int64
		seen := map[int64]bool{}
		for _, r := range roles {
			for _, mid := range parseIDs(r.MenuIDs) {
				if !seen[mid] {
					seen[mid] = true
					menuIDs = append(menuIDs, mid)
				}
			}
		}
		if len(menuIDs) > 0 {
			h.db.Model(&model.SysMenu{}).
				Where("id IN ? AND perms != ''", menuIDs).
				Pluck("DISTINCT perms", &perms)
		}
	}

	var roleKeys []string
	for _, r := range roles {
		roleKeys = append(roleKeys, r.RoleKey)
	}

	response.Success(c, gin.H{
		"user":        user,
		"roles":       roles,
		"dept":        dept,
		"permissions": perms,
		"roleKeys":    roleKeys,
	})
}

// CreateUserRequest 创建用户请求（含角色分配 + 可登录 APP）
type CreateUserRequest struct {
	model.SysUser
	RoleIDs []int64  `json:"roleIds"`
	AppList []string `json:"allowedApps"` // 允许登录的 APP 列表（逗号分隔存储）
}

func (h *UPMSHandler) CreateUser(c *gin.Context) {
	var req CreateUserRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	user := req.SysUser

	// 检查用户名唯一性
	var count int64
	h.db.Model(&model.SysUser{}).Where("username = ?", user.Username).Count(&count)
	if count > 0 {
		response.Error(c, 500, "用户名已存在")
		return
	}

	// 默认密码：读取 bff_config 参数 sys.user.defaultPassword；
	// 未配置时回退环境变量 DEFAULT_USER_PASSWORD，仍为空则使用演示口令，部署后请立即修改。
	var pwdCfg struct{ ConfigValue string }
	h.db.Table("bff_config").Where("config_key = ? AND status = '0'", "sys.user.defaultPassword").Scan(&pwdCfg)
	user.Password = strings.TrimSpace(pwdCfg.ConfigValue)
	if user.Password == "" {
		user.Password = strings.TrimSpace(os.Getenv("DEFAULT_USER_PASSWORD"))
	}
	if user.Password == "" {
		user.Password = "ChangeMe@123456"
	}
	user.CreateTime = time.Now()
	user.UpdateTime = time.Now()
	user.Status = "0"
	user.TenantID = 1

	// 处理角色分配（role_ids/roles 逗号分隔存储）
	if len(req.RoleIDs) > 0 {
		var roleStrs []string
		var nameStrs []string
		var roleIDMap = map[int64]string{}
		var roles []model.SysRole
		h.db.Where("id IN ?", req.RoleIDs).Find(&roles)
		for _, r := range roles {
			roleIDMap[r.ID] = r.RoleName
		}
		for _, rid := range req.RoleIDs {
			roleStrs = append(roleStrs, strconv.FormatInt(rid, 10))
			if name, ok := roleIDMap[rid]; ok {
				nameStrs = append(nameStrs, name)
			}
		}
		user.RoleIDs = strings.Join(roleStrs, ",")
		user.RoleNames = strings.Join(nameStrs, ",")
	}

	// 可登录 APP（逗号分隔存储，空=不允许登录任何 APP）
	user.AllowedApps = strings.Join(req.AppList, ",")

	if err := h.db.Create(&user).Error; err != nil {
		response.ServerError(c, "创建用户失败")
		return
	}

	response.Success(c, user)
}

func (h *UPMSHandler) UpdateUser(c *gin.Context) {
	var req model.SysUser
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	updates := map[string]interface{}{
		"nick_name":    req.NickName,
		"email":        req.Email,
		"phone":        req.Phone,
		"status":       req.Status,
		"dept_id":      req.DeptID,
		"allowed_apps": req.AllowedApps,
		"update_time":  time.Now(),
	}

	if err := h.db.Model(&model.SysUser{}).Where("id = ?", req.ID).Updates(updates).Error; err != nil {
		response.ServerError(c, "更新用户失败")
		return
	}

	response.Success(c, nil)
}

func (h *UPMSHandler) DeleteUser(c *gin.Context) {
	userID, _ := strconv.ParseInt(c.Param("userId"), 10, 64)

	// 物理删除（bff_user 无 del_flag，业务表通过 LEFT JOIN 兼容）
	err := h.db.Delete(&model.SysUser{}, userID).Error
	if err != nil {
		response.ServerError(c, "删除用户失败")
		return
	}

	response.Success(c, nil)
}

// ======================== 角色管理 ========================

func (h *UPMSHandler) GetRoleList(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	offset := (page - 1) * size

	roleName := c.Query("roleName")
	status := c.Query("status")

	var total int64
	var roles []model.SysRole
	query := h.db.Model(&model.SysRole{})
	if roleName != "" {
		query = query.Where("name LIKE ?", "%"+roleName+"%")
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	query.Count(&total)
	query.Offset(offset).Limit(size).Order("sort ASC").Find(&roles)

	response.SuccessPage(c, roles, total, page, size)
}

func (h *UPMSHandler) CreateRole(c *gin.Context) {
	var role model.SysRole
	if err := c.ShouldBindJSON(&role); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	// 检查角色键唯一性
	var count int64
	h.db.Model(&model.SysRole{}).Where("role_key = ?", role.RoleKey).Count(&count)
	if count > 0 {
		response.Error(c, 500, "角色键已存在")
		return
	}

	role.TenantID = 1

	if err := h.db.Create(&role).Error; err != nil {
		response.ServerError(c, "创建角色失败")
		return
	}

	response.Success(c, role)
}

func (h *UPMSHandler) UpdateRole(c *gin.Context) {
	var role model.SysRole
	if err := c.ShouldBindJSON(&role); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	updates := map[string]interface{}{
		"name":     role.RoleName,
		"role_key": role.RoleKey,
		"sort":     role.RoleSort,
		"status":   role.Status,
		"remark":   role.Remark,
	}

	if err := h.db.Model(&model.SysRole{}).Where("id = ?", role.ID).Updates(updates).Error; err != nil {
		response.ServerError(c, "更新角色失败")
		return
	}

	response.Success(c, nil)
}

func (h *UPMSHandler) DeleteRole(c *gin.Context) {
	roleID, _ := strconv.ParseInt(c.Param("roleId"), 10, 64)

	// 检查是否还有用户关联此角色（bff_user.role_ids 逗号分隔）
	var userCount int64
	h.db.Model(&model.SysUser{}).Where("FIND_IN_SET(?, role_ids)", roleID).Count(&userCount)
	if userCount > 0 {
		response.Error(c, 500, "该角色下仍有用户，无法删除")
		return
	}

	// 物理删除（bff_role 无 del_flag）
	err := h.db.Delete(&model.SysRole{}, roleID).Error
	if err != nil {
		response.ServerError(c, "删除角色失败")
		return
	}

	response.Success(c, nil)
}

// ======================== 菜单管理 ========================

// MenuNode 菜单树节点
type MenuNode struct {
	ID       int64      `json:"id"`
	Label    string     `json:"label"`
	Path     string     `json:"path"`
	Icon     string     `json:"icon"`
	Perm     string     `json:"perm"`
	MenuType string     `json:"menuType"`
	Sort     int        `json:"sort"`
	Children []MenuNode `json:"children,omitempty"`
}

func (h *UPMSHandler) GetMenuTree(c *gin.Context) {
	var menus []model.SysMenu
	h.db.Where("status = '0'").Order("sort ASC").Find(&menus)

	tree := buildMenuTree(menus, 0)
	response.Success(c, tree)
}

func (h *UPMSHandler) GetMenuList(c *gin.Context) {
	var menus []model.SysMenu
	h.db.Order("sort ASC").Find(&menus)
	response.Success(c, menus)
}

func (h *UPMSHandler) CreateMenu(c *gin.Context) {
	var menu model.SysMenu
	if err := c.ShouldBindJSON(&menu); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	if err := h.db.Create(&menu).Error; err != nil {
		response.ServerError(c, "创建菜单失败")
		return
	}

	response.Success(c, menu)
}

func (h *UPMSHandler) UpdateMenu(c *gin.Context) {
	var menu model.SysMenu
	if err := c.ShouldBindJSON(&menu); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	updates := map[string]interface{}{
		"title":     menu.MenuName,
		"parent_id": menu.ParentID,
		"sort":      menu.Sort,
		"path":      menu.Path,
		"component": menu.Component,
		"perms":     menu.Perms,
		"icon":      menu.Icon,
		"menu_type": menu.MenuType,
		"visible":   menu.Visible,
		"status":    menu.Status,
	}

	if err := h.db.Model(&model.SysMenu{}).Where("id = ?", menu.ID).Updates(updates).Error; err != nil {
		response.ServerError(c, "更新菜单失败")
		return
	}

	response.Success(c, nil)
}

func (h *UPMSHandler) DeleteMenu(c *gin.Context) {
	menuID, _ := strconv.ParseInt(c.Param("menuId"), 10, 64)

	// 检查是否有子菜单
	var childCount int64
	h.db.Model(&model.SysMenu{}).Where("parent_id = ?", menuID).Count(&childCount)
	if childCount > 0 {
		response.Error(c, 500, "存在子菜单，不允许删除")
		return
	}

	if err := h.db.Delete(&model.SysMenu{}, menuID).Error; err != nil {
		response.ServerError(c, "删除菜单失败")
		return
	}

	response.Success(c, nil)
}

// buildMenuTree 递归构建菜单树
func buildMenuTree(menus []model.SysMenu, parentID int64) []MenuNode {
	var tree []MenuNode
	for _, m := range menus {
		if m.ParentID == parentID {
			node := MenuNode{
				ID:       m.ID,
				Label:    m.MenuName,
				Path:     m.Path,
				Icon:     m.Icon,
				Perm:     m.Perms,
				MenuType: m.MenuType,
				Sort:     m.Sort,
				Children: buildMenuTree(menus, m.ID),
			}
			tree = append(tree, node)
		}
	}
	return tree
}

// ======================== 密码修改 ========================

func (h *UPMSHandler) UpdatePassword(c *gin.Context) {
	var req struct {
		OldPassword string `json:"oldPassword" binding:"required"`
		NewPassword string `json:"newPassword" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}

	userID, _ := c.Get("userId")
	uid, _ := userID.(int64)

	var user model.SysUser
	if err := h.db.First(&user, uid).Error; err != nil {
		response.Error(c, 500, "用户不存在")
		return
	}

	// 验证旧密码
	if !checkPassword(user.Password, req.OldPassword) {
		response.Error(c, 500, "旧密码错误")
		return
	}

	// 明文存储（与租户系统 bff_user 一致）
	h.db.Model(&user).Update("password", req.NewPassword)

	response.Success(c, nil)
}

// UpdateAvatar 修改当前登录用户的头像（只允许改本人）
func (h *UPMSHandler) UpdateAvatar(c *gin.Context) {
	var req struct {
		Avatar string `json:"avatar" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误：avatar 必填")
		return
	}

	uid, exists := c.Get("userId")
	userID, _ := uid.(int64)
	if !exists || userID == 0 {
		response.Unauthorized(c, "未登录")
		return
	}

	if err := h.db.Model(&model.SysUser{}).
		Where("id = ?", userID).
		Update("avatar", req.Avatar).Error; err != nil {
		response.Error(c, 500, "头像保存失败")
		return
	}

	response.Success(c, nil)
}

// checkPassword 验密（兼容 bff 明文与 BCrypt）
func checkPassword(storedPassword, inputPassword string) bool {
	if storedPassword == inputPassword {
		return true
	}
	return bcrypt.CompareHashAndPassword([]byte(storedPassword), []byte(inputPassword)) == nil
}

// parseIDs 解析逗号分隔的 ID 字符串
func parseIDs(s string) []int64 {
	var ids []int64
	for _, part := range strings.Split(s, ",") {
		part = strings.TrimSpace(part)
		if part == "" {
			continue
		}
		if id, err := strconv.ParseInt(part, 10, 64); err == nil {
			ids = append(ids, id)
		}
	}
	return ids
}
