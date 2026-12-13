package model

import "time"

// =====================================================================
// 物料档案（t_material）—— 唯一权威定义（Phase 1 第四组）
//
// 列集合是 material 服务（19 字段）与 supplier 服务（15 字段）两份定义的并集，
// 并逐列对照过 DB 实际 schema：t_material 恰好 20 列，本结构体 20 个字段一一对应，
// 不多不少（核对方式：information_schema.COLUMNS，见下方"为什么没有 Stock"）。
//
// 为什么这份合并值得做：两侧原来各有缺口，且缺口方向相反 ——
//   - material 侧不写 create_by/update_by（DB 有这两列），所以管理端建的物料永远没有操作人；
//   - supplier 侧要写 create_by（供应商送货时自动建料），本地定义里有、对方里没有。
// 合并成一份之后，“谁建的这行物料”在所有路径上都有同一个字段可写。
//
// 写这张表时必须知道的三件事（每条都是实测，不是推测；防回归闸在 material_insert_test.go）：
//  1. TenantID 带字面量 `default:1`：零值时 GORM 把 tag 里的 1 显式写进 INSERT（不是“省略该列
//     由 DB 默认值兜”）。两个写入方都不依赖这个默认值：管理端用 tenant.BodyTenantID，
//     供应商自动建料用 supplier.TenantID —— 默认值 1 与现有数据（全在租户 4）不匹配。
//     DB 唯一键 `uk_material_unique` 也已按租户隔离改为
//     (tenant_id, material_name, specification, length, material_type)（拍板 D6，迁移脚本
//     sql/migrate/20261025_material_tenant_isolation.sql）——任何按业务键 find-or-create
//     的读路径都必须带上 tenant_id 限定，否则跨租户会复用/漏查（详见 supplier findOrCreateMaterial）。
//  2. create_by/update_by 不带 default：操作人只应由 handler 显式赋值，
//     带 default 会让“没取到用户名”被 GORM 填成假值。
//  3. create_time/update_time 不带 default 也不用 autoCreateTime：零值会被驱动写成
//     '0000-00-00 00:00:00'，本库 sql_mode 含 NO_ZERO_DATE → Error 1292 直接回滚，
//     所以每个写入方（含两条裸表 map 写入）都必须显式赋值两个时间。
//
// 为什么这里**没有 Stock**：t_material 没有 stock 列。物料列表响应里的 stock 是
// `COALESCE(SUM(t_material_stock.quantity),0) AS stock` 的聚合别名。把它留在权威结构体里
// 就会重演 total_amount 那类静默错值：只有带 JOIN 的显式 Select 路径能填充它，
// 其余读路径发的是 `SELECT *`，扫不到别名就保持零值，GORM 不报错（详见 §3.8）。
// 所以聚合库存只出现在下面的读投影里，写路径永远碰不到它。
// =====================================================================

// Material 物料档案（t_material 全 20 列）
type Material struct {
	ID            int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID      int64     `gorm:"column:tenant_id;default:1" json:"tenantId"`
	MaterialCode  string    `gorm:"column:material_code;size:100;not null" json:"materialCode"`
	MaterialName  string    `gorm:"column:material_name;size:200;not null" json:"materialName"`
	CategoryID    int64     `gorm:"column:category_id" json:"categoryId"`
	CategoryName  string    `gorm:"column:category_name;size:100" json:"categoryName"`
	Specification string    `gorm:"column:specification;size:255" json:"specification"`
	Length        string    `gorm:"column:length;size:100" json:"length"`
	MaterialType  string    `gorm:"column:material_type;size:100" json:"materialType"`
	Unit          string    `gorm:"column:unit;size:20" json:"unit"`
	Barcode       string    `gorm:"column:barcode;size:100" json:"barcode"`
	Alias         string    `gorm:"column:alias;size:500" json:"alias"`
	MinStock      float64   `gorm:"column:min_stock;type:decimal(10,2);default:0" json:"minStock"`
	MaxStock      float64   `gorm:"column:max_stock;type:decimal(10,2);default:0" json:"maxStock"`
	Status        string    `gorm:"column:status;size:1;default:0" json:"status"` // 0=正常 1=停用（软删，DB 是 char(1)）
	Remark        string    `gorm:"column:remark;size:500" json:"remark"`
	CreateBy      string    `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime    time.Time `gorm:"column:create_time" json:"createTime"`
	UpdateBy      string    `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime    time.Time `gorm:"column:update_time" json:"updateTime"`
}

func (Material) TableName() string { return "t_material" }

// MaterialWithStock 读投影：权威全列 + 聚合库存。
//
// 只给"带 stock 别名的查询"用（material 服务的列表与详情），绝不能拿它 Create/Updates：
// 嵌入的 Material 负责 20 个真实列，Stock 依赖 Select 里的 `AS stock`，
// 一旦进入写路径 GORM 会去写一个不存在的 stock 列。
//
// JSON 是平铺的（Go 对内嵌结构体不带 tag 的行为），所以本投影的键顺序 =
// Material 的 20 个键，stock 排在最后。
type MaterialWithStock struct {
	Material
	Stock float64 `gorm:"column:stock" json:"stock"`
}
