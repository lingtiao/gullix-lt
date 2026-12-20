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
	"strings"
	"sync"
	"time"
)

type LifecycleStatus struct {
	Reachable    bool   `json:"reachable"`
	ManagedByWeb bool   `json:"managedByWeb"`
	PID          int    `json:"pid,omitempty"`
	Message      string `json:"message,omitempty"`
}

// CoreLifecycle owns attaching to an existing core, coordinating with a
// user-level systemd gullix-core.service when present, or starting a standalone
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
	client       CoreClient
	boot         BootService
	dataDir      string
	coreBinary   string
	coreAddr     string
	autoStart    bool
	startTimeout time.Duration
	stopTimeout  time.Duration
	restartDelay time.Duration
	opMu         sync.Mutex
	childMu      sync.Mutex
	child        *childProcess
}

func NewCoreManager(dataDir, coreBinary, coreAddrOverride string, autoStart bool, client CoreClient, boot BootService) *CoreManager {
	return &CoreManager{
		client: client, boot: boot, dataDir: dataDir, coreBinary: coreBinary,
		coreAddr: coreAddrOverride, autoStart: autoStart,
		startTimeout: 20 * time.Second, stopTimeout: 12 * time.Second, restartDelay: 350 * time.Millisecond,
	}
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

func (m *CoreManager) ping(ctx context.Context, timeout time.Duration) bool {
	if m == nil || m.client == nil {
		return false
	}
	if timeout <= 0 {
		timeout = 1200 * time.Millisecond
	}
	pingCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	return m.client.Ping(pingCtx) == nil
}

func (m *CoreManager) Status(ctx context.Context) LifecycleStatus {
	status := LifecycleStatus{}
	if m.ping(ctx, 1400*time.Millisecond) {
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
	if m.ping(ctx, 1400*time.Millisecond) {
		return
	}
	if m.currentChild().running() || !m.autoStart {
		return
	}
	if _, err := os.Stat(filepath.Join(m.dataDir, "config", "core.ini")); err != nil {
		return
	}
	bootCtx, cancel := context.WithTimeout(ctx, 35*time.Second)
	defer cancel()

	state, bootErr := m.systemdState(bootCtx)
	if bootErr != nil && !errors.Is(bootErr, ErrSystemdUnavailable) && !errors.Is(bootErr, ErrUnsupported) && !errors.Is(bootErr, ErrUnitMissing) {
		log.Printf("gullix-web: 未自动启动核心: %v", bootErr)
		return
	}
	if bootErr == nil && state.Exists {
		switch {
		case strings.HasPrefix(state.UnitFileState, "enabled"):
			// The enabled user unit is owned by systemd at boot. Web only waits
			// for an already starting/running core and attaches; it never starts
			// the unit or spawns an independent core from Bootstrap.
			if unitMatchesDataDir(state, m.dataDir) && unitIsRunningOrStarting(state) {
				if err := m.waitReachable(bootCtx, m.startTimeout); err != nil {
					log.Printf("gullix-web: 等待已启用的 gullix-core.service 控制接口就绪失败（未启动第二个核心）: %v", err)
				}
			}
			return
		case strings.HasPrefix(state.UnitFileState, "disabled"):
			// Disabling core autostart also disables Web's automatic startup:
			// Bootstrap may attach to an existing core but never starts the unit
			// or spawns an independent core. Manual Start via the Web UI remains
			// allowed and calls systemctl start without enabling the unit.
			if unitMatchesDataDir(state, m.dataDir) && unitIsRunningOrStarting(state) {
				if err := m.waitReachable(bootCtx, m.startTimeout); err != nil {
					log.Printf("gullix-web: 等待现有核心控制接口就绪失败（核心开机自启已关闭，未启动第二个核心）: %v", err)
				}
			}
			return
		}
	}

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

// splitUnitArgs tokenizes a systemd ExecStart line well enough to recover
// quoted --data-dir paths with spaces/escaped characters.
func splitUnitArgs(line string) []string {
	var args []string
	var current strings.Builder
	inQuote, started, escaped := false, false, false
	for _, r := range line {
		switch {
		case escaped:
			current.WriteRune(r)
			escaped = false
			started = true
		case r == '\\':
			escaped = true
			started = true
		case r == '"':
			inQuote = !inQuote
			started = true
		case !inQuote && (r == ' ' || r == '\t'):
			if started {
				args = append(args, current.String())
				current.Reset()
				started = false
			}
		default:
			current.WriteRune(r)
			started = true
		}
	}
	if started {
		args = append(args, current.String())
	}
	for i := range args {
		args[i] = strings.ReplaceAll(strings.ReplaceAll(args[i], "%%", "%"), "$$", "$")
	}
	return args
}

func unitFileDataDir(path string) (string, bool) {
	path = strings.TrimSpace(path)
	if path == "" {
		return "", false
	}
	info, err := os.Stat(path)
	if err != nil || !info.Mode().IsRegular() || info.Size() > 128<<10 {
		return "", false
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return "", false
	}
	for _, raw := range strings.Split(string(data), "\n") {
		line := strings.TrimSpace(raw)
		if !strings.HasPrefix(line, "ExecStart=") {
			continue
		}
		value := strings.TrimSpace(strings.TrimPrefix(line, "ExecStart="))
		args := splitUnitArgs(value)
		for i := 0; i+1 < len(args); i++ {
			if args[i] == "--data-dir" {
				return filepath.Clean(args[i+1]), true
			}
			if strings.HasPrefix(args[i], "--data-dir=") {
				return filepath.Clean(strings.TrimPrefix(args[i], "--data-dir=")), true
			}
		}
	}
	return "", false
}

// unitMatchesDataDir prevents a Web instance for a temporary/alternate data
// directory from starting or stopping an unrelated user unit. An empty
// FragmentPath is treated as matching for injected/mock unit states.
func unitMatchesDataDir(state UnitState, dataDir string) bool {
	if strings.TrimSpace(state.FragmentPath) == "" {
		return true
	}
	configured, ok := unitFileDataDir(state.FragmentPath)
	if !ok {
		return false
	}
	want, err := filepath.Abs(dataDir)
	if err != nil {
		want = dataDir
	}
	if abs, err := filepath.Abs(configured); err == nil {
		configured = abs
	}
	return filepath.Clean(configured) == filepath.Clean(want)
}

func (m *CoreManager) systemdState(ctx context.Context) (UnitState, error) {
	if m.boot == nil || !m.boot.Supported() {
		return UnitState{}, ErrUnsupported
	}
	callCtx, cancel := context.WithTimeout(ctx, 6*time.Second)
	defer cancel()
	state, err := m.boot.UnitState(callCtx)
	if err != nil {
		if errors.Is(err, ErrUnitMissing) {
			return UnitState{UnitName: CoreServiceName, LoadState: "not-found", UnitFileState: "not-found", ActiveState: "inactive"}, nil
		}
		return state, err
	}
	return state, nil
}

func (m *CoreManager) waitReachable(ctx context.Context, timeout time.Duration) error {
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	if m.ping(ctx, 900*time.Millisecond) {
		return nil
	}
	deadline := time.NewTimer(timeout)
	defer deadline.Stop()
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return errors.New("等待核心启动已取消；核心可能仍在启动")
		case <-deadline.C:
			return errors.New("等待核心控制接口就绪超时")
		case <-ticker.C:
			if m.ping(ctx, 900*time.Millisecond) {
				return nil
			}
		}
	}
}

func (m *CoreManager) waitForSystemdStopped(ctx context.Context) error {
	timeout := m.stopTimeout
	if timeout <= 0 {
		timeout = 12 * time.Second
	}
	deadline := time.NewTimer(timeout)
	defer deadline.Stop()
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()
	for {
		unreachable := !m.ping(ctx, 800*time.Millisecond)
		state, stateErr := m.systemdState(ctx)
		if stateErr == nil {
			if !unitIsRunningOrStarting(state) && unreachable {
				return nil
			}
		} else if errors.Is(stateErr, ErrSystemdUnavailable) && unreachable {
			return nil
		}
		select {
		case <-ctx.Done():
			return errors.New("等待核心停止已取消")
		case <-deadline.C:
			return errors.New("gullix-core.service 未在预期时间内停止，请查看 systemctl --user status gullix-core.service")
		case <-ticker.C:
		}
	}
}

func (m *CoreManager) Start(ctx context.Context) (string, error) {
	m.opMu.Lock()
	defer m.opMu.Unlock()
	return m.startLocked(ctx)
}

func (m *CoreManager) startLocked(ctx context.Context) (string, error) {
	// Prefer attaching to an already-running core; never spawn a duplicate.
	if m.ping(ctx, 1500*time.Millisecond) {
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
	state, bootErr := m.systemdState(ctx)
	if bootErr != nil && !errors.Is(bootErr, ErrSystemdUnavailable) && !errors.Is(bootErr, ErrUnsupported) && !errors.Is(bootErr, ErrUnitMissing) {
		return "", bootErr
	}
	if bootErr == nil && state.Exists {
		if unitMatchesDataDir(state, m.dataDir) {
			return m.startThroughSystemd(ctx, state)
		}
		log.Printf("gullix-web: 用户级 gullix-core.service 的数据目录与当前 Web 不一致，改为独立核心启动")
	} else if errors.Is(bootErr, ErrSystemdUnavailable) {
		log.Printf("gullix-web: 用户级 systemd 暂不可用，回退到独立核心启动: %v", bootErr)
	}
	return m.startIndependentLocked(ctx)
}

func (m *CoreManager) startThroughSystemd(ctx context.Context, state UnitState) (string, error) {
	if unitIsRunningOrStarting(state) {
		// systemd is already starting or running the unit. Wait for the core
		// control interface instead of launching a second core process.
		if err := m.waitReachable(ctx, m.startTimeout); err != nil {
			return "", errors.New("gullix-core.service 正在运行或启动中，但核心控制接口未就绪；请查看 systemctl --user status gullix-core.service（未启动第二个核心）")
		}
		return "核心已由 systemd 启动，已附加现有核心", nil
	}
	address, err := m.controlAddress()
	if err != nil {
		return "", err
	}
	if portInUse(address) {
		return "", fmt.Errorf("核心控制端口 %s 已被占用但核心尚未就绪，请稍后重试或检查占用进程", address)
	}
	startCtx, cancel := context.WithTimeout(ctx, 15*time.Second)
	err = m.boot.StartUnit(startCtx)
	cancel()
	if err != nil {
		return "", fmt.Errorf("通过 systemd 启动 gullix-core.service 失败: %w", err)
	}
	if err := m.waitReachable(ctx, m.startTimeout); err != nil {
		now, stateErr := m.systemdState(ctx)
		if stateErr == nil && now.Exists && !unitIsRunningOrStarting(now) {
			return "", errors.New("gullix-core.service 启动失败（unit 未处于 active），请查看 systemctl --user status gullix-core.service 与核心日志")
		}
		return "", fmt.Errorf("核心启动超时：gullix-core.service 已启动但控制接口未就绪，请查看 %s/logs/core.log", m.dataDir)
	}
	return "核心已通过 systemd 启动（gullix-core.service）", nil
}

func (m *CoreManager) startIndependentLocked(ctx context.Context) (string, error) {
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
	timeout := m.startTimeout
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	deadline := time.NewTimer(timeout)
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
			if m.ping(ctx, 1000*time.Millisecond) {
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
	reachable := m.ping(ctx, 1400*time.Millisecond)
	state, bootErr := m.systemdState(ctx)
	if bootErr != nil && !errors.Is(bootErr, ErrSystemdUnavailable) && !errors.Is(bootErr, ErrUnsupported) && !errors.Is(bootErr, ErrUnitMissing) {
		return "", bootErr
	}
	if bootErr == nil && state.Exists && unitMatchesDataDir(state, m.dataDir) && unitIsRunningOrStarting(state) {
		return m.stopThroughSystemd(ctx)
	}
	if !reachable && !child.running() {
		return "核心未运行", nil
	}
	return m.stopIndependentLocked(ctx, child, reachable)
}

func (m *CoreManager) stopThroughSystemd(ctx context.Context) (string, error) {
	stopCtx, cancel := context.WithTimeout(ctx, 15*time.Second)
	err := m.boot.StopUnit(stopCtx)
	cancel()
	if err != nil {
		return "", fmt.Errorf("通过 systemd 停止 gullix-core.service 失败: %w", err)
	}
	if err := m.waitForSystemdStopped(ctx); err != nil {
		return "", err
	}
	return "核心已停止（systemd gullix-core.service 已停止），Web 管理界面保持运行", nil
}

func (m *CoreManager) stopIndependentLocked(ctx context.Context, child *childProcess, reachable bool) (string, error) {
	if reachable {
		closeCtx, closeCancel := context.WithTimeout(ctx, 5*time.Second)
		err := m.client.CloseCore(closeCtx)
		closeCancel()
		if err != nil {
			if m.ping(ctx, 1200*time.Millisecond) {
				return "", fmt.Errorf("停止核心失败: %v", err)
			}
		}
	}
	timeout := m.stopTimeout
	if timeout <= 0 {
		timeout = 12 * time.Second
	}
	deadline := time.NewTimer(timeout)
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
			if !m.ping(ctx, 800*time.Millisecond) {
				if child == nil || !child.running() {
					return "核心已停止，Web 管理界面保持运行", nil
				}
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
	state, bootErr := m.systemdState(ctx)
	if bootErr != nil && !errors.Is(bootErr, ErrSystemdUnavailable) && !errors.Is(bootErr, ErrUnsupported) && !errors.Is(bootErr, ErrUnitMissing) {
		return "", bootErr
	}
	if bootErr == nil && state.Exists && unitMatchesDataDir(state, m.dataDir) {
		if unitIsRunningOrStarting(state) {
			restartCtx, cancel := context.WithTimeout(ctx, 20*time.Second)
			err := m.boot.RestartUnit(restartCtx)
			cancel()
			if err != nil {
				return "", fmt.Errorf("通过 systemd 重启 gullix-core.service 失败: %w", err)
			}
			if err := m.waitReachable(ctx, m.startTimeout); err != nil {
				return "", errors.New("gullix-core.service 已重启但核心控制接口未就绪；请查看 systemctl --user status gullix-core.service")
			}
			return "核心已通过 systemd 重启（gullix-core.service）", nil
		}
		reachable := m.ping(ctx, 1400*time.Millisecond)
		child := m.currentChild()
		if !reachable && !child.running() && !m.autoStart {
			return "", errors.New("核心未运行，且当前配置禁止 Web 启动核心（已启用 --no-core-autostart）")
		}
		if reachable || child.running() {
			// A standalone core is running while the unit is inactive; stop it
			// first so the systemd-started core does not fight over the port.
			if _, err := m.stopIndependentLocked(ctx, child, reachable); err != nil {
				return "", err
			}
			select {
			case <-ctx.Done():
				return "", errors.New("重启已取消")
			case <-time.After(m.restartDelay):
			}
		}
		return m.startThroughSystemd(ctx, state)
	}
	if _, err := m.stopLocked(ctx); err != nil {
		return "", err
	}
	select {
	case <-ctx.Done():
		return "", errors.New("重启已取消")
	case <-time.After(m.restartDelay):
	}
	return m.startLocked(ctx)
}
