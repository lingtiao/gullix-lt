package web

import (
	"context"
	"errors"
	"fmt"
	"log"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"sync"
	"time"
)

type LifecycleStatus struct {
	Reachable    bool   `json:"reachable"`
	ManagedByWeb bool   `json:"managedByWeb"`
	PID          int    `json:"pid,omitempty"`
	Message      string `json:"message,omitempty"`
}

// CoreLifecycle owns attaching to an existing core and starting a standalone
// (never --managed) core process when needed.
type CoreLifecycle interface {
	Status(context.Context) LifecycleStatus
	Start(context.Context) (string, error)
	Stop(context.Context) (string, error)
	Restart(context.Context) (string, error)
	Bootstrap(context.Context)
}

type childProcess struct {
	cmd  *exec.Cmd
	done chan struct{}
	err  error // written before done is closed
}

func (c *childProcess) running() bool {
	if c == nil {
		return false
	}
	select {
	case <-c.done:
		return false
	default:
		return true
	}
}

type CoreManager struct {
	client     CoreClient
	dataDir    string
	coreBinary string
	coreAddr   string
	autoStart  bool
	opMu       sync.Mutex
	childMu    sync.Mutex
	child      *childProcess
}

func NewCoreManager(dataDir, coreBinary, coreAddrOverride string, autoStart bool, client CoreClient) *CoreManager {
	return &CoreManager{dataDir: dataDir, coreBinary: coreBinary, coreAddr: coreAddrOverride, autoStart: autoStart, client: client}
}

func (m *CoreManager) currentChild() *childProcess {
	m.childMu.Lock()
	defer m.childMu.Unlock()
	return m.child
}

func (m *CoreManager) setChild(child *childProcess) {
	m.childMu.Lock()
	m.child = child
	m.childMu.Unlock()
}

func (m *CoreManager) Status(ctx context.Context) LifecycleStatus {
	status := LifecycleStatus{}
	pingCtx, cancel := context.WithTimeout(ctx, 1400*time.Millisecond)
	defer cancel()
	if m.client != nil && m.client.Ping(pingCtx) == nil {
		status.Reachable = true
	}
	child := m.currentChild()
	if child.running() {
		status.ManagedByWeb = true
		status.PID = child.cmd.Process.Pid
	}
	switch {
	case status.Reachable && status.ManagedByWeb:
		status.Message = "核心在线（由 Web 启动）"
	case status.Reachable:
		status.Message = "已附加现有核心"
	case status.ManagedByWeb:
		status.Message = "核心正在启动"
	default:
		status.Message = "核心未运行"
	}
	return status
}

func (m *CoreManager) Bootstrap(ctx context.Context) {
	if m == nil || m.client == nil {
		return
	}
	if m.client.Ping(ctx) == nil {
		return
	}
	if m.currentChild().running() || !m.autoStart {
		return
	}
	if _, err := os.Stat(filepath.Join(m.dataDir, "config", "core.ini")); err != nil {
		return
	}
	bootCtx, cancel := context.WithTimeout(ctx, 30*time.Second)
	defer cancel()
	if _, err := m.Start(bootCtx); err != nil {
		log.Printf("gullix-web: 未自动启动核心: %v", err)
	}
}

func (m *CoreManager) controlAddress() (string, error) {
	return ControlAddress(m.dataDir, m.coreAddr)
}

func portInUse(address string) bool {
	conn, err := net.DialTimeout("tcp", address, 350*time.Millisecond)
	if err != nil {
		return false
	}
	_ = conn.Close()
	return true
}

func (m *CoreManager) Start(ctx context.Context) (string, error) {
	m.opMu.Lock()
	defer m.opMu.Unlock()
	return m.startLocked(ctx)
}

