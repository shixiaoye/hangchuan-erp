package model

import "time"

// NtfSendTask 系统消息发送任务（PC 管理端发送）
// scope: all=全部人员 app=按可登录APP users=按APP选人
// status: 0=待发送 1=已发送 2=已取消
type NtfSendTask struct {
	ID          int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	Title       string     `gorm:"column:title;size:200;not null" json:"title"`
	Content     string     `gorm:"column:content;size:2000" json:"content"`
	Scope       string     `gorm:"column:scope;size:16;default:users" json:"scope"`
	App         string     `gorm:"column:app;size:32" json:"app"`
	ReceiverIDs string     `gorm:"column:receiver_ids;size:4000" json:"receiverIds"`
	SendTime    *time.Time `gorm:"column:send_time" json:"sendTime"`
	Status      string     `gorm:"column:status;size:1;default:0" json:"status"`
	SentCount   int        `gorm:"column:sent_count" json:"sentCount"`
	StoreStatus string     `gorm:"column:store_status;size:1;default:1" json:"storeStatus"` // 通知落库是否成功 1=成功 0=失败
	PushStatus  string     `gorm:"column:push_status;size:1;default:1" json:"pushStatus"`   // 极光推送是否成功 1=成功 0=失败
	FailMsg     string     `gorm:"column:fail_msg;size:500" json:"failMsg"`
	CreateBy    string     `gorm:"column:create_by;size:64" json:"createBy"`
	CreateTime  time.Time  `gorm:"column:create_time" json:"createTime"`
	SentTime    *time.Time `gorm:"column:sent_time" json:"sentTime"`
}

func (NtfSendTask) TableName() string { return "ntf_send_task" }
