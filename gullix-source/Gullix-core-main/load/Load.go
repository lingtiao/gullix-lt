package load

import (
	"context"
	"core/account"
	"core/engine"
	JettyNat "core/jetty_nat"
	"core/telemetry"
	"core/tun"
	"fmt"
	"runtime"
	"sync"
)

type StartupStage string

const (
	StartupConfig           StartupStage = "config"
	StartupNetwork          StartupStage = "network"
	StartupControlInterface StartupStage = "control-interface"
)

type StartupError struct {
	Stage StartupStage
	err   error
}

func (e *StartupError) Error() string { return e.err.Error() }

func (e *StartupError) Unwrap() error { return e.err }

func Load(ctx context.Context, cancel context.CancelFunc) (wge *sync.WaitGroup, err error) {
	appCfg, err := JettyNat.LoadConfig(JettyNat.ConfigPath)
	if err != nil {
		return nil, &StartupError{StartupConfig, fmt.Errorf("加载配置文件失败: %w", err)}
	}

	// A macOS helper is authorized for one running core. Wait for consent
	// before re-enabling TUN after a restart of an unprivileged core.
	if runtime.GOOS == "darwin" && !tun.Ready() {
		appCfg.Tun.On = false
	}
	m, err := JettyNat.CreatManager(appCfg)
	if err != nil {
		return nil, &StartupError{StartupNetwork, fmt.Errorf("网络引擎启动失败: %w", err)}
	}

	var wg sync.WaitGroup
	engine.SetPassKey(appCfg.Key.PassKey)
	engine.SetShutdown(cancel)
	engine.InitEngine(m)
	if err := engine.StartGRPCServer(ctx, &wg, m, appCfg.Common.CoreGRPCAddr, "./config/control-cert.pem"); err != nil {
		m.Cancel()
		m.CloseQUICTransport()
		JettyNat.SetManager(nil)
		return nil, &StartupError{StartupControlInterface, fmt.Errorf("核心控制接口启动失败: %w", err)}
	}

	wg.Add(2)
	go func() {
		defer wg.Done()
		appCfg.RefreshAccountPeers(ctx, ".")
	}()
	go func() {
		defer wg.Done()
		account.RunConnectionReports(ctx, ".", func() telemetry.Snapshot { return m.ConnectionSnapshot() })
	}()
	return &wg, nil
}
