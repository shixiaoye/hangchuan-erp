package model

import "time"

// SysUser 系统用户表（对应 bff_user，若依 sys_user 已迁移合并至业务库）
type SysUser struct {
	ID          int64     `gorm:"column:id;primaryKey" json:"userId"`
	DeptID      int64     `gorm:"column:dept_id" json:"deptId"`
	Username    string    `gorm:"column:username;size:100;not null" json:"userName"`
	NickName    string    `gorm:"column:nick_name;size:200" json:"nickName"`
	Avatar      string    `gorm:"column:avatar;size:255" json:"avatar"`
	Email       string    `gorm:"column:email;size:200" json:"email"`
	Phone       string    `gorm:"column:phone;size:50" json:"phonenumber"`
	Password    string    `gorm:"column:password;size:200" json:"-"`
	Status      string    `gorm:"column:status;size:2;default:0" json:"status"`
	RoleIDs     string    `gorm:"column:role_ids;size:500" json:"-"`               // 逗号分隔角色 id
	RoleNames   string    `gorm:"column:roles;size:500" json:"-"`                  // 逗号分隔角色名（冗余展示）
	AllowedApps string    `gorm:"column:allowed_apps;size:100" json:"allowedApps"` // 允许登录的 APP（逗号分隔，空=不允许登录 APP）
	TenantID    int64     `gorm:"column:tenant_id" json:"tenantId"`
	CreateTime  time.Time `gorm:"column:create_time" json:"createTime"`
	UpdateTime  time.Time `gorm:"column:update_time" json:"updateTime"`
}

// TableName 表名（用户体系已合并入业务库）
func (SysUser) TableName() string {
	return "bff_user"
}

// SysRole 角色表（对应 bff_role）
type SysRole struct {
	ID        int64  `gorm:"column:id;primaryKey" json:"roleId"`
	RoleName  string `gorm:"column:name;size:100;not null" json:"roleName"`
	RoleKey   string `gorm:"column:role_key;size:100;not null" json:"roleKey"`
	RoleSort  int    `gorm:"column:sort" json:"roleSort"`
	Status    string `gorm:"column:status;size:2;default:0" json:"status"`
	MenuIDs   string `gorm:"column:menu_ids;size:500" json:"-"` // 逗号分隔菜单 id
	DataScope string `gorm:"column:data_scope;size:10" json:"dataScope"`
	TenantID  int64  `gorm:"column:tenant_id" json:"tenantId"`
	Remark    string `gorm:"column:remark;size:500" json:"remark"`
}

// TableName 表名
func (SysRole) TableName() string {
	return "bff_role"
}

// SysMenu 菜单表（对应 bff_menu）
type SysMenu struct {
	ID        int64  `gorm:"column:id;primaryKey" json:"menuId"`
	ParentID  int64  `gorm:"column:parent_id;default:0" json:"parentId"`
	MenuName  string `gorm:"column:title;size:100;not null" json:"menuName"`
	Path      string `gorm:"column:path;size:200" json:"path"`
	Icon      string `gorm:"column:icon;size:100" json:"icon"`
	MenuType  string `gorm:"column:menu_type;size:2" json:"menuType"` // C=目录, M=菜单, F=按钮
	Perms     string `gorm:"column:perms;size:200" json:"perms"`
	Component string `gorm:"column:component;size:200" json:"component"`
	Roles     string `gorm:"column:roles;size:500" json:"-"` // 逗号分隔可见角色 id
	Sort      int    `gorm:"column:sort" json:"orderNum"`
	Visible   string `gorm:"column:visible;size:2;default:0" json:"visible"`
	Status    string `gorm:"column:status;size:2;default:0" json:"status"`
}

// TableName 表名
func (SysMenu) TableName() string {
	return "bff_menu"
}

// SysDept 部门表（对应 bff_dept）
type SysDept struct {
	ID       int64  `gorm:"column:id;primaryKey" json:"deptId"`
	ParentID int64  `gorm:"column:parent_id;default:0" json:"parentId"`
	DeptName string `gorm:"column:name;size:100;not null" json:"deptName"`
	Sort     int    `gorm:"column:sort" json:"orderNum"`
	Status   string `gorm:"column:status;size:2;default:0" json:"status"`
	TenantID int64  `gorm:"column:tenant_id" json:"tenantId"`
	Leader   string `gorm:"column:leader;size:100" json:"leader"`
	Phone    string `gorm:"column:phone;size:50" json:"phone"`
	Email    string `gorm:"column:email;size:100" json:"email"`
}

// TableName 表名
func (SysDept) TableName() string {
	return "bff_dept"
}
