// Package corelib embeds the Gullix core engine in a process without using
// os.Exit, process signals, or the GULLIX_CORE_READY stdout protocol.
package corelib

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"sync"
	"time"

	"core/desktopinit"
	"core/engine"
	JettyNat "core/jetty_nat"
	"core/load"
	"core/logger"
	"core/tun"
	"core/version"
)

// Revision identifies this embedded-core build in status output and in the
// packaged IPA verification checks.
const Revision = "ios-corelib-phase1-1"

const (
	// RouteBackendIOS names the in-memory iOS route backend.
	RouteBackendIOS = "ios-virtual"
	// RouteConflictScopeIOS documents what iOS can actually check.
	RouteConflictScopeIOS = "仅检查虚拟网段、保留网段与自身路由"
	// RouteLimitationIOS describes the system-route-table limitation.
	RouteLimitationIOS = "iOS 无法枚举或修改系统路由表；共享 LAN 路由通过 NEPacketTunnelNetworkSettings.includedRoutes 生效"
)

// Options controls the embedded core lifecycle.
type Options struct {
	// DataDir is the core data directory. An empty value uses the current
	// working directory. The directory is created when needed.
	DataDir string
	// DeviceName is used only when InitIfMissing creates a new identity.
	DeviceName string
	// InitIfMissing creates config/core.ini and side files when missing. An
	// existing identity is never overwritten.
	InitIfMissing bool
	// DebugLog enables the console debug logger. File logging is always on.
	DebugLog bool
	// DiagnosticEvents enables the core's GULLIX_START_ERROR/GULLIX_DIAGNOSTIC
	// stderr event stream used by the desktop launcher.
	DiagnosticEvents bool
	// EnableTun forces TUN on in memory without rewriting core.ini. The iOS
	// extension attaches its packet bridge before starting the core.
	EnableTun bool
}

// PlatformStatus contains platform-specific bridge and route diagnostics.
type PlatformStatus struct {
	BridgeAttached     bool     `json:"bridgeAttached"`
	BridgePeers        int      `json:"bridgePeers"`
	BridgeReadFromOS   uint64   `json:"bridgeReadFromOS"`
	BridgeWroteToOS    uint64   `json:"bridgeWroteToOS"`
	BridgeDropped      uint64   `json:"bridgeDropped"`
	BridgeProbeEchoes  uint64   `json:"bridgeProbeEchoes"`
	BaseRoutes         []string `json:"baseRoutes,omitempty"`
	IncludedRoutes     []string `json:"includedRoutes,omitempty"`
	ManagedLANs        []string `json:"managedLanCIDRs,omitempty"`
	RouteBackend       string   `json:"routeBackend,omitempty"`
	RouteConflictScope string   `json:"routeConflictScope,omitempty"`
	RouteLimitation    string   `json:"routeLimitation,omitempty"`
}

// Status is the safe, secret-free state exposed to the PoC app and C API.
type Status struct {
	Revision            string         `json:"revision"`
	Running             bool           `json:"running"`
	Starting            bool           `json:"starting"`
	DataDir             string         `json:"dataDir,omitempty"`
	DeviceName          string         `json:"deviceName,omitempty"`
	CoreVersion         string         `json:"coreVersion"`
	CoreFull            string         `json:"coreFull,omitempty"`
	GoVersion           string         `json:"goVersion,omitempty"`
	Platform            string         `json:"platform,omitempty"`
	GRPCAddr            string         `json:"grpcAddr,omitempty"`
	ListenPort          string         `json:"listenPort,omitempty"`
	TunOn               bool           `json:"tunOn"`
	TunReady            bool           `json:"tunReady"`
	AutoRoute           bool           `json:"autoRoute"`
	StartedAt           string         `json:"startedAt,omitempty"`
	StoppedAt           string         `json:"stoppedAt,omitempty"`
	LastStartDurationMs int64          `json:"lastStartDurationMs,omitempty"`
	Error               string         `json:"error,omitempty"`
	PlatformInfo        PlatformStatus `json:"platformInfo"`
}

