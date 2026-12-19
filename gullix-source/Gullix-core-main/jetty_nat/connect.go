package JettyNat

import (
	"context"
	"errors"
	"fmt"
	"net"
	"strconv"
	"strings"
	"time"
)

var (
	ErrTargetNotFound = errors.New("未找到目标")
	ErrPeerNetwork    = errors.New("网络连接失败")
	// ErrNoLighthouse marks a transient startup/discovery condition where no
	// authenticated discovery peer is connected yet.
	ErrNoLighthouse = errors.New("本机没有可用的灯塔")
)

// connectTarget 分派已验证的连接目标，公钥发现失败时尝试自动中继。
func connectTarget(ctx context.Context, target string, direct func(context.Context, net.Addr) error, discover, relay func(context.Context, string) error) error {
	if ctx == nil {
		return errors.New("连接 context 不能为空")
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	if target == "" || strings.TrimSpace(target) != target {
		return errors.New("请输入地址或 64 位十六进制公钥")
	}
	if isAutoConnPubKey(target) {
		err := discover(ctx, target)
		if err == nil {
			return nil
		}
		if peerDenied(err) {
			return err
		}
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if relayErr := relay(ctx, target); relayErr != nil {
			if peerDenied(relayErr) {
				return relayErr
			}
			return fmt.Errorf("公钥连接与自动中继均失败: %w", errors.Join(err, relayErr))
		}
		return nil
	}
	if err := validateAutoConnAddr(target); err != nil {
		return fmt.Errorf("目标必须是 host:port、[IPv6]:port 或 64 位十六进制公钥: %w", err)
	}
	host, port, _ := net.SplitHostPort(target)
	var ip net.IP
	zone := ""
	if idx := strings.LastIndex(host, "%"); idx >= 0 {
		zone = host[idx+1:]
		host = host[:idx]
	}
	ip = net.ParseIP(host)
	if ip == nil {
		addrs, err := net.DefaultResolver.LookupIPAddr(ctx, host)
		if err != nil {
			var dnsErr *net.DNSError
			if errors.As(err, &dnsErr) && dnsErr.IsNotFound {
				return fmt.Errorf("%w：域名 %s 无法解析为 IP 地址", ErrTargetNotFound, host)
			}
			return fmt.Errorf("%w：解析目标域名失败：%w", ErrPeerNetwork, err)
		}
		if len(addrs) == 0 {
			return fmt.Errorf("%w：域名 %s 未返回 IP 地址", ErrTargetNotFound, host)
		}
		ip, zone = addrs[0].IP, addrs[0].Zone
	}
	number, _ := strconv.Atoi(port)
	return direct(ctx, &net.UDPAddr{IP: ip, Port: number, Zone: zone})
}

// Connect 是交互式连接的统一入口。地址直连；公钥先发现直连，失败后自动选中继。
// 成功的节点使用管理器生命周期，不随本次请求结束而断开。
func (m *NatInfoManager) Connect(ctx context.Context, target string) error {
	if m == nil || m.Ctx == nil || m.Config == nil {
		return errors.New("连接管理器未初始化")
	}
	if ctx == nil {
		return errors.New("连接 context 不能为空")
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	stop := context.AfterFunc(m.Ctx, cancel)
	defer stop()
	if m.Ctx.Err() != nil {
		return m.Ctx.Err()
	}
	if isAutoConnPubKey(target) {
		target = strings.ToLower(target)
		if m.Config.PeerBlocked(target) {
			return fmt.Errorf("%w: 目标设备已被屏蔽", ErrPeerDenied)
		}
		if target == m.Config.Key.PublicKey {
			return errors.New("不能连接自己")
		}
		if peer, ok := m.GetInfoByPubKey(target); ok && m.currentOnlinePeer(peer) {
			return nil
		}
	}
	return connectTarget(ctx, target, func(ctx context.Context, addr net.Addr) error {
		_, err := m.connectRelayIncoming(ctx, addr)
		return err
	}, func(ctx context.Context, key string) error {
		return m.toPubKeyConnect(ctx, key, true)
	}, func(ctx context.Context, key string) error {
		return m.autoRelayConnect(ctx, key, probeRelay, m.connectAutoRelay)
	})
}

// Address mode dials the specified endpoint first and pins the intended identity.
// Never relay to an IP alone: relay and discovery require an authenticated key.
func (m *NatInfoManager) ConnectAddressWithFallback(ctx context.Context, address, key string) error {
	if m == nil || m.Ctx == nil || m.Config == nil || ctx == nil {
		return errors.New("连接管理器未初始化或缺少 context")
	}
	ctx, cancelConnection := context.WithCancel(ctx)
	defer cancelConnection()
	stop := context.AfterFunc(m.Ctx, cancelConnection)
	defer stop()
	if err := m.Ctx.Err(); err != nil {
		return err
	}
	if !isAutoConnPubKey(key) || key == m.Config.Key.PublicKey || !m.Config.IsKeyAllowed(key) || m.Config.IsDiscoveryPeer(key) || isAutoConnPubKey(address) {
		return errors.New("地址连接需要已授权的目标设备公钥")
	}
	if m.Config.PeerBlocked(key) {
		return fmt.Errorf("%w: 目标设备已被屏蔽", ErrPeerDenied)
	}
	if err := validateAutoConnAddr(address); err != nil {
		return err
	}
	err := connectTarget(ctx, address, func(ctx context.Context, addr net.Addr) error {
		for _, peer := range m.GetAllConnections() {
			if !m.currentOnlinePeer(peer) {
				continue
			}
			peer.mu.Lock()
			known, _ := peer.Addr.(*net.UDPAddr)
			existingKey, relayed := peer.PublicKey, peer.isRelay
			peer.mu.Unlock()
			if relayed || !sameEndpoint(known, addr.(*net.UDPAddr)) {
				continue
			}
			if existingKey == key {
				return nil
			}
			// Redialing a known wrong peer would replace its live session remotely.
			return errors.New("地址属于另一台已连接的设备")
		}
		_, err := m.dialPeerWithApproval(ctx, addr, nil, key, 6*time.Second, true)
		return err
	}, nil, nil)
	if err == nil || peerDenied(err) {
		return err
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	fallbackErr := m.Connect(ctx, key)
	if fallbackErr == nil || peerDenied(fallbackErr) {
		return fallbackErr
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	return fmt.Errorf("地址直连失败：%w；公钥连接失败：%w", err, fallbackErr)
}
