package model

import "time"

// BizCustomer 客户（映射 t_company 表）
type BizCustomer struct {
	ID              int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID        int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	CustomerName    string     `gorm:"column:company_name;size:120;not null" json:"customerName"`
	Contact         string     `gorm:"column:company_contact;size:160;not null" json:"contact"`
	Phone           string     `gorm:"column:contact_mobile;size:15;not null" json:"phone"`
	Address         string     `gorm:"column:company_address;size:255;not null" json:"address"`
	CompanyEmail    string     `gorm:"column:company_email;size:120" json:"companyEmail"`
	CompanyType     int        `gorm:"column:company_type;default:1" json:"companyType"`
	ContactBirthday string     `gorm:"column:contact_birthday;size:18" json:"contactBirthday"`
	ContactHobby    string     `gorm:"column:contact_hobby;size:255" json:"contactHobby"`
	UserID          int64      `gorm:"column:user_id" json:"userId"`
	CreateTime      time.Time  `gorm:"column:create_time;not null" json:"createTime"`
	UpdateTime      *time.Time `gorm:"column:update_time" json:"updateTime"`
	DeleteTime      *time.Time `gorm:"column:delete_time" json:"deleteTime"`
	IsDelete        int        `gorm:"column:is_delete;default:0" json:"isDelete"`
	// 发票信息
	InvoiceCompany string `gorm:"column:invoice_company;size:100" json:"invoiceCompany"`
	InvoiceNumber  string `gorm:"column:invoice_number;size:100" json:"invoiceNumber"`
	InvoiceBank    string `gorm:"column:invoice_bank;size:255" json:"invoiceBank"`
	InvoiceBankNum string `gorm:"column:invoice_bank_num;size:255" json:"invoiceBankNum"`
	InvoiceMobile  string `gorm:"column:invoice_mobile;size:255" json:"invoiceMobile"`
	InvoiceAddress string `gorm:"column:invoice_address;size:255" json:"invoiceAddress"`
	// 收货信息
	ReceivingPerson  string `gorm:"column:receiving_person;size:255" json:"receivingPerson"`
	ReceivingMobile  string `gorm:"column:receiving_mobile;size:255" json:"receivingMobile"`
	ReceivingAddress string `gorm:"column:receiving_address;size:255" json:"receivingAddress"`
	// 财务信息
	FinancialPerson string `gorm:"column:financial_person;size:255" json:"financialPerson"`
	FinancialMobile string `gorm:"column:financial_mobile;size:255" json:"financialMobile"`
	ContactTags     string `gorm:"column:contact_tags;size:255" json:"contactTags"`
}

func (BizCustomer) TableName() string { return "t_company" }

// BizContract 合同（映射 t_contract 表）
type BizContract struct {
	ID              int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID        int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	ContractNo      string     `gorm:"column:contract_no;size:50" json:"contractNo"`
	ContractName    string     `gorm:"column:contract_name;size:255" json:"contractName"`
	CustomerID      int64      `gorm:"column:customer_id" json:"customerId"`
	CustomerName    string     `gorm:"column:customer_name;size:100" json:"customerName"`
	Amount          float64    `gorm:"column:contract_amount;type:decimal(12,4)" json:"amount"`
	PaidAmount      float64    `gorm:"column:paid_amount;type:decimal(18,2)" json:"paidAmount"`
	UnpaidAmount    float64    `gorm:"column:unpaid_amount;type:decimal(18,2)" json:"unpaidAmount"`
	ContractDate    time.Time  `gorm:"column:contract_date" json:"contractDate"`
	StartDate       *time.Time `gorm:"column:start_date;type:date" json:"startDate"`
	EndDate         *time.Time `gorm:"column:end_date;type:date" json:"endDate"`
	DeliveryAddress string     `gorm:"column:delivery_address;size:300" json:"deliveryAddress"`
	DeliveryDate    *time.Time `gorm:"column:delivery_date;type:date" json:"deliveryDate"`
	ContactName     string     `gorm:"column:contact_name;size:50" json:"contactName"`
	ContactMobile   string     `gorm:"column:contact_mobile;size:16" json:"contactMobile"`
	Status          int        `gorm:"column:status" json:"status"`
	ReviewRemark    string     `gorm:"column:review_remark;size:255" json:"reviewRemark"`
	Remark          string     `gorm:"column:remark;size:255" json:"remark"`
	FollowTitle     string     `gorm:"column:follow_title;size:255" json:"followTitle"`
	FollowUserID    int64      `gorm:"column:follow_user_id" json:"followUserId"`
	FollowID        int64      `gorm:"column:follow_id" json:"followId"`
	ContractPath    string     `gorm:"column:contract_path;size:255" json:"contractPath"`
	CompanyName     string     `gorm:"column:company_name;size:255" json:"companyName"`
	IntentID        int64      `gorm:"column:intent_id" json:"intentId"`
	IsLocked        int        `gorm:"column:is_locked;default:0" json:"isLocked"`
	CreateTime      time.Time  `gorm:"column:create_time;not null" json:"createTime"`
	UpdateTime      *time.Time `gorm:"column:update_time" json:"updateTime"`
	DeleteTime      *time.Time `gorm:"column:delete_time" json:"deleteTime"`
	IsDelete        int        `gorm:"column:is_delete;default:0" json:"isDelete"`
}

