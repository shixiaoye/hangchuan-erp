package response

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
)

// Response 统一响应结构
type Response struct {
	Code      int         `json:"code"`
	Msg       string      `json:"msg"`
	Data      interface{} `json:"data,omitempty"`
	Timestamp int64       `json:"timestamp"`
}

// PageResult 分页结果
type PageResult struct {
	Rows  interface{} `json:"rows"`
	Total int64       `json:"total"`
	Page  int         `json:"page"`
	Size  int         `json:"size"`
}

// paginated 内部分页包装
type paginated struct {
	Rows  interface{} `json:"rows"`
	Total int64       `json:"total"`
}

func newResponse(code int, msg string, data interface{}) *Response {
	return &Response{
		Code:      code,
		Msg:       msg,
		Data:      data,
		Timestamp: time.Now().UnixMilli(),
	}
}

// Success 成功响应
func Success(c *gin.Context, data interface{}) {
	c.JSON(http.StatusOK, newResponse(200, "success", data))
}

// SuccessMsg 带消息的成功响应
func SuccessMsg(c *gin.Context, msg string, data interface{}) {
	c.JSON(http.StatusOK, newResponse(200, msg, data))
}

// SuccessPage 分页成功响应
func SuccessPage(c *gin.Context, rows interface{}, total int64, page, size int) {
	c.JSON(http.StatusOK, newResponse(200, "success", PageResult{
		Rows:  rows,
		Total: total,
		Page:  page,
		Size:  size,
	}))
}

// Error 错误响应
func Error(c *gin.Context, code int, msg string) {
	c.JSON(http.StatusOK, newResponse(code, msg, nil))
}

// BadRequest 参数错误
func BadRequest(c *gin.Context, msg string) {
	Error(c, 400, msg)
}

// Unauthorized 未授权
func Unauthorized(c *gin.Context, msg string) {
	Error(c, 401, msg)
}

// Forbidden 无权限
func Forbidden(c *gin.Context, msg string) {
	Error(c, 403, msg)
}

// NotFound 未找到
func NotFound(c *gin.Context) {
	Error(c, 404, "资源不存在")
}

// ServerError 服务器错误
func ServerError(c *gin.Context, msg string) {
	Error(c, 500, msg)
}
