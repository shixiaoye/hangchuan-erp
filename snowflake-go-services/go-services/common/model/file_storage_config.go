package model

import "time"

// FileStorageConfig 文件存储配置（file_storage_config 表的权威定义）
//
// 为什么放 common/model 而不是某个服务的 model 包：这张表有两个以上使用者 ——
// common/uploader 按 enabled='1' 的那行构造上传器（60 秒热刷新），写入口在 admin 服务
// （PC「文件存储」页面，仅超管可改）。两处各抄一份列名定义的话，加一列必然漏一处，
// 所以按约定提到 common/model 单点定义。
//
// AccessSecret 打成 json:"-"：读取路径（列表/详情）不可能把它带出去；
// 写入走 handler 里的表单结构体，不复用本结构，避免“能读不能写”反过来变成“能读能写”。
type FileStorageConfig struct {
	ID           int64      `gorm:"column:id;primaryKey;autoIncrement" json:"id"`
	Provider     string     `gorm:"column:provider;size:32" json:"provider"`
	Endpoint     string     `gorm:"column:endpoint;size:255" json:"endpoint"`
	Bucket       string     `gorm:"column:bucket;size:128" json:"bucket"`
	BucketURL    string     `gorm:"column:bucket_url;size:255" json:"bucketUrl"`
	AccessKey    string     `gorm:"column:access_key;size:255" json:"accessKey"`
	AccessSecret string     `gorm:"column:access_secret;size:255" json:"-"`
	Region       string     `gorm:"column:region;size:64" json:"region"`
	Enabled      string     `gorm:"column:enabled;size:1;default:0" json:"enabled"`
	Remark       string     `gorm:"column:remark;size:255" json:"remark"`
	CreateTime   *time.Time `gorm:"column:create_time" json:"createTime"`
	UpdateTime   *time.Time `gorm:"column:update_time" json:"updateTime"`
}

func (FileStorageConfig) TableName() string { return "file_storage_config" }
