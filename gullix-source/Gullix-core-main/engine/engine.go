package engine

import (
	"encoding/json"
	"fmt"
	"net/http"
	"sync"

	JettyNat "core/jetty_nat"
	"core/logger"
	"core/tun"
)

var CoreManager *JettyNat.NatInfoManager

var (
	publisherMu   sync.Mutex
	publisherStop chan struct{}
	publisherDone chan struct{}
)

// HandlerFunc 定义了每个指令的标准处理函数签名
type HandlerFunc func(payload []byte) Response

var (
	router   = make(map[string]HandlerFunc) // 指令路由表
	routerMu sync.RWMutex                   // 读写锁，保证并发注册/查询路由时的安全
)

// Register 将一个 Action 和它对应的处理函数挂载到路由表中
func Register(action string, handler HandlerFunc) {
	routerMu.Lock()
	defer routerMu.Unlock()
	router[action] = handler
}

// InitEngine 挂载核心引擎并注册所有的默认路由
func InitEngine(m *JettyNat.NatInfoManager) {
	CoreManager = m
	mountCoreHandlers()
	startPublisher()
}

func startPublisher() {
	publisherMu.Lock()
	defer publisherMu.Unlock()
	if publisherStop != nil {
		return
	}
	stop := make(chan struct{})
	done := make(chan struct{})
	publisherStop = stop
	publisherDone = done
	go func() {
		defer close(done)
		mountPublish(stop)
	}()
}

// ShutdownEngine stops the event publisher and releases the manager reference
// so an embedded runtime can be started again in the same process. Product
// firewall rules are cleaned up synchronously first because TUN close
// goroutines are not tracked by the runtime wait group.
func ShutdownEngine() {
	tun.ShutdownTunDirectCleanup()
	publisherMu.Lock()
	stop := publisherStop
	done := publisherDone
	publisherStop = nil
	publisherDone = nil
	publisherMu.Unlock()
	if stop != nil {
		close(stop)
		<-done
	}
	CoreManager = nil
}

var (
	closeHandlerMu sync.RWMutex
	closeHandler   func()
)

// SetCloseHandler installs the embedded runtime's graceful stop hook. The
// CloseCore dispatch action uses it instead of os.Exit(0) when present.
func SetCloseHandler(handler func()) {
	closeHandlerMu.Lock()
	closeHandler = handler
	closeHandlerMu.Unlock()
}

func runCloseHandler() bool {
	closeHandlerMu.RLock()
	handler := closeHandler
	closeHandlerMu.RUnlock()
	if handler == nil {
		return false
	}
	handler()
	return true
}

// Dispatch 接收外部传入的 JSON 字节流，查表并分发执行 (供 HTTP API 或外部系统调用)
func Dispatch(reqJSON []byte, r *http.Request) Response {
	if CoreManager == nil {
		return Response{Success: false, Message: "核心引擎未启动"}
	}

	var req Request
	if err := json.Unmarshal(reqJSON, &req); err != nil {
		logger.Sugar.Infof("非法的指令格式 Action:%s,data:%s", req.Action, req.Payload)
		return Response{Success: false, Message: "非法的指令格式"}
	}

	routerMu.RLock()
	handler, exists := router[req.Action]
	routerMu.RUnlock()

	if !exists {
		return Response{Success: false, Message: fmt.Sprintf("未知的操作指令: %s", req.Action)}
	}

	return handler(req.Payload)
}
