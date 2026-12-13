package middleware

import (
	"time"

	"github.com/gin-contrib/cors"
	"github.com/gin-gonic/gin"
)

// CORS 跨域中间件
func CORS() gin.HandlerFunc {
	return cors.New(cors.Config{
		AllowOrigins:     []string{"*"},
		AllowMethods:     []string{"GET", "POST", "PUT", "DELETE", "OPTIONS", "PATCH"},
		AllowHeaders:     []string{"Origin", "Content-Type", "Accept", "Authorization", "X-Requested-With"},
		ExposeHeaders:    []string{"Content-Length", "Content-Type"},
		AllowCredentials: false,
		MaxAge:           12 * time.Hour,
	})
}

// RequestLog 请求日志中间件
func RequestLog() gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		path := c.Request.URL.Path

		c.Next()

		latency := time.Since(start)
		statusCode := c.Writer.Status()

		// 只记录非健康检查的请求
		if path != "/api/health" {
			// 使用标准 log 而非 zap，避免循环依赖
			gin.DefaultWriter.Write([]byte(
				time.Now().Format("2006-01-02 15:04:05") + " " +
					c.Request.Method + " " + path + " " +
					c.ClientIP() + " " +
					httpStatusText(statusCode) + " " +
					latency.String() + "\n",
			))
		}
	}
}

func httpStatusText(code int) string {
	switch {
	case code >= 200 && code < 300:
		return "[OK]"
	case code >= 300 && code < 400:
		return "[Redirect]"
	case code >= 400 && code < 500:
		return "[ClientError]"
	case code >= 500:
		return "[ServerError]"
	default:
		return "[Unknown]"
	}
}

// Recovery 异常恢复中间件
func Recovery() gin.HandlerFunc {
	return gin.Recovery()
}
