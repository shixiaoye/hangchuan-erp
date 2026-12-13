package bootstrap

import (
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"sync/atomic"
	"syscall"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/config"
)

func init() { gin.SetMode(gin.TestMode) }

// waitForPort 等服务进入监听，避免"起了但还没 listen"导致的假失败
func waitForPort(t *testing.T, addr string) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		conn, err := net.DialTimeout("tcp", addr, 200*time.Millisecond)
		if err == nil {
			_ = conn.Close()
			return
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatalf("%s 未在 3s 内进入监听", addr)
}

func freePort(t *testing.T) int {
	t.Helper()
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("取空闲端口失败: %v", err)
	}
	port := l.Addr().(*net.TCPAddr).Port
	_ = l.Close()
	return port
}

// TestRunDrainsInFlightRequestBeforeReturning 这是"重启服务不影响其他端"的最后一环：
// 收到 SIGTERM 后必须等在途请求跑完才返回。若像改造前那样收到信号就 os.Exit(0)，
// 正在提交的表单/导入会被当场挖断，客户端看到的就是"莫名其妙失败一次"。
func TestRunDrainsInFlightRequestBeforeReturning(t *testing.T) {
	port := freePort(t)
	addr := fmt.Sprintf("127.0.0.1:%d", port)

	var preRan atomic.Int32
	// 覆盖前面用例可能留下的钩子注册，本测试只关心自己这两个
	shutdownMu.Lock()
	shutdownPreHooks = nil
	shutdownPostHooks = nil
	shutdownMu.Unlock()

	OnPreShutdown(func() { preRan.Add(1) })

	var postRan atomic.Int32
	OnPostShutdown(func() { postRan.Add(1) })

	r := gin.New()
	requestStarted := make(chan struct{})
	release := make(chan struct{})
	requestFinished := make(chan struct{})

	r.GET("/slow", func(c *gin.Context) {
		close(requestStarted)
		<-release
		c.JSON(http.StatusOK, gin.H{"ok": true})
		close(requestFinished)
	})

	cfg := &config.Config{}
	cfg.Server.Host = "127.0.0.1"
	cfg.Server.Port = port

	runErr := make(chan error, 1)
	go func() { runErr <- Run(r, cfg) }()
	waitForPort(t, addr)

	respCh := make(chan int, 1)
	go func() {
		resp, err := http.Get("http://" + addr + "/slow")
		if err != nil {
			t.Errorf("在途请求不该报错: %v", err)
			respCh <- 0
			return
		}
		defer resp.Body.Close()
		_, _ = io.Copy(io.Discard, resp.Body)
		respCh <- resp.StatusCode
	}()

	<-requestStarted

	// 请求还在飞行中就发退出信号（模拟 k8s/docker 的 stop）
	if err := syscall.Kill(syscall.Getpid(), syscall.SIGTERM); err != nil {
		t.Fatalf("发信号失败: %v", err)
	}

	// 关键断言 1：排水期间 Run 不能返回
	select {
	case err := <-runErr:
		t.Fatalf("Run 在在途请求完成前就返回了（err=%v），说明没有排水", err)
	case <-time.After(400 * time.Millisecond):
	}

	// 关键断言 2：摘流量入口（Nacos  deregister 那一类）必须先于排水完成
	if preRan.Load() != 1 {
		t.Error("PreShutdown 钩子未在排水之前执行，网关会继续把新流量打进来")
	}

	close(release)

	<-requestFinished
	if code := <-respCh; code != http.StatusOK {
		t.Errorf("在途请求应正常完成并拿到 200，实际 %d", code)
	}

	select {
	case err := <-runErr:
		if err != nil {
			t.Errorf("优雅关闭不应报错，实际 %v", err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("请求已排空但 Run 没有返回，关闭流程卡死")
	}

	// 关键断言 3：关连接池这类收尾必须在排空之后
	if postRan.Load() != 1 {
		t.Error("PostShutdown 钩子未执行，Redis/DB 连接池的收尾丢了")
	}
}

// TestRunReturnsListenError 端口被占用时必须把错误返回给调用方，
// 而不是静默阻塞——否则"服务其实没起来"只能靠人肉看日志发现。
func TestRunReturnsListenError(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("占位监听失败: %v", err)
	}
	defer ln.Close()

	port := ln.Addr().(*net.TCPAddr).Port
	cfg := &config.Config{}
	cfg.Server.Host = "127.0.0.1"
	cfg.Server.Port = port

	if err := Run(gin.New(), cfg); err == nil {
		t.Fatal("端口被占用时 Run 应返回错误")
	} else if errors.Is(err, http.ErrServerClosed) {
		t.Errorf("应返回真实监听错误而不是 ErrServerClosed: %v", err)
	}
}
