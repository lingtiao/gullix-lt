package JettyNat

import (
	"context"
	"core/jetty_grpc"
	"core/logger"
	"core/tun"
	"fmt"
	"time"
)

func (a *AppConfig) TunEnabled() bool { a.mu.RLock(); defer a.mu.RUnlock(); return a.Tun.On }
func (a *AppConfig) tunReady() bool   { return a.TunEnabled() && tun.Ready() }

func registerTunHost(ip, name string) error {
	if !tun.HostAliases {
		return nil
	}
	_ = tun.RemoveHost(name)
	if err := tun.AddHost(ip, name); err != nil {
		return err
	}
	SendNewCoreMsgCh(CoreMsg{Level: 0, Msg: fmt.Sprintf("已添加解析 %s -> %s", name, ip)})
	return nil
}

func (m *NatInfoManager) ApplyTunEnabled(on bool) {
	m.Config.mu.Lock()
	m.Config.Tun.On = on
	m.Config.mu.Unlock()
	if !on {
		// Serialize against allocations already in flight before returning.
		m.tunMu.Lock()
		for _, peer := range m.GetAllConnections() {
			peer.StopTun()
		}
		m.tunMu.Unlock()
		if m.routes != nil {
			m.routes.Shutdown()
		}
	} else {
		for _, peer := range m.GetAllConnections() {
			go peer.tryAutoTun()
		}
	}
}

// Only one side initiates, so two enabled peers cannot allocate competing subnets.
func (info *Info) tryAutoTun() {
	m := NatInfoMgr
	if m == nil || !m.Config.tunReady() || m.Config.Lighthouse.Serve || m.Config.IsDiscoveryPeer(info.GetPubKey()) || m.Config.Key.PublicKey >= info.GetPubKey() || info.GetStatus() != "Online" {
		return
	}
	info.mu.Lock()
	now := time.Now()
	if (info.tun != nil && info.tun.ctx.Err() == nil) || now.Sub(info.lastTunAttempt) < 10*time.Second {
		info.mu.Unlock()
		return
	}
	info.lastTunAttempt = now
	info.mu.Unlock()
	if err := info.StartTunMode(); err != nil {
		logger.Sugar.Warnf("自动组网尚未建立: %s", err)
	}
}
func (info *Info) StopTun() {
	info.mu.Lock()
	t := info.tun
	info.tun = nil
	info.mu.Unlock()
	if t != nil {
		t.Close()
		if m := GetManager(); m != nil && m.routes != nil {
			m.routes.OnPeerTunClosed(info)
		}
	}
}
func (info *Info) tunHostName() string {
	// Display names may contain #, spaces or Unicode. They are never hosts syntax.
	key := info.GetPubKey()
	if len(key) > 32 {
		key = key[:32]
	}
	return "gx-" + key + ".gullix"
}
func (info *Info) withTunProbe() (context.Context, context.CancelFunc, error) {
	if !NatInfoMgr.Config.tunReady() {
		return nil, nil, fmt.Errorf("请先在设置中开启 TUN 模式组网；双方均需开启")
	}
	if NatInfoMgr.Config.Lighthouse.Serve || NatInfoMgr.Config.IsDiscoveryPeer(info.GetPubKey()) {
		return nil, nil, fmt.Errorf("灯塔不参与设备组网")
	}
	ctx, cancel := context.WithTimeout(info.ctx, 5*time.Second)
	resp, err := info.grpcClient.DoTunMode(ctx, &jetty_grpc.BaseRespown{Success: true})
	if err != nil {
		cancel()
		return nil, nil, err
	}
	if resp == nil || !resp.Success {
		cancel()
		return nil, nil, fmt.Errorf("对方尚未允许 TUN 组网或未就绪；请让对方在设置中开启 TUN 模式组网")
	}
	return ctx, cancel, nil
}