func (m *CoreManager) startLocked(ctx context.Context) (string, error) {
	// Prefer attaching to an already-running core; never spawn a duplicate.
	pingCtx, cancel := context.WithTimeout(ctx, 1500*time.Millisecond)
	reachable := m.client != nil && m.client.Ping(pingCtx) == nil
	cancel()
	if reachable {
		return "核心已在运行，已附加现有核心", nil
	}
	child := m.currentChild()
	if child.running() {
		return "", errors.New("核心进程正在启动或尚未就绪，请稍后刷新状态")
	}
	if !m.autoStart {
		return "", errors.New("核心未运行，且当前配置禁止 Web 启动核心（已启用 --no-core-autostart）")
	}
	if _, err := os.Stat(filepath.Join(m.dataDir, "config", "core.ini")); err != nil {
		return "", errors.New("数据目录尚未初始化（缺少 config/core.ini），请先创建本机身份")
	}
	address, err := m.controlAddress()
	if err != nil {
		return "", err
	}
	if portInUse(address) {
		return "", fmt.Errorf("核心控制端口 %s 已被占用但核心尚未就绪，请稍后重试或检查占用进程", address)
	}
	binary := m.coreBinary
	if binary == "" {
		binary = resolveExecutable("gullix-core", "")
	}
	if binary == "" {
		return "", errors.New("未找到 gullix-core；请使用完整节点包或通过 --core-bin 指定路径")
	}
	if info, err := os.Stat(binary); err != nil || info.IsDir() {
		return "", fmt.Errorf("核心可执行文件不可用: %s", binary)
	}
	if err := ctx.Err(); err != nil {
		return "", errors.New("请求已取消")
	}
	logDir := filepath.Join(m.dataDir, "logs")
	if err := os.MkdirAll(logDir, 0o700); err == nil {
		if logFile, err := os.OpenFile(filepath.Join(logDir, "web-core.log"), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o600); err == nil {
			defer logFile.Close()
			cmd := exec.Command(binary, "--data-dir", m.dataDir, "--no-pause")
			cmd.Dir = m.dataDir
			cmd.Stdout, cmd.Stderr = logFile, logFile
			cmd.Env = childEnvironment(m.dataDir)
			prepareDetachedProcess(cmd)
			if err := cmd.Start(); err != nil {
				return "", fmt.Errorf("启动核心失败: %v", err)
			}
			next := &childProcess{cmd: cmd, done: make(chan struct{})}
			m.setChild(next)
			go func() {
				next.err = cmd.Wait()
				close(next.done)
			}()
			return m.waitForCoreStart(ctx, next)
		}
	}
	return "", errors.New("无法创建核心日志文件（logs/web-core.log）")
}

func (m *CoreManager) waitForCoreStart(ctx context.Context, child *childProcess) (string, error) {
	deadline := time.NewTimer(20 * time.Second)
	defer deadline.Stop()
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-child.done:
			return "", fmt.Errorf("核心启动失败或提前退出，请查看日志 %s/logs/web-core.log 与 core.log", m.dataDir)
		case <-ctx.Done():
			return "", errors.New("等待核心启动已取消；核心可能仍在启动，请稍后刷新状态")
		case <-deadline.C:
			_ = terminateProcess(child.cmd.Process)
			return "", fmt.Errorf("核心启动超时，请查看日志 %s/logs/core.log", m.dataDir)
		case <-ticker.C:
			pingCtx, cancel := context.WithTimeout(ctx, 1000*time.Millisecond)
			err := m.client.Ping(pingCtx)
			cancel()
			if err == nil {
				return fmt.Sprintf("核心已启动（PID %d）", child.cmd.Process.Pid), nil
			}
		}
	}
}

func (m *CoreManager) Stop(ctx context.Context) (string, error) {
	m.opMu.Lock()
	defer m.opMu.Unlock()
	return m.stopLocked(ctx)
}

func (m *CoreManager) stopLocked(ctx context.Context) (string, error) {
	child := m.currentChild()
	pingCtx, cancel := context.WithTimeout(ctx, 1400*time.Millisecond)
	reachable := m.client != nil && m.client.Ping(pingCtx) == nil
	cancel()
	if !reachable && !child.running() {
		return "核心未运行", nil
	}
	if reachable {
		closeCtx, closeCancel := context.WithTimeout(ctx, 5*time.Second)
		err := m.client.CloseCore(closeCtx)
		closeCancel()
		if err != nil {
			// If the core disappeared concurrently, treat it as stopped.
			recheck, recheckCancel := context.WithTimeout(ctx, 1200*time.Millisecond)
			stillReachable := m.client.Ping(recheck) == nil
			recheckCancel()
			if stillReachable {
				return "", fmt.Errorf("停止核心失败: %v", err)
			}
		}
	}
	deadline := time.NewTimer(12 * time.Second)
	defer deadline.Stop()
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-deadline.C:
			if child.running() {
				_ = terminateProcess(child.cmd.Process)
			}
			return "", errors.New("核心未在预期时间内停止，请检查核心服务日志")
		case <-ticker.C:
			pingCtx, cancel := context.WithTimeout(ctx, 800*time.Millisecond)
			stillReachable := m.client.Ping(pingCtx) == nil
			cancel()
			if !stillReachable {
				if child == nil || !child.running() {
					return "核心已停止，Web 管理界面保持运行", nil
				}
				// Owned child is still exiting; wait briefly for process cleanup.
				select {
				case <-child.done:
					return "核心已停止，Web 管理界面保持运行", nil
				case <-time.After(4 * time.Second):
					_ = terminateProcess(child.cmd.Process)
					return "核心已停止，Web 管理界面保持运行", nil
				}
			}
		}
	}
}

func (m *CoreManager) Restart(ctx context.Context) (string, error) {
	m.opMu.Lock()
	defer m.opMu.Unlock()
	if _, err := m.stopLocked(ctx); err != nil {
		return "", err
	}
	// Give the control port a moment to be released after graceful shutdown.
	select {
	case <-ctx.Done():
		return "", errors.New("重启已取消")
	case <-time.After(350 * time.Millisecond):
	}
	return m.startLocked(ctx)
}
