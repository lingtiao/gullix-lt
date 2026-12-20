/*
   Copyright (C) 2026  X140J

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU Affero General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU Affero General Public License for more details.

   You should have received a copy of the GNU Affero General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

package JettyNat

import (
	"context"
	"core/jetty_grpc"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"sort"
	"sync"
	"time"
	"uuid"

	"core/logger"

	"github.com/quic-go/quic-go"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

var (
	NatInfoMgr *NatInfoManager
	managerMu  sync.RWMutex
)

// SetManager 与 GetManager 统一保护全局管理器的读写，
// 避免信号处理协程与启动流程并发访问 NatInfoMgr 造成数据竞争。
func SetManager(m *NatInfoManager) {
	managerMu.Lock()
	NatInfoMgr = m
	managerMu.Unlock()
}

func GetManager() *NatInfoManager {
	managerMu.RLock()
	defer managerMu.RUnlock()
	return NatInfoMgr
}

// CloseQUICTransport closes the QUIC endpoint and its owned UDP socket
// synchronously so failed startup paths release the listen port before returning.
func (m *NatInfoManager) CloseQUICTransport() {
	if m == nil || m.QUICTransport == nil {
		return
	}
	transport := m.QUICTransport
	_ = transport.Close()
	if transport.Conn != nil {
		_ = transport.Conn.Close()
	}
}

func CreatManager(config *AppConfig) (*NatInfoManager, error) {
	if err := config.Validate(); err != nil {
		return nil, err
	}
	var m = &NatInfoManager{
		Config:        config,
		jetty:         make(map[string]*Info),
		ForwardServer: make(map[string]*ForwardServer),
		TunIPPool:     []*IPPool{},
	}
	routes, err := newRouteManager(m)
	if err != nil {
		return nil, err
	}
	m.routes = routes
	previous := GetManager()
	SetManager(m)
	err = m.init()
	if err != nil {
		if m.Cancel != nil {
			m.Cancel()
		}
		m.CloseQUICTransport()
		SetManager(previous)
		return nil, err
	}
	m.attachAccountAutoConnect(config)

	return m, nil
}

type NatInfoManager struct {
	registry          *lighthouseRegistry
	relayController   *managedRelayController
	peerPolicyMu      sync.Mutex
	relayMu           sync.Mutex
	relaySessions     map[*relayForward]relaySession
	relayIngress      map[string]*relayPath
	networkMu         sync.RWMutex
	networkDiagnostic NetworkDiagnostic
	ipv6Peers         map[string]*Info
	QUICTransport     *quic.Transport
	Config            *AppConfig
	routes            *RouteManager

	jetty map[string]*Info

	ForwardServer map[string]*ForwardServer
	TunIPPool     []*IPPool
	OccupiedIP    []*net.IPNet
	CurrentSpeed  CurrentSpeed

	Cancel context.CancelFunc
	Ctx    context.Context

	mu                     sync.Mutex
	tunMu                  sync.Mutex
	selectedDiscovery      string
	accountAutoConnectOnce sync.Once
	accountAutoConnect     *accountAutoConnector
}

func (m *NatInfoManager) GetByName(name string) (*Info, bool) {
	// The desktop passes immutable public keys. Keep display-name lookup for older clients.
	m.mu.Lock()
	if peer, ok := m.jetty[name]; ok {
		backup := m.ipv6Peers[name]
		m.mu.Unlock()
		if !m.currentOnlinePeer(peer) && m.currentOnlinePeer(backup) {
			return backup, true
		}
		return peer, true
	}
	if peer := m.ipv6Peers[name]; peer != nil {
		m.mu.Unlock()
		return peer, true
	}
	list := make([]*Info, 0, len(m.jetty))
	for _, v := range m.jetty {
		list = append(list, v)
	}
	m.mu.Unlock()

	// 在锁外通过 GetName 读取（Name 由 info.mu 保护），避免 m.mu 与 info.mu 嵌套
	for _, v := range list {
		if v.GetName() == name {
			return v, true
		}
	}

	return nil, false
}

func (m *NatInfoManager) DirectConnect(addr net.Addr) error {
	conn, err := DirectConnect(m.Ctx, addr)
	if err != nil {
		logger.Sugar.Warnf("连接 %s 失败: %s", addr.String(), err)
		return err
	}

	_, err = m.Register(conn, 1, nil)
	if err != nil {
		logger.Sugar.Error(err)
		return err
	}

	return nil
}

func (m *NatInfoManager) JettyConnect(from string, to string) error {
	fromInfo, ok := m.GetByName(from)
	if !ok {
		return fmt.Errorf("未找到接应对象")
	}
	_, ok = m.GetByName(to)
	if ok {
		return fmt.Errorf("已连接同名对象")
	}
	if to == m.Config.Common.Name {
		return fmt.Errorf("不能为自己")
	}

	conn, err := JettyConnect(context.Background(), fromInfo, to)
	if err != nil {
		return err
	}

	_, err = m.Register(conn, 2, fromInfo)
	if err != nil {
		return err
	}

	return nil
}

func (m *NatInfoManager) GetAllConnectionsAddr() []string {
	var Addrs []string
	m.mu.Lock()
	for a, _ := range m.jetty {
		Addrs = append(Addrs, a)
	}
	m.mu.Unlock()
	return Addrs
}

func (m *NatInfoManager) CloseAllForwards() {
	list := m.GetAllOnForWardServers()
	for k := range list {
		list[k].Stop()
	}
}

func DirectConnect(ctx context.Context, targetAddr net.Addr) (*quic.Conn, error) {
	pc := NatInfoMgr.QUICTransport

	conn, err := pc.Dial(
		ctx,
		targetAddr,
		NatInfoMgr.Config.TlsConfig,
		NatInfoMgr.Config.QuicConfig,
	)
	if err != nil {
		logger.Sugar.Warnf("连接 %s 失败: %s", targetAddr, err)
		return nil, err
	}

	return conn, nil
}

func (m *NatInfoManager) GetAllConnections() []*Info {
	var JettyInfos []*Info

	m.mu.Lock()
	for _, info := range m.jetty {
		JettyInfos = append(JettyInfos, info)
	}
	m.mu.Unlock()

	return JettyInfos
}

func (m *NatInfoManager) GetAllConnectionsOrderByName() []*Info {

	m.mu.Lock()
	JettyInfos := make([]*Info, 0, len(m.jetty))
	for _, info := range m.jetty {
		JettyInfos = append(JettyInfos, info)
	}
	m.mu.Unlock()

	visible := make(map[string]bool, len(JettyInfos))
	for _, info := range JettyInfos {
		if info.GetStatus() == "Online" {
			visible[info.GetPubKey()] = true
		}
	}
	for _, peer := range m.ipv6DiscoveryPeers() {
		if !visible[peer.GetPubKey()] && m.currentOnlinePeer(peer) {
			JettyInfos = append(JettyInfos, peer)
		}
	}
	sort.Slice(JettyInfos, func(i, j int) bool {
		return JettyInfos[i].GetName() < JettyInfos[j].GetName()
	})

	return JettyInfos
}

func (m *NatInfoManager) GetAllOnlineConnectionsOrderByName() []*Info {
	m.mu.Lock()
	all := make([]*Info, 0, len(m.jetty))
	for _, info := range m.jetty {
		all = append(all, info)
	}
	m.mu.Unlock()

	// Status 由 info.mu 保护，不能持 m.mu 读取，否则与心跳协程竞争
	JettyInfos := make([]*Info, 0, len(all))
	for _, info := range all {
		if info.GetStatus() == "Online" {
			JettyInfos = append(JettyInfos, info)
		}
	}

	sort.Slice(JettyInfos, func(i, j int) bool {
		return JettyInfos[i].GetName() < JettyInfos[j].GetName()
	})
	return JettyInfos
}

func (m *NatInfoManager) SetInfo(pubkey string, info *Info) {
	m.mu.Lock()
	old, ok := m.jetty[pubkey]
	m.jetty[pubkey] = info
	m.mu.Unlock()

	if ok {
		_ = old.Close()
	}
}

func (m *NatInfoManager) CloseAllConnection() {
	infos := m.GetAllConnections()
	infos = append(infos, m.ipv6DiscoveryPeers()...)
	for _, v := range infos {
		err := v.Close()
		if err != nil {
			logger.Sugar.Warnf("CloseErr: %s", err)
		}
	}
	return
}

func (m *NatInfoManager) CloseByName(name string) {
	info, ok := m.GetByName(name)
	if ok {
		err := info.Close()
		if err != nil {
			logger.Sugar.Warnf("CloseErr: %s", err)
		}
	}
}

func (m *NatInfoManager) Register(conn *quic.Conn, mod int, master *Info) (*Info, error) {
	return m.register(conn, mod, master, nil, "", false)
}

func (m *NatInfoManager) register(conn *quic.Conn, mod int, master *Info, path *relayPath, expected string, locallyRequested bool) (info *Info, err error) {
	ctx, cancel := context.WithCancel(m.Ctx)
	defer func() {
		if err != nil {
			defer cancel()
			if conn != nil && peerDenied(context.Cause(conn.Context())) && !errors.Is(err, ErrPeerDenied) {
				err = fmt.Errorf("%w: 对方拒绝了接入请求", ErrPeerDenied)
			}
			if peerDenied(err) {
				logger.Sugar.Infow("接入未获批准", "reason", err)
			} else {
				logger.Sugar.Errorw("节点接入失败", "error", err)
			}

			if info != nil {
				info.mu.Lock()
				info.Status = "Offline"
				info.mu.Unlock()
			}

			if conn != nil {
				code := quic.ApplicationErrorCode(400)
				if peerDenied(err) {
					code = 403
				}
				err := conn.CloseWithError(code, err.Error())
				if err != nil {
					logger.Sugar.Warnf("CloseErr: %s", err)
					return
				}
			}
			return
		}
	}()

	context.AfterFunc(conn.Context(), cancel)
	remoteAddr := conn.RemoteAddr()
	if path == nil && mod == 0 {
		m.relayMu.Lock()
		path = m.relayIngress[relayAddressKey(remoteAddr)]
		m.relayMu.Unlock()
	}
	remoteID := remoteAddr.String()

	info = &Info{
		Name:        remoteID,
		Addr:        remoteAddr,
		master:      master,
		Mod:         mod,
		Status:      "Handshaking",
		connectTime: time.Now(),
		quic: QuicConnection{
			Conn:       conn,
			DataStream: make(map[uint64]*quic.Stream),
			WaitStream: make(map[uint64]chan *quic.Stream),
		},

		ctx:           ctx,
		cancel:        cancel,
		authenticated: make(chan struct{}),
		authorized:    make(chan struct{}),
	}

	ch := make(chan error, 1)
	err = info.startControlStream(ch)
	if err != nil {
		logger.Sugar.Error("StartControlStream failed:", err)
		return info, err
	}

	select {
	case err := <-ch:
		if err != nil {
			m.mu.Lock()
			info.Status = "Offline"
			m.mu.Unlock()
			return info, err
		}
	case <-ctx.Done():
		return info, ctx.Err()
	case <-time.After(15 * time.Second):
		m.mu.Lock()
		info.Status = "Offline"
		m.mu.Unlock()
		err = fmt.Errorf("StartControlStream failed: %s", "Timeout")
		return info, err
	}

	if path != nil {
		if path.forward.context().Err() != nil || !isAutoConnPubKey(path.peer) {
			return info, errors.New("中继身份无效或会话已关闭")
		}
		expected = path.peer
		locallyRequested = path.ready != nil
	}
	if err := info.verifyRemoteIdentity(m.Config, expected, locallyRequested); err != nil {
		return info, err
	}
	close(info.authenticated)
	if err := info.awaitRemoteApproval(); err != nil {
		return info, err
	}
	m.peerPolicyMu.Lock()
	if err := ctx.Err(); err != nil {
		m.peerPolicyMu.Unlock()
		return info, err
	}
	if m.Config.PeerBlocked(info.PublicKey) {
		m.peerPolicyMu.Unlock()
		return info, ErrPeerDenied
	}
	if path != nil {
		info.isRelay, info.relayPubKey = true, path.via
		stop := context.AfterFunc(path.forward.context(), func() { _ = conn.CloseWithError(0, "relay closed") })
		context.AfterFunc(conn.Context(), func() {
			if stop() {
				path.forward.Stop()
				path.forward.Target.stopRemoteForward(path.forward.UUID)
			}
		})
	}
	if key := info.GetPubKey(); m.Config.federationPeer(key) {
		prior, _ := m.GetInfoByPubKey(key)
		preferred := 0
		if m.Config.Key.PublicKey < key {
			preferred = 1
		}
		if m.currentOnlinePeer(prior) && (prior.Mod == preferred || info.Mod != preferred) {
			m.peerPolicyMu.Unlock()
			return info, errors.New("灯塔成员已有连接")
		}
	}
	info.SetStatus("Online")
	if m.isIPv6Discovery(info) {
		m.setIPv6Peer(info)
	} else {
		m.SetInfo(info.PublicKey, info)
	}
	close(info.authorized)
	m.peerPolicyMu.Unlock()
	if path != nil && path.ready != nil {
		select {
		case path.ready <- info:
		default:
		}
	}

	logger.Sugar.Infof("设备连接已建立 | 名称=%q | 公钥=%s | 中继=%s", info.Name, info.PublicKey, info.relayPubKey)
	go info.watchConn(conn)
	SendNewConnectCh(info)
	m.triggerAccountAutoConnectOnConnect(info.PublicKey)

	if !m.Config.IsDiscoveryPeer(info.PublicKey) {
		his := ExtractToHistory(info)
		his.Status = "Online" // Record the successful handshake even if the peer immediately disconnects.
		go func() {
			if err := his.SaveHistoryToTmpJSON(); err != nil {
				logger.Sugar.Error(err)
			}
		}()
	}

	go info.tryAutoTun()

	return info, nil
}

func (m *NatInfoManager) GetInfoByPubKey(pubKey string) (*Info, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	info, ok := m.jetty[pubKey]
	return info, ok
}

// Prefer the locally measured, authenticated discovery service. Other connected
// candidates remain fallbacks so different network paths do not split discovery.
func (m *NatInfoManager) ToPubKeyConnect(pubKey string) error {
	return m.toPubKeyConnect(m.Ctx, pubKey, false)
}
func (m *NatInfoManager) toPubKeyConnect(parent context.Context, pubKey string, discoveryOnly bool) error {
	if !isAutoConnPubKey(pubKey) || pubKey == m.Config.Key.PublicKey {
		return errors.New("目标公钥无效或属于本机")
	}
	if m.Config.PeerBlocked(pubKey) {
		return fmt.Errorf("%w: 目标设备已被屏蔽", ErrPeerDenied)
	}
	preferIPv6 := m.Config.PreferIPv6() && len(m.ipv6DiscoveryPeers()) > 0
	var cached string
	if info, ok := m.GetByName(pubKey); ok && info.GetPubKey() == pubKey {
		if m.currentOnlinePeer(info) {
			return errors.New("目标已经连接")
		}
		if !info.IsRelay() && info.Addr != nil {
			cached = info.Addr.String()
		}
	}
	seen := map[string]bool{}
	var denial, dialFailure error
	try := func(ep netip.AddrPort, timeout time.Duration) bool {
		if seen[ep.String()] || denial != nil {
			return false
		}
		seen[ep.String()] = true
		_, err := m.dialPeerWithApproval(parent, net.UDPAddrFromAddrPort(ep), nil, pubKey, timeout, discoveryOnly)
		if peerDenied(err) {
			denial = err
		}
		if err != nil {
			dialFailure = err
		}
		return err == nil
	}
	// An old IPv6 address does not prove the peer still opts in.
	if ep, ok := discoveryEndpoint(cached); ok && ep.Addr().Is4() && !preferIPv6 && try(ep, 3*time.Second) {
		return nil
	}
	type candidate struct {
		peer     *Info
		priority time.Duration
	}
	candidates := []candidate{}
	for _, peer := range append(m.GetAllConnections(), m.ipv6DiscoveryPeers()...) {
		if !m.currentOnlinePeer(peer) || peer.IsRelay() {
			continue
		}
		isDiscovery := m.Config.IsDiscoveryPeer(peer.GetPubKey())
		if discoveryOnly && !isDiscovery {
			continue
		}
		priority := time.Hour
		if isDiscovery {
			peer.mu.Lock()
			rtt := peer.discoveryHealth.score()
			peer.mu.Unlock()
			if rtt > 0 {
				priority = rtt
			}
		}
		candidates = append(candidates, candidate{peer, priority})
	}
	sort.SliceStable(candidates, func(i, j int) bool { return candidates[i].priority < candidates[j].priority })
	// Keep a healthy incumbent unless another service is consistently 20% better.
	m.mu.Lock()
	selected := m.selectedDiscovery
	m.mu.Unlock()
	if len(candidates) > 0 {
		for i, c := range candidates {
			if c.peer.GetPubKey() != selected || !m.Config.IsDiscoveryPeer(selected) {
				continue
			}
			best := candidates[0]
			best.peer.mu.Lock()
			stable := best.peer.discoveryHealth.successes >= 2
			best.peer.mu.Unlock()
			c.peer.mu.Lock()
			healthy := c.peer.discoveryHealth.failures == 0
			c.peer.mu.Unlock()
			if healthy && (!stable || best.priority >= c.priority*4/5) {
				candidates[0], candidates[i] = candidates[i], candidates[0]
			}
			break
		}
		m.mu.Lock()
		m.selectedDiscovery = candidates[0].peer.GetPubKey()
		m.mu.Unlock()
	}

	if denial != nil {
		return denial
	}
	id, _ := uuid.New().MarshalText()
	ctx, cancel := context.WithTimeout(parent, pubKProbe.probeTTL)
	defer cancel()
	type discoveryResult struct {
		address string
		err     error
	}
	results := make(chan discoveryResult, len(candidates))
	request := &jetty_grpc.JettyPubConnectRequest{UUID: id, FormPubkey: m.Config.Key.PublicKey, ToPubKey: pubKey, Time: time.Now().String()}
	go func() {
		var wg sync.WaitGroup
		for index, target := range candidates {
			wg.Go(func() {
				delay := time.Duration(min(index, 4)) * 250 * time.Millisecond
				timer := time.NewTimer(delay)
				defer timer.Stop()
				select {
				case <-timer.C:
				case <-ctx.Done():
					return
				}
				response, err := target.peer.grpcClient.JettyPubConnect(ctx, request)
				results <- discoveryResult{response.GetAddr(), err}
			})
		}
		wg.Wait()
		close(results)
	}()
	var ipv4Fallback []netip.AddrPort
	var queryFailure error
	missing := 0
	for result := range results {
		if result.err != nil {
			if discoveryTargetMissing(result.err) {
				missing++
			} else if queryFailure == nil {
				queryFailure = result.err
			}
			continue
		}
		ep, ok := discoveryEndpoint(result.address)
		if !ok {
			queryFailure = fmt.Errorf("%w：灯塔返回了无效的目标地址", ErrPeerNetwork)
			continue
		}
		if preferIPv6 && ep.Addr().Is4() {
			ipv4Fallback = append(ipv4Fallback, ep)
			continue
		}
		if try(ep, 4*time.Second) {
			return nil
		}
		if denial != nil {
			return denial
		}
	}
	if ep, ok := discoveryEndpoint(cached); ok && preferIPv6 && ep.Addr().Is4() {
		ipv4Fallback = append(ipv4Fallback, ep)
	}
	for _, ep := range ipv4Fallback {
		if try(ep, 4*time.Second) {
			return nil
		}
	}
	if denial != nil {
		return denial
	}
	if err := parent.Err(); err != nil {
		return err
	}
	if dialFailure != nil {
		return fmt.Errorf("尝试连接目标地址失败：%w", dialFailure)
	}
	if len(candidates) == 0 {
		return fmt.Errorf("%w：%w，无法查找目标设备", ErrPeerNetwork, ErrNoLighthouse)
	}
	if missing == len(candidates) {
		return fmt.Errorf("%w：已查询的灯塔中没有该设备，可能是公钥有误或设备未上线", ErrTargetNotFound)
	}
	if queryFailure != nil {
		message := status.Convert(queryFailure).Message()
		switch status.Code(queryFailure) {
		case codes.Unavailable, codes.DeadlineExceeded, codes.Canceled:
			return fmt.Errorf("%w：灯塔查询失败：%s", ErrPeerNetwork, message)
		default:
			return fmt.Errorf("灯塔查询失败：%w", queryFailure)
		}
	}
	return fmt.Errorf("%w：灯塔查询超时，无法确认目标是否在线", ErrPeerNetwork)
}

func (m *NatInfoManager) AddIPPool(pool *IPPool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.TunIPPool = append(m.TunIPPool, pool)
}

func (m *NatInfoManager) AddOccupiedIP(ctx context.Context, ipNet *net.IPNet) {
	m.mu.Lock()
	m.OccupiedIP = append(m.OccupiedIP, ipNet)
	m.mu.Unlock()

	go func() {
		<-ctx.Done()
		m.RemoveOccupiedIP(ipNet)
	}()
}

func (m *NatInfoManager) RemoveOccupiedIP(ipNet *net.IPNet) bool {
	if ipNet == nil {
		return false
	}

	target := ipNet.String()

	m.mu.Lock()
	defer m.mu.Unlock()

	for i, current := range m.OccupiedIP {
		if current == nil || current.String() != target {
			continue
		}

		copy(m.OccupiedIP[i:], m.OccupiedIP[i+1:])
		m.OccupiedIP[len(m.OccupiedIP)-1] = nil
		m.OccupiedIP = m.OccupiedIP[:len(m.OccupiedIP)-1]
		return true
	}

	return false
}

func (m *NatInfoManager) GetOccupiedIP() []*net.IPNet {
	m.mu.Lock()
	defer m.mu.Unlock()
	return append([]*net.IPNet(nil), m.OccupiedIP...)
}