// Runtime owns one embedded core lifecycle. Start and Stop are serialized;
// Status may be called from any goroutine.
type Runtime struct {
	opts Options

	opMu    sync.Mutex
	stateMu sync.Mutex

	running  bool
	starting bool
	cancel   context.CancelFunc
	wg       *sync.WaitGroup
	done     chan struct{}

	dataDir    string
	deviceName string
	grpcAddr   string
	listenPort string
	startedAt  time.Time
	stoppedAt  time.Time
	lastStart  time.Duration
	lastErr    error
}

// New returns a Runtime for opts. Call Start to run it.
func New(opts Options) *Runtime {
	return &Runtime{opts: opts}
}

// Start brings the core up and returns after its listeners are ready. Calling
// Start on an already running runtime is a no-op.
func (r *Runtime) Start() (err error) {
	r.opMu.Lock()
	defer r.opMu.Unlock()

	r.stateMu.Lock()
	if r.running {
		r.stateMu.Unlock()
		return nil
	}
	r.starting = true
	r.lastErr = nil
	r.startedAt = time.Time{}
	r.stoppedAt = time.Time{}
	startedAt := time.Now()
	done := make(chan struct{})
	r.done = done
	r.stateMu.Unlock()

	defer func() {
		if rec := recover(); rec != nil {
			err = fmt.Errorf("核心启动发生致命崩溃 (Panic): %v", rec)
			logger.Sugar.Errorw("核心引擎发生致命崩溃", "error", err, "panic_stack", string(debug.Stack()))
		}
		r.stateMu.Lock()
		r.starting = false
		r.lastStart = time.Since(startedAt)
		if err == nil {
			r.stateMu.Unlock()
			return
		}
		r.running = false
		r.lastErr = err
		r.stoppedAt = time.Now()
		cancel, wg := r.cancel, r.wg
		r.cancel = nil
		r.wg = nil
		r.stateMu.Unlock()
		if cancel != nil || wg != nil {
			r.stopResources(cancel, wg)
		}
		close(done)
	}()

	if err = r.startLocked(); err != nil {
		return err
	}
	r.stateMu.Lock()
	r.running = true
	r.startedAt = startedAt
	r.stateMu.Unlock()
	engine.SetCloseHandler(r.Stop)
	return nil
}

// Stop cancels the core, releases its sockets, and waits for its goroutines.
// It is safe to call multiple times and on a never-started runtime.
func (r *Runtime) Stop() {
	r.opMu.Lock()
	defer r.opMu.Unlock()

	r.stateMu.Lock()
	if !r.running {
		r.stateMu.Unlock()
		return
	}
	cancel, wg, done := r.cancel, r.wg, r.done
	r.running = false
	r.cancel = nil
	r.wg = nil
	r.stateMu.Unlock()

	logger.Sugar.Infof("正在关闭...")
	r.stopResources(cancel, wg)

	r.stateMu.Lock()
	r.stoppedAt = time.Now()
	r.lastErr = nil
	if done != nil {
		close(done)
	}
	r.stateMu.Unlock()
}

// Done returns a channel closed when the current run stops. A runtime that has
// never started returns an already closed channel.
func (r *Runtime) Done() <-chan struct{} {
	r.stateMu.Lock()
	defer r.stateMu.Unlock()
	if r.done == nil {
		ch := make(chan struct{})
		close(ch)
		return ch
	}
	return r.done
}

// Status returns a copy of the current, secret-free runtime status.
func (r *Runtime) Status() Status {
	info := version.Current()
	r.stateMu.Lock()
	running := r.running
	starting := r.starting
	dataDir := r.dataDir
	deviceName := r.deviceName
	grpcAddr := r.grpcAddr
	listenPort := r.listenPort
	startedAt := r.startedAt
	stoppedAt := r.stoppedAt
	lastStart := r.lastStart
	lastErr := r.lastErr
	r.stateMu.Unlock()

	status := Status{
		Revision:            Revision,
		Running:             running,
		Starting:            starting,
		DataDir:             dataDir,
		DeviceName:          deviceName,
		CoreVersion:         info.Version,
		CoreFull:            info.Full(),
		GoVersion:           info.Go,
		Platform:            runtime.GOOS + "/" + runtime.GOARCH,
		GRPCAddr:            grpcAddr,
		ListenPort:          listenPort,
		LastStartDurationMs: lastStart.Milliseconds(),
		PlatformInfo:        platformStatus(),
	}
	if !startedAt.IsZero() {
		status.StartedAt = startedAt.UTC().Format(time.RFC3339Nano)
	}
	if !stoppedAt.IsZero() {
		status.StoppedAt = stoppedAt.UTC().Format(time.RFC3339Nano)
	}
	if lastErr != nil && !running {
		status.Error = lastErr.Error()
	}
	if m := JettyNat.GetManager(); m != nil && running {
		if m.Config != nil {
			status.TunOn = m.Config.TunEnabled()
		}
		status.AutoRoute = m.GetRouteSettings().AutoRoute
	}
	status.TunReady = tun.Ready()
	return status
}

