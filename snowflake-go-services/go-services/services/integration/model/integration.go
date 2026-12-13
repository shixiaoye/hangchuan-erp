package model

import "time"

// IntIntegrationConfig 第三方集成配置
type IntIntegrationConfig struct {
	ID         int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	AppName    string    `gorm:"column:app_name;size:100;not null" json:"appName"`
	AppKey     string    `gorm:"column:app_key;size:200" json:"appKey"`
	AppSecret  string    `gorm:"column:app_secret;size:500" json:"appSecret"`
	Endpoint   string    `gorm:"column:endpoint;size:500" json:"endpoint"`
	Status     string    `gorm:"column:status;size:1;default:0" json:"status"`
	Remark     string    `gorm:"column:remark;size:500" json:"remark"`
	CreateTime time.Time `gorm:"column:create_time" json:"createTime"`
	UpdateTime time.Time `gorm:"column:update_time" json:"updateTime"`
}

func (IntIntegrationConfig) TableName() string { return "int_integration_config" }

// IntApiLog API调用日志
type IntApiLog struct {
	ID           int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	RequestID    string    `gorm:"column:request_id;size:64" json:"requestId"`
	AppName      string    `gorm:"column:app_name;size:100" json:"appName"`
	Method       string    `gorm:"column:method;size:64" json:"method"`
	RequestURL   string    `gorm:"column:request_url;size:500" json:"requestUrl"`
	RequestBody  string    `gorm:"column:request_body;type:text" json:"requestBody"`
	ResponseCode int       `gorm:"column:response_code" json:"responseCode"`
	ResponseBody string    `gorm:"column:response_body;type:text" json:"responseBody"`
	Duration     int64     `gorm:"column:duration" json:"duration"`
	Status       int       `gorm:"column:status" json:"status"` // 0=失败, 1=成功
	CreateTime   time.Time `gorm:"column:create_time" json:"createTime"`
}

func (IntApiLog) TableName() string { return "int_api_log" }