func (BizContract) TableName() string { return "t_contract" }

// BizFollowUp 跟进记录（映射 t_follow 表）
type BizFollowUp struct {
	ID            int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID      int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	CustomerID    int64      `gorm:"column:company_id;not null" json:"customerId"`
	ContactName   string     `gorm:"column:contact_name;size:30;not null" json:"contact"`
	ContactMobile string     `gorm:"column:contact_mobile;size:18;not null" json:"contactMobile"`
	Content       string     `gorm:"column:title;size:20;not null" json:"content"`
	FollowStatus  int        `gorm:"column:follow_status;not null" json:"followStatus"`
	ContactAmount float64    `gorm:"column:contact_amount;type:decimal(10,2)" json:"contactAmount"`
	UpFollowTime  time.Time  `gorm:"column:up_follow_time;not null" json:"upFollowTime"`
	UserID        int64      `gorm:"column:user_id;not null" json:"userId"`
	CreateTime    time.Time  `gorm:"column:create_time;not null" json:"createTime"`
	UpdateTime    *time.Time `gorm:"column:update_time" json:"updateTime"`
	DeleteTime    *time.Time `gorm:"column:delete_time" json:"deleteTime"`
	IsDelete      int        `gorm:"column:is_delete;default:0" json:"isDelete"`
}

// FollowUpRow 跟进记录列表查询结果（含处理人昵称、公司名称、下次跟进信息）
type FollowUpRow struct {
	BizFollowUp
	Handler        string     `json:"handler"`
	CustomerName   string     `json:"customerName"`
	NextFollowTime *time.Time `json:"nextFollowTime"`
	NextFollowDesc string     `json:"nextFollowDesc"`
}

func (BizFollowUp) TableName() string { return "t_follow" }

// BizSalesIntent 销售意向（映射 t_sales_intent 表）
type BizSalesIntent struct {
	ID           int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID     int64      `gorm:"column:tenant_id;default:1" json:"tenantId"`
	IntentNo     string     `gorm:"column:intent_no;size:64" json:"intentNo"`
	BizFlowID    string     `gorm:"column:biz_flow_id;size:64" json:"bizFlowId"`
	CompanyID    int64      `gorm:"column:company_id" json:"customerId"`
	CompanyName  string     `gorm:"column:company_name;size:128" json:"customerName"`
	FollowID     int64      `gorm:"column:follow_id" json:"followId"`
	ProductName  string     `gorm:"column:product_name;size:128" json:"productName"`
	ProductSpec  string     `gorm:"column:product_spec;size:128" json:"productSpec"`
	ProductQty   float64    `gorm:"column:product_quantity;type:decimal(12,2)" json:"amount"`
	Unit         string     `gorm:"column:unit;size:16" json:"unit"`
	ExpectedDate *time.Time `gorm:"column:expected_date;type:date" json:"expectedDate"`
	Deadline     *time.Time `gorm:"column:deadline;type:date" json:"deadline"`
	Remark       string     `gorm:"column:remark;size:500" json:"remark"`
	ContractID   int64      `gorm:"column:contract_id" json:"contractId"`
	Status       string     `gorm:"column:status;size:1;default:0" json:"status"`
	CreatorID    int64      `gorm:"column:creator_id" json:"creatorId"`
	CreatorName  string     `gorm:"column:creator_name;size:64" json:"handler"`
	CreateBy     string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime   time.Time  `gorm:"column:create_time" json:"createTime"`
	UpdateBy     string     `gorm:"column:update_by;size:64" json:"updateBy"`
	UpdateTime   *time.Time `gorm:"column:update_time" json:"updateTime"`
	DelFlag      string     `gorm:"column:del_flag;size:1;default:0" json:"delFlag"`
}

