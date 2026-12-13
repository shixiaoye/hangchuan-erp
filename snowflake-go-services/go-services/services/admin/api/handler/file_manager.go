package handler

import (
	"fmt"
	"log"
	"path"
	"sort"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/uploader"
)

// 文件管理（PC「系统管理 / 文件管理」页面）
//
// 数据源就是当前生效的那个桶：列表来自对象存储的 LIST，不是数据库表。
// 这样历史文件（换成 MinIO 之前在 OSS 上传的）与手工传进桶里的对象都能看到，
// 不需要先补一张 files 表再回填。
//
// 与「文件存储」页面同一道门：仅超级管理员。删的是全平台共用的对象，
// 而且对象存储没有回收站，删了不可恢复 —— 所以删除前先查一次业务引用。

// 文件类型：按扩展名分四类，前端页签直接用
const (
	kindImage = "image"
	kindVideo = "video"
	kindAudio = "audio"
	kindFile  = "file"
)

const (
	filePageDefaultSize = 24
	filePageMaxSize     = 100
	fileDeleteMaxKeys   = 100
)

// fileRow 列表项：对象信息 + 展示用的派生字段
type fileRow struct {
	uploader.ObjectInfo
	Name string `json:"name"`
	Kind string `json:"kind"`
	// Refs 该文件在业务表里被引用多少处（合同附件 / 跟进图片语音 / 用户头像）
	Refs int `json:"refs"`
}

// RegisterFileRoutes 由 RegisterRoutes 调用，挂在同一个 /api/admin 组下
func (h *AdminHandler) RegisterFileRoutes(rg *gin.RouterGroup) {
	rg.GET("/files", h.ListFiles)
	rg.POST("/files/delete", h.DeleteFiles)
}

// ListFiles 浏览桶内对象。
//
// kind/keyword 在内存里过滤：对象存储没有「按扩展名+时间」这种查询能力，
// 只能先列出来再筛。单次扫描上限 uploader.MaxListObjects，超出时 truncated=true。
func (h *AdminHandler) ListFiles(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	kind := strings.TrimSpace(c.Query("kind"))
	if kind != "" && kind != kindImage && kind != kindVideo && kind != kindAudio && kind != kindFile {
		response.BadRequest(c, "文件类型只能是 image / video / audio / file")
		return
	}
	keyword := strings.ToLower(strings.TrimSpace(c.Query("keyword")))
	page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", strconv.Itoa(filePageDefaultSize)))
	if page < 1 {
		page = 1
	}
	if size < 1 || size > filePageMaxSize {
		size = filePageDefaultSize
	}

	objects, err := uploader.ListObjects("", uploader.MaxListObjects)
	if err != nil {
		// 厂商不支持 / 连不上 / 桶不存在都走这里，原文透出便于定位（页面只有超管能看）
		response.Error(c, 500, "读取对象存储失败："+err.Error())
		return
	}

	// counts 按关键字过滤后统计、不按类型过滤：这样页签上的数字是「当前搜索范围内各类型有多少」
	counts := map[string]int{kindImage: 0, kindVideo: 0, kindAudio: 0, kindFile: 0}
	matched := make([]uploader.ObjectInfo, 0, len(objects))
	for _, o := range objects {
		if keyword != "" && !strings.Contains(strings.ToLower(o.Key), keyword) {
			continue
		}
		k := kindOfKey(o.Key)
		counts[k]++
		if kind != "" && k != kind {
			continue
		}
		matched = append(matched, o)
	}

	// 最新上传排前面：每次上传的 key 是 {folder}/{UnixMilli}{ext}，但不同 folder 之间
	// 字典序会分组，所以必须按 LastModified 重排，不能依赖 LIST 的返回顺序
	sort.SliceStable(matched, func(i, j int) bool {
		return matched[i].LastModified.After(matched[j].LastModified)
	})

	total := len(matched)
	start := (page - 1) * size
	if start > total {
		start = total
	}
	end := start + size
	if end > total {
		end = total
	}
	pageItems := matched[start:end]

	rows := make([]fileRow, 0, len(pageItems))
	urls := make([]string, 0, len(pageItems))
	for _, o := range pageItems {
		rows = append(rows, fileRow{
			ObjectInfo: o,
			Name:       path.Base(o.Key),
			Kind:       kindOfKey(o.Key),
		})
		// 拼不出地址的厂商不参与引用比对：空串会误命中“file_path 为空”的业务行
		if o.URL != "" {
			urls = append(urls, o.URL)
		}
	}
	// 只对当前页做引用检查：每页最多 100 条，四条 IN 查询足够便宜
	refs := h.countFileRefs(urls)
	for i := range rows {
		rows[i].Refs = refs[rows[i].URL]
	}

	provider, bucket := uploader.Describe()
	response.Success(c, gin.H{
		"rows":      rows,
		"total":     total,
		"counts":    counts,
		"provider":  provider,
		"bucket":    bucket,
		"scanned":   len(objects),
		"limit":     uploader.MaxListObjects,
		"truncated": len(objects) >= uploader.MaxListObjects,
	})
}

