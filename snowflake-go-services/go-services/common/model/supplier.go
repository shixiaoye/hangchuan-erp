package model

import "time"

// =====================================================================
// 供应商档案（t_supplier）—— 唯一权威定义（Phase 1 第十组）
//
// 列集合对照过 DB 实际 schema：t_supplier 恰好 49 列，本结构体 49 个字段一一对应。
// 合并前 purchase 与 supplier 两侧各有一份 Supplier，字段名/size/默认值/指针都有分歧，
// 权威版本取 **purchase 侧**——它的 size、default、指针三处全部与 DB 吻合，supplier 侧偏离：
//   - size：password DB=200（supplier 侧写 255）、last_login_ip DB=128（写 50）、
//     business_license DB=50（写 100）、main_products DB=1000（写 500）、
//     attachment_urls DB=2000（写 1000）；size 只影响 AutoMigrate，读写不报错，
//     但留分歧会在将来启用迁移时把列改窄丢数据，故统一取 DB 真值。
//   - 默认值：credit_level default:3、credit_score default:60、quality/service default:3、
//     login_fail_count default:0 与 DB 列默认一致（supplier 侧缺这些 default）。
//   - 指针：delivery_cycle 可空（DB 8 行 NULL）→ 必须 *int，supplier 侧写成 int 会把
//     NULL 读成 0 再写回，覆盖真实值（详见下条）。
//
// 写这张表时必须知道的坑（防回归闸在 supplier_test.go）：
//  1. DeliveryCycle *int：t_supplier.delivery_cycle 允许 NULL（实测有 NULL 行）。非指针 int
//     读 NULL 得 0、UpdateSupplier 用 req 值写 map 时又会把 0 落库，等于悄悄把"未设置"
//     改成"0 天"。指针保留三态。
//  2. CreateTime/UpdateTime 用非指针 time.Time：DB 两列 NOT NULL + CURRENT_TIMESTAMP 默认，
//     实测 0 行 NULL。依赖 CreateSupplier 显式 Create(&req)、UpdateSupplier 显式赋
//     req.UpdateTime=time.Now() 后写 map——不走 GORM autoCreateTime，所以每个写入方都必须自己赋值。
//  3. Password json:"-"：登录凭据（bcrypt 哈希）只写不读。purchase 列表/详情接口直接返回本模型，
//     以前 supplier 侧标 json:"password" 会把哈希公开给采购端响应；此处固定为只写。
//
// 契约：两侧原来都把 Supplier 直接 dump 进响应（purchase 管理端）或只读凭据字段（supplier 登录，
// 仅回 token+account）。合并后 json 键名沿用 purchase 定义（= 按列名转 camelCase），两侧定义本就
// 键名一致，所以 purchase 响应键集合不变；supplier 侧无对外 dump，第二契约不存在。
// supplier 服务对结构体的 Go 字段引用仅 Status/AccountStatus/ID/Account/SupplierName/TenantID/Password，
// 这些名字两侧同名同类型；命名有分歧的 LastLoginIP/CooperationStartDate/CooperationEndDate 在任何
// handler 里都未被按 Go 名引用（写入走 map 按列名），故改别名不会编译断裂。
// =====================================================================

