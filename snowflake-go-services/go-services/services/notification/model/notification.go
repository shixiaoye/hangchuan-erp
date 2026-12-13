package model

import "time"

// NtfNotification 通知消息
//
// 这两张表的唯一权威定义就在本包（Phase 1）：admin 侧原本有一份副本，但那份
// 既没有任何代码引用、又缺 `app` 列，已删除。本表只有 notification 在读写，
// 所以不进 common/model —— 抽到共享包只会白增加一个跨服务依赖。
type NtfNotification struct {
	ID         int64     `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	Title      string    `gorm:"column:title;size:200;not null" json:"title"`
	Content    string    `gorm:"column:content;size:2000" json:"content"`
	Type       string    `gorm:"column:type;size:64" json:"type"`
	SenderID   int64     `gorm:"column:sender_id" json:"senderId"`
	ReceiverID int64     `gorm:"column:receiver_id" json:"receiverId"`
	App        string    `gorm:"column:app;size:32;default:user" json:"app"` // 端域：user=用户端 supplier=供应商端
	IsRead     string    `gorm:"column:is_read;size:1;default:0" json:"isRead"`
	BizID      int64     `gorm:"column:biz_id" json:"bizId"`
	BizType    string    `gorm:"column:biz_type;size:64" json:"bizType"`
	CreateTime time.Time `gorm:"column:create_time" json:"createTime"`
}

func (NtfNotification) TableName() string { return "ntf_notification" }

// NtfTemplate 通知模板
type NtfTemplate struct {
	ID      int64  `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	Code    string `gorm:"column:code;size:64;not null" json:"code"`
	Title   string `gorm:"column:title;size:200" json:"title"`
	Content string `gorm:"column:content;size:2000" json:"content"`
	Channel string `gorm:"column:channel;size:64" json:"channel"`
	Status  string `gorm:"column:status;size:1;default:0" json:"status"`
}

func (NtfTemplate) TableName() string { return "ntf_template" }