// deleteFilesForm 批量删除入参。
// force=false 时，仍被业务数据引用的文件会被拒绝；前端确认过才带 true。
type deleteFilesForm struct {
	Keys  []string `json:"keys"`
	Force bool     `json:"force"`
}

type deleteFailure struct {
	Key   string `json:"key"`
	Error string `json:"error"`
}

// DeleteFiles 批量物理删除。
//
// 逐条删、逐条报错：批量删里某一条失败（比如权限不足）不应该让其余成功项也回滚，
// 但必须把失败的 key 和原因回给前端，不能假装全成功。
func (h *AdminHandler) DeleteFiles(c *gin.Context) {
	if !h.requireSuperAdmin(c) {
		return
	}
	var f deleteFilesForm
	if err := c.ShouldBindJSON(&f); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	// 去重 + 校验：同一 key 传两次会让「已删除数」虚高
	keys := make([]string, 0, len(f.Keys))
	seen := make(map[string]bool, len(f.Keys))
	for _, k := range f.Keys {
		k = strings.TrimSpace(k)
		if why := uploader.InvalidObjectKeyReason(k); why != "" {
			response.BadRequest(c, why)
			return
		}
		if seen[k] {
			continue
		}
		seen[k] = true
		keys = append(keys, k)
	}
	if len(keys) == 0 {
		response.BadRequest(c, "请选择要删除的文件")
		return
	}
	if len(keys) > fileDeleteMaxKeys {
		response.BadRequest(c, fmt.Sprintf("单次最多删除 %d 个文件", fileDeleteMaxKeys))
		return
	}

	// 引用检查：删掉被合同/跟进/头像引用的对象，业务数据里就留下坏图，且无法恢复
	if !f.Force {
		urls := make([]string, 0, len(keys))
		for _, k := range keys {
			if u := uploader.ObjectURL(k); u != "" {
				urls = append(urls, u)
			}
		}
		refs := h.countFileRefs(urls)
		blocked := 0
		for _, n := range refs {
			if n > 0 {
				blocked++
			}
		}
		if blocked > 0 {
			response.BadRequest(c, fmt.Sprintf("有 %d 个文件仍被业务数据引用（合同附件/跟进图片语音/用户头像），确认要删请重试并带上 force", blocked))
			return
		}
	}

	failures := make([]deleteFailure, 0)
	deleted := 0
	for _, k := range keys {
		if err := uploader.DeleteObject(k); err != nil {
			log.Printf("[FileManager] 删除对象失败 key=%s: %v", k, err)
			failures = append(failures, deleteFailure{Key: k, Error: err.Error()})
			continue
		}
		deleted++
	}
	response.Success(c, gin.H{
		"deleted": deleted,
		"failed":  failures,
	})
}

// countFileRefs 统计每个 URL 在业务表里被引用多少次。
//
// 只覆盖真的存了这个 URL 的列，且查询失败一律忽略（表不存在/字段改名都不该让
// 文件管理页整体不可用）。日志留痕，便于发现「引用检查悄悄失效」。
func (h *AdminHandler) countFileRefs(urls []string) map[string]int {
	result := make(map[string]int, len(urls))
	if len(urls) == 0 {
		return result
	}
	sources := []struct {
		table  string
		column string
	}{
		{"t_contract_file", "file_path"}, // 合同附件
		{"t_follow_image", "image_path"}, // 跟进图片
		{"t_follow_voice", "voice_path"}, // 跟进语音
		{"bff_user", "avatar"},           // 用户头像
	}
	for _, s := range sources {
		var found []string
		if err := h.db.Table(s.table).Where(s.column+" IN ?", urls).Pluck(s.column, &found).Error; err != nil {
			log.Printf("[FileManager] 引用检查跳过 %s.%s: %v", s.table, s.column, err)
			continue
		}
		for _, u := range found {
			result[u]++
		}
	}
	return result
}

// kindOfKey 按扩展名归类。视频/音频优先于「文件」，图片覆盖 APP 能上传的常见格式。
func kindOfKey(key string) string {
	ext := strings.ToLower(path.Ext(key))
	switch ext {
	case ".jpg", ".jpeg", ".png", ".gif", ".webp", ".bmp", ".heic", ".heif", ".svg":
		return kindImage
	case ".mp4", ".mov", ".m4v", ".avi", ".mkv", ".webm", ".3gp":
		return kindVideo
	case ".mp3", ".wav", ".m4a", ".aac", ".amr", ".ogg", ".flac", ".silk":
		return kindAudio
	}
	return kindFile
}