// Supplier 供应商档案（t_supplier 全 49 列）
type Supplier struct {
	ID                   int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID             int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	SupplierCode         string     `gorm:"column:supplier_code;size:50;not null" json:"supplierCode"`
	SupplierName         string     `gorm:"column:supplier_name;size:255;not null" json:"supplierName"`
	Account              string     `gorm:"column:account;size:50" json:"account"`
	Password             string     `gorm:"column:password;size:200" json:"-"` // 登录端凭据只写不读：列表/详情接口直接返回该模型，以前用 json:"password" 相当于把 bcrypt 哈希公开给采购端
	AccountStatus        string     `gorm:"column:account_status;size:1;default:0" json:"accountStatus"`
	LastLoginTime        *time.Time `gorm:"column:last_login_time" json:"lastLoginTime"`
	LastLoginIP          string     `gorm:"column:last_login_ip;size:128" json:"lastLoginIp"`
	PwdUpdateDate        *time.Time `gorm:"column:pwd_update_date" json:"pwdUpdateDate"`
	LoginFailCount       int        `gorm:"column:login_fail_count;default:0" json:"loginFailCount"`
	LockTime             *time.Time `gorm:"column:lock_time" json:"lockTime"`
	Openid               string     `gorm:"column:openid;size:64" json:"openid"`
	Unionid              string     `gorm:"column:unionid;size:64" json:"unionid"`
	WechatBoundStatus    string     `gorm:"column:wechat_bound_status;size:1;default:0" json:"wechatBoundStatus"`
	WechatBoundTime      *time.Time `gorm:"column:wechat_bound_time" json:"wechatBoundTime"`
	ContactPerson        string     `gorm:"column:contact_person;size:100" json:"contactPerson"`
	ContactPhone         string     `gorm:"column:contact_phone;size:20" json:"contactPhone"`
	ContactMobile        string     `gorm:"column:contact_mobile;size:20" json:"contactMobile"`
	ContactEmail         string     `gorm:"column:contact_email;size:100" json:"contactEmail"`
	ContactAddress       string     `gorm:"column:contact_address;size:500" json:"contactAddress"`
	Province             string     `gorm:"column:province;size:50" json:"province"`
	City                 string     `gorm:"column:city;size:50" json:"city"`
	District             string     `gorm:"column:district;size:50" json:"district"`
	BankName             string     `gorm:"column:bank_name;size:200" json:"bankName"`
	BankAccount          string     `gorm:"column:bank_account;size:50" json:"bankAccount"`
	BankAccountName      string     `gorm:"column:bank_account_name;size:200" json:"bankAccountName"`
	TaxNumber            string     `gorm:"column:tax_number;size:50" json:"taxNumber"`
	BusinessLicense      string     `gorm:"column:business_license;size:50" json:"businessLicense"`
	MainProducts         string     `gorm:"column:main_products;size:1000" json:"mainProducts"`
	CooperationStatus    string     `gorm:"column:cooperation_status;size:1;default:0" json:"cooperationStatus"`
	CreditLevel          string     `gorm:"column:credit_level;size:1;default:3" json:"creditLevel"`
	CreditScore          float64    `gorm:"column:credit_score;type:decimal(5,2);default:60" json:"creditScore"`
	PaymentTerms         string     `gorm:"column:payment_terms;size:200" json:"paymentTerms"`
	DeliveryCycle        *int       `gorm:"column:delivery_cycle" json:"deliveryCycle"` // 可空：DB 有 NULL 行，必须指针（见头注第 1 条）
	SettlementMethod     string     `gorm:"column:settlement_method;size:50" json:"settlementMethod"`
	QualityLevel         string     `gorm:"column:quality_level;size:1;default:3" json:"qualityLevel"`
	ServiceLevel         string     `gorm:"column:service_level;size:1;default:3" json:"serviceLevel"`
	CooperationStartDate *time.Time `gorm:"column:cooperation_start_date;type:date" json:"cooperationStartDate"`
	CooperationEndDate   *time.Time `gorm:"column:cooperation_end_date;type:date" json:"cooperationEndDate"`
	AttachmentUrls       string     `gorm:"column:attachment_urls;size:2000" json:"attachmentUrls"`
	SortOrder            int        `gorm:"column:sort_order;default:0" json:"sortOrder"`
	Status               string     `gorm:"column:status;size:1;default:0" json:"status"` // 0=已停用,1=合作中
	DelFlag              string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
	CreateBy             string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime           time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy             string     `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime           time.Time  `gorm:"column:update_time" json:"updateTime"`
	Remark               string     `gorm:"column:remark;size:500" json:"remark"`
}

func (Supplier) TableName() string { return "t_supplier" }
