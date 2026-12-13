package model

import "time"

// ntf_notification / ntf_template 归 notification 服务所有，本包不再保留副本。
//
// 原先这里复制过一份，但本包**没有任何代码引用它们**（全仓 grep 只命中声明本身，
// 也没有裸表访问），而副本已经与真表不一致：缺 `app` 列（DB 里是 varchar(32) NOT NULL
// DEFAULT 'user'，用于系统消息按端域隔离）。谁将来顺手拿这份读写，就会静默丢掉
// 端域过滤能力，所以直接删掉而不是给它补上列。admin 若将来真要读通知，
// 应当把权威定义提到 common/model 再引用，而不是在本包再留一份副本。

// AdmSystemConfig 系统配置
type AdmSystemConfig struct {
	ID          int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	ConfigKey   string    `gorm:"column:config_key;size:100;not null" json:"configKey"`
	ConfigValue string    `gorm:"column:config_value;size:500" json:"configValue"`
	ConfigDesc  string    `gorm:"column:config_desc;size:200" json:"configDesc"`
	Status      string    `gorm:"column:status;size:1;default:0" json:"status"`
	UpdateTime  time.Time `gorm:"column:update_time" json:"updateTime"`
}

func (AdmSystemConfig) TableName() string { return "adm_system_config" }

// AdmOperationLog 操作日志
type AdmOperationLog struct {
	ID         int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	UserID     int64     `gorm:"column:user_id" json:"userId"`
	Username   string    `gorm:"column:username;size:64" json:"username"`
	Module     string    `gorm:"column:module;size:64" json:"module"`        // 模块名
	Operation  string    `gorm:"column:operation;size:200" json:"operation"` // 操作描述
	Method     string    `gorm:"column:method;size:64" json:"method"`        // 请求方法
	RequestURL string    `gorm:"column:request_url;size:500" json:"requestUrl"`
	IP         string    `gorm:"column:ip;size:64" json:"ip"`
	Duration   int64     `gorm:"column:duration" json:"duration"` // 耗时(ms)
	Status     int       `gorm:"column:status" json:"status"`     // 0=失败, 1=成功
	CreateTime time.Time `gorm:"column:create_time" json:"createTime"`
}

func (AdmOperationLog) TableName() string { return "adm_operation_log" }

// AdmDashboard 仪表盘/统计配置
type AdmDashboard struct {
	ID        int64  `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	Title     string `gorm:"column:title;size:200" json:"title"`
	SQL       string `gorm:"column:sql;size:2000" json:"sql"`
	ChartType string `gorm:"column:chart_type;size:64" json:"chartType"` // bar, line, pie
	Sort      int    `gorm:"column:sort;default:0" json:"sort"`
	Status    string `gorm:"column:status;size:1;default:0" json:"status"`
}

func (AdmDashboard) TableName() string { return "adm_dashboard" }