func (BizSalesIntent) TableName() string { return "t_sales_intent" }

// BizFollowUpContent 跟进内容记录（映射 t_follow_content 表）
type BizFollowUpContent struct {
	ID             int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	FollowID       int64      `gorm:"column:follow_id;not null" json:"followId"`
	FollowDesc     string     `gorm:"column:follow_desc;size:255" json:"followDesc"`
	UserID         int64      `gorm:"column:user_id;not null" json:"userId"`
	UserNickname   string     `gorm:"->" json:"userNickname"`
	CreateTime     time.Time  `gorm:"column:create_time;not null" json:"createTime"`
	NextFollowTime *time.Time `gorm:"column:next_follow_time" json:"nextFollowTime"`
	NextFollowDesc string     `gorm:"column:next_follow_desc;size:255" json:"nextFollowDesc"`
}

func (BizFollowUpContent) TableName() string { return "t_follow_content" }

// BizFollowUpImage 跟进内容图片（映射 t_follow_image 表）
type BizFollowUpImage struct {
	ID              int64  `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	FollowContentID int64  `gorm:"column:follow_content_id;not null" json:"followContentId"`
	ImagePath       string `gorm:"column:image_path;size:255;not null" json:"imagePath"`
}

func (BizFollowUpImage) TableName() string { return "t_follow_image" }

// BizFollowUpVoice 跟进语音（映射 t_follow_voice 表）
type BizFollowUpVoice struct {
	ID              int64  `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	FollowContentID int64  `gorm:"column:follow_content_id;not null" json:"followContentId"`
	VoicePath       string `gorm:"column:voice_path;size:255;not null" json:"voicePath"`
	VoiceDuration   int    `gorm:"column:voice_duration;not null" json:"voiceDuration"`
}

func (BizFollowUpVoice) TableName() string { return "t_follow_voice" }

// BizFollowAmountHistory 跟进报价修改历史（映射 t_follow_amount_history 表）
type BizFollowAmountHistory struct {
	ID           int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	FollowID     int64     `gorm:"column:follow_id;not null" json:"followId"`
	OldAmount    float64   `gorm:"column:old_amount;type:decimal(10,2)" json:"oldAmount"`
	NewAmount    float64   `gorm:"column:new_amount;type:decimal(10,2)" json:"newAmount"`
	ChangeReason string    `gorm:"column:change_reason;size:255" json:"changeReason"`
	UserID       int64     `gorm:"column:user_id;not null" json:"userId"`
	NickName     string    `gorm:"->" json:"nickName"`
	CreateTime   time.Time `gorm:"column:create_time;not null" json:"createTime"`
}

func (BizFollowAmountHistory) TableName() string { return "t_follow_amount_history" }

// FollowUpContent 跟进内容（含图片和语音）
type FollowUpContent struct {
	BizFollowUpContent
	Images []BizFollowUpImage `json:"images"`
	Voices []BizFollowUpVoice `json:"voices"`
}

// FollowUpDetail 跟进详情（含时间线内容）
type FollowUpDetail struct {
	BizFollowUp
	Handler        string            `json:"handler"`
	CustomerName   string            `json:"customerName"`
	ContentList    []FollowUpContent `json:"followContentList"`
	CompanyName    string            `json:"companyName"`
	ContractStatus int               `json:"contractStatus"`
}

// ContractPayment 合同收款流水（独立收款登记，按合同累计回写 t_contract.paid_amount）
type ContractPayment struct {
	ID         int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	TenantID   int64     `gorm:"column:tenant_id;default:1" json:"tenantId"`
	ContractID int64     `gorm:"column:contract_id;not null" json:"contractId"`
	Amount     float64   `gorm:"column:amount;type:decimal(18,2);not null" json:"amount"`
	PayDate    time.Time `gorm:"column:pay_date;type:date" json:"payDate"`
	PayMethod  string    `gorm:"column:pay_method;size:50" json:"payMethod"`
	Remark     string    `gorm:"column:remark;size:500" json:"remark"`
	CreateBy   int64     `gorm:"column:create_by" json:"createBy"`
	CreateTime time.Time `gorm:"column:create_time;not null" json:"createTime"`
}

func (ContractPayment) TableName() string { return "t_contract_payment" }