func (r *Runtime) startLocked() error {
	opts := r.opts
	dataDir, err := resolveDataDir(opts.DataDir)
	if err != nil {
		return fmt.Errorf("解析核心数据目录失败: %w", err)
	}
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return fmt.Errorf("创建核心数据目录失败: %w", err)
	}
	if err := os.Chdir(dataDir); err != nil {
		return fmt.Errorf("切换核心数据目录失败: %w", err)
	}
	if err := os.MkdirAll("logs", 0o700); err != nil {
		return fmt.Errorf("创建核心日志目录失败: %w", err)
	}
	logger.InitLogger("logs/core.log", opts.DebugLog, opts.DiagnosticEvents)
	logger.Sugar.Infof("核心启动: %s", version.Full())
	logger.Sugar.Infof("核心运行数据目录: %s", dataDir)

	if opts.InitIfMissing {
		created, err := ensureIdentity(dataDir, opts.DeviceName)
		if err != nil {
			return err
		}
		if created {
			logger.Sugar.Infof("已初始化新的核心身份")
		}
	}

	ctx, cancel := context.WithCancel(context.Background())
	r.stateMu.Lock()
	r.cancel = cancel
	r.dataDir = dataDir
	r.stateMu.Unlock()

	wg, err := load.LoadWithOptions(ctx, cancel, load.Options{EnableTun: opts.EnableTun})
	if err != nil {
		cancel()
		logger.Sugar.Errorw("核心启动或运行失败", "error", err)
		return err
	}

	// Record the non-secret configuration used for status reporting.
	cfg, cfgErr := JettyNat.LoadConfig(JettyNat.ConfigPath)
	r.stateMu.Lock()
	r.wg = wg
	if cfgErr == nil {
		r.deviceName = cfg.Common.Name
		r.grpcAddr = cfg.Common.CoreGRPCAddr
		r.listenPort = cfg.Common.ListenPort
	} else {
		r.deviceName = opts.DeviceName
	}
	r.stateMu.Unlock()
	logger.Sugar.Infof("核心已就绪: grpc=%s listenPort=%s", r.grpcAddr, r.listenPort)
	return nil
}

func (r *Runtime) stopResources(cancel context.CancelFunc, wg *sync.WaitGroup) {
	if cancel != nil {
		cancel()
	}
	if m := JettyNat.GetManager(); m != nil {
		m.CloseAllConnection()
		m.Cancel()
	}
	if wg != nil {
		wg.Wait()
	}
	if m := JettyNat.GetManager(); m != nil {
		m.CloseQUICTransport()
	}
	engine.ShutdownEngine()
	JettyNat.SetManager(nil)
	logger.Sugar.Info("核心引擎已停止")
	logger.Sync()
	logger.Close()
}

func resolveDataDir(dir string) (string, error) {
	if dir == "" {
		wd, err := os.Getwd()
		if err != nil {
			return "", err
		}
		dir = wd
	}
	return filepath.Abs(dir)
}

// ensureIdentity creates config/core.ini (and its side files) only when it is
// missing. An existing identity is never modified.
func ensureIdentity(dataDir, deviceName string) (created bool, err error) {
	configPath := filepath.Join(dataDir, "config", "core.ini")
	if _, statErr := os.Stat(configPath); statErr == nil {
		return false, nil
	} else if !errors.Is(statErr, os.ErrNotExist) {
		return false, fmt.Errorf("检查核心配置失败: %w", statErr)
	}
	name := deviceName
	if name == "" {
		name = "Gullix"
	}
	if _, err := desktopinit.Create(dataDir, name); err != nil {
		return false, fmt.Errorf("初始化核心身份失败: %w", err)
	}
	return true, nil
}
