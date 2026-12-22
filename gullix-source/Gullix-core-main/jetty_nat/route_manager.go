package JettyNat

import (
	"encoding/json"
	"errors"
	"fmt"
	"sort"
	"strings"
	"sync"
	"time"

	"core/logger"
	"core/tun"
)

const (
	RouteMsgAdvertise     = "AdvertiseRoutes"
	RouteMsgRequest       = "RequestRoutes"
	RouteAdvertiseVersion = 1
	MaxAdvertisedLANs     = 8
)

// RouteAdvertisement is exchanged inside the authenticated peer control stream.
// Old peers reject the unknown message type without affecting their connection.
type RouteAdvertisement struct {
	Version    int      `json:"version"`
	GatewayIP  string   `json:"gateway_ip,omitempty"` // sender's local TUN IP for this peer
	SharedLANs []string `json:"shared_lans"`
}

// PeerRouteState is the per-peer advertised LAN route status exposed to UIs.
type PeerRouteState struct {
	Network    string `json:"network"`
	Authorized bool   `json:"authorized"`
	Installed  bool   `json:"installed"`
	State      string `json:"state"`
	Detail     string `json:"detail,omitempty"`
}

// RouteStatusEntry is the aggregate route status entry for settings/status UIs.
type RouteStatusEntry struct {
	PublicKey  string `json:"public_key"`
	PeerName   string `json:"peer_name"`
	Network    string `json:"network"`
	GatewayIP  string `json:"gateway_ip"`
	Interface  string `json:"interface"`
	Authorized bool   `json:"authorized"`
	Installed  bool   `json:"installed"`
	State      string `json:"state"`
	Detail     string `json:"detail,omitempty"`
	UpdatedAt  string `json:"updated_at"`
}

type peerTunSnapshot struct {
	Active    bool
	LocalIP   string
	RemoteIP  string
	Interface string
	CIDR      string
}

type peerRouteRecord struct {
	publicKey  string
	peerName   string
	gatewayIP  string
	iface      string
	advertised []string
	entries    []PeerRouteState
	updatedAt  time.Time
	info       *Info
}

type ownedRoute struct {
	peerKey string
	route   tun.ManagedRoute
}

type routeOps interface {
	ListInterfaceNetworks() ([]string, error)
	ListRouteNetworks() ([]string, error)
	AddRoute(route tun.ManagedRoute) error
	DeleteRoute(route tun.ManagedRoute) error
}

type defaultRouteOps struct{}

func (defaultRouteOps) ListInterfaceNetworks() ([]string, error) {
	return tun.ListInterfaceNetworks()
}
func (defaultRouteOps) ListRouteNetworks() ([]string, error) {
	return tun.ListRouteNetworks()
}
func (defaultRouteOps) AddRoute(route tun.ManagedRoute) error {
	return tun.AddPeerRoute(route)
}
func (defaultRouteOps) DeleteRoute(route tun.ManagedRoute) error {
	return tun.DeletePeerRoute(route)
}

// RouteManager owns gateway shared-LAN settings and all automatically installed
// peer LAN routes. Owned routes are tracked by CIDR and only those routes are
// ever removed from the OS.
type RouteManager struct {
	mu         sync.Mutex
	manager    *NatInfoManager
	settings   RouteSettings
	peers      map[string]*peerRouteRecord
	owned      map[string]ownedRoute
	advertised map[string]bool
	ops        routeOps
	now        func() time.Time
}

func newRouteManager(manager *NatInfoManager) (*RouteManager, error) {
	settings, err := LoadRouteSettings(GatewaySettingsPath)
	if err != nil {
		return nil, err
	}
	return &RouteManager{
		manager:    manager,
		settings:   settings,
		peers:      make(map[string]*peerRouteRecord),
		owned:      make(map[string]ownedRoute),
		advertised: make(map[string]bool),
		ops:        defaultRouteOps{},
		now:        time.Now,
	}, nil
}

func (rm *RouteManager) timeNow() time.Time {
	if rm.now != nil {
		return rm.now()
	}
	return time.Now()
}

// GetSettings returns a copy of the current route settings.
func (rm *RouteManager) GetSettings() RouteSettings {
	if rm == nil {
		return DefaultRouteSettings()
	}
	rm.mu.Lock()
	defer rm.mu.Unlock()
	return RouteSettings{SharedLANs: append([]string(nil), rm.settings.SharedLANs...), AutoRoute: rm.settings.AutoRoute}
}

// GetRouteSettings returns the current settings, defaulting to AutoRoute=true.
func (m *NatInfoManager) GetRouteSettings() RouteSettings {
	if m == nil || m.routes == nil {
		return DefaultRouteSettings()
	}
	return m.routes.GetSettings()
}

// SetRouteSettings validates, persists and applies new gateway/client route
// settings, then re-reconciles local routes and broadcasts new advertisements.
func (m *NatInfoManager) SetRouteSettings(settings RouteSettings) error {
	if m == nil {
		return errors.New("核心未运行")
	}
	normalized, err := NormalizeRouteSettings(settings)
	if err != nil {
		return err
	}
	if m.routes == nil {
		return errors.New("路由管理器未初始化")
	}
	if err := SaveRouteSettings(GatewaySettingsPath, normalized); err != nil {
		return err
	}
	m.routes.applySettings(normalized)
	return nil
}

func (rm *RouteManager) applySettings(settings RouteSettings) {
	rm.mu.Lock()
	rm.settings = settings
	peers := make([]string, 0, len(rm.peers))
	for key := range rm.peers {
		peers = append(peers, key)
	}
	for _, key := range peers {
		ini := rm.tunSnapshotForPeerLocked(key)
		rm.reconcilePeerLocked(key, ini)
	}
	rm.mu.Unlock()
	// Broadcast shared LANs (or an empty withdrawal) to connected TUN peers.
	if rm.manager != nil {
		connections := rm.manager.GetAllConnections()
		for _, info := range connections {
			if info == nil {
				continue
			}
			snap := info.tunSnapshot()
			key := info.GetPubKey()
			rm.mu.Lock()
			wasAdvertised := rm.advertised[key]
			rm.mu.Unlock()
			if snap.Active || wasAdvertised {
				go rm.sendCurrentAdvertisement(info)
			}
		}
	}
}

func (info *Info) tunSnapshot() peerTunSnapshot {
	if info == nil {
		return peerTunSnapshot{}
	}
	info.mu.Lock()
	defer info.mu.Unlock()
	if info.tun == nil || info.tun.ctx == nil || info.tun.ctx.Err() != nil || info.tun.dev == nil || *info.tun.dev == nil {
		return peerTunSnapshot{}
	}
	return peerTunSnapshot{
		Active:    true,
		LocalIP:   info.tun.localAddr,
		RemoteIP:  info.tun.tunAddr,
		Interface: (*info.tun.dev).Name(),
		CIDR:      info.tun.CIDR,
	}
}

func (rm *RouteManager) tunSnapshotForPeerLocked(peerKey string) peerTunSnapshot {
	if rec := rm.peers[peerKey]; rec != nil && rec.info != nil {
		return rec.info.tunSnapshot()
	}
	if rm.manager == nil {
		return peerTunSnapshot{}
	}
	m := rm.manager
	if m.Config == nil {
		return peerTunSnapshot{}
	}
	info, ok := m.GetInfoByPubKey(peerKey)
	if !ok || info == nil {
		return peerTunSnapshot{}
	}
	return info.tunSnapshot()
}

// HandleAdvertisement processes a route advertisement received from an
// authenticated peer. It is called from MsgHandler on the control stream.
func (rm *RouteManager) HandleAdvertisement(info *Info, data []byte) error {
	if rm == nil || info == nil {
		return errors.New("无效的路由通告")
	}
	if !info.peerAuthorized() {
		return errors.New("身份认证尚未完成")
	}
	if info.GetStatus() != "Online" {
		return errors.New("对端不在线")
	}
	peerKey := info.GetPubKey()
	snap := info.tunSnapshot()
	m := rm.manager
	if m == nil || m.Config == nil {
		return errors.New("核心配置不可用")
	}
	if !m.Config.tunReady() {
		rm.clearPeerState(peerKey, true)
		return errors.New("本机 TUN 未开启，忽略路由通告")
	}
	if !m.Config.AllowsTunJoin(peerKey) || !m.Config.allowsPeerFeatures(peerKey) {
		rm.clearPeerState(peerKey, true)
		return errors.New("对端未获准使用 TUN 组网，忽略路由通告")
	}
	if !snap.Active {
		rm.clearPeerState(peerKey, true)
		return errors.New("对端 TUN 尚未建立，忽略路由通告")
	}
	var payload RouteAdvertisement
	if len(data) > 0 {
		if err := json.Unmarshal(data, &payload); err != nil {
			return errors.New("路由通告格式无效")
		}
	}
	if payload.GatewayIP != "" && strings.TrimSpace(payload.GatewayIP) != snap.RemoteIP {
		return fmt.Errorf("路由通告网关地址不匹配")
	}
	advertised := filterAdvertisedLANs(payload.SharedLANs)

	rm.mu.Lock()
	defer rm.mu.Unlock()
	if len(advertised) == 0 {
		rm.removePeerRecordLocked(peerKey, true)
		rm.reconcileAllPeersLocked()
		return nil
	}
	rec := &peerRouteRecord{
		publicKey:  peerKey,
		peerName:   info.GetName(),
		gatewayIP:  snap.RemoteIP,
		iface:      snap.Interface,
		advertised: advertised,
		updatedAt:  rm.timeNow(),
		info:       info,
	}
	rm.peers[peerKey] = rec
	rm.reconcilePeerLocked(peerKey, snap)
	return nil
}

// filterAdvertisedLANs leniently filters malicious/invalid advertisement
// entries: invalid, forbidden, overlapping or >max entries are ignored.
func filterAdvertisedLANs(raw []string) []string {
	if len(raw) == 0 {
		return nil
	}
	result := make([]string, 0, MaxAdvertisedLANs)
	for _, item := range raw {
		if len(result) >= MaxAdvertisedLANs {
			break
		}
		cidr, err := NormalizeLANRouteCIDR(item)
		if err != nil {
			continue
		}
		duplicate := false
		for _, existing := range result {
			if PrefixesOverlap(cidr, existing) {
				duplicate = true
				break
			}
		}
		if duplicate {
			continue
		}
		result = append(result, cidr)
	}
	return result
}

func (rm *RouteManager) clearPeerState(peerKey string, removeRoutes bool) {
	if rm == nil {
		return
	}
	rm.mu.Lock()
	defer rm.mu.Unlock()
	rm.removePeerRecordLocked(peerKey, removeRoutes)
}

func (rm *RouteManager) removePeerRecordLocked(peerKey string, removeRoutes bool) {
	if removeRoutes {
		rm.removeOwnedForPeerLocked(peerKey)
	}
	delete(rm.peers, peerKey)
}

func (rm *RouteManager) removeOwnedForPeerLocked(peerKey string) {
	for cidr, owned := range rm.owned {
		if owned.peerKey != peerKey {
			continue
		}
		if err := rm.ops.DeleteRoute(owned.route); err != nil {
			logger.Sugar.Warnf("清理对端路由 %s 失败: %v", cidr, err)
			continue
		}
		delete(rm.owned, cidr)
	}
}

func (rm *RouteManager) removeOwnedRouteLocked(cidr, peerKey string) bool {
	owned, ok := rm.owned[cidr]
	if !ok || (peerKey != "" && owned.peerKey != peerKey) {
		return false
	}
	if err := rm.ops.DeleteRoute(owned.route); err != nil {
		logger.Sugar.Warnf("清理对端路由 %s 失败: %v", cidr, err)
		return false
	}
	delete(rm.owned, cidr)
	return true
}

// reconcilePeerLocked recomputes one peer's route entries and installs/removes
// only routes owned by the manager. Caller must hold rm.mu.
func (rm *RouteManager) reconcilePeerLocked(peerKey string, snap peerTunSnapshot) {
	rec := rm.peers[peerKey]
	if rec == nil {
		rm.removePeerRecordLocked(peerKey, true)
		return
	}
	settings := rm.settings
	m := rm.manager
	var cfg *AppConfig
	if m != nil {
		cfg = m.Config
	}
	peerAuthorized := rec.info != nil && rec.info.peerAuthorized() && rec.info.GetStatus() == "Online"
	if rec.info == nil {
		peerAuthorized = true
	}
	// Remove owned routes for networks no longer advertised by this peer or no
	// longer eligible. Eligible routes are re-evaluated below.
	advertisedSet := make(map[string]bool, len(rec.advertised))
	for _, cidr := range rec.advertised {
		advertisedSet[cidr] = true
	}
	for cidr, owned := range rm.owned {
		if owned.peerKey != peerKey {
			continue
		}
		if !advertisedSet[cidr] || !settings.AutoRoute || !snap.Active || !peerAuthorized || cfg == nil || !cfg.AllowsLANRoute(peerKey, cidr) {
			if err := rm.ops.DeleteRoute(owned.route); err != nil {
				logger.Sugar.Warnf("清理对端路由 %s 失败: %v", cidr, err)
				continue
			}
			delete(rm.owned, cidr)
		}
	}
	rec.peerName = ""
	if rec.info != nil {
		rec.peerName = rec.info.GetName()
	}
	rec.gatewayIP = snap.RemoteIP
	rec.iface = snap.Interface
	rec.updatedAt = rm.timeNow()

	entries := make([]PeerRouteState, 0, len(rec.advertised))
	if len(rec.advertised) == 0 {
		rec.entries = entries
		delete(rm.peers, peerKey)
		return
	}
	authorizedByCIDR := make(map[string]bool, len(rec.advertised))
	for _, cidr := range rec.advertised {
		authorized := cfg != nil && cfg.AllowsLANRoute(peerKey, cidr)
		authorizedByCIDR[cidr] = authorized
	}
	if !settings.AutoRoute || !snap.Active || !peerAuthorized {
		state := "disabled"
		detail := "自动路由总开关已关闭"
		if settings.AutoRoute && !snap.Active {
			state = "tun_inactive"
			detail = "TUN 未开启"
		} else if settings.AutoRoute && !peerAuthorized {
			state = "peer_offline"
			detail = "对端不在线或尚未授权"
		}
		for _, cidr := range rec.advertised {
			entries = append(entries, PeerRouteState{Network: cidr, Authorized: authorizedByCIDR[cidr], State: state, Detail: detail})
		}
		rec.entries = entries
		return
	}

	// Snapshot local interface and system route tables once for conflict checks.
	interfaceNetworks, ifErr := rm.ops.ListInterfaceNetworks()
	if ifErr != nil {
		logger.Sugar.Warnf("读取本机接口网段失败，跳过接口冲突检查: %v", ifErr)
	}
	systemRoutes, routeErr := rm.ops.ListRouteNetworks()
	if routeErr != nil {
		logger.Sugar.Warnf("读取系统路由表失败，跳过系统路由冲突检查: %v", routeErr)
	}
	for _, cidr := range rec.advertised {
		entry := PeerRouteState{Network: cidr, Authorized: authorizedByCIDR[cidr]}
		if !entry.Authorized {
			entry.State = "denied"
			entry.Detail = "未授权访问该局域网网段"
			entries = append(entries, entry)
			continue
		}
		baseRoute := tun.ManagedRoute{CIDR: cidr, GatewayIP: snap.RemoteIP, Interface: snap.Interface}
		if existing, ok := rm.owned[cidr]; ok {
			if existing.peerKey == peerKey && existing.route == baseRoute {
				entry.Installed = true
				entry.State = "installed"
				entry.Detail = "路由已安装"
				entries = append(entries, entry)
				continue
			}
			if existing.peerKey != peerKey {
				entry.State = "conflict"
				entry.Detail = "与已安装的其他对端路由重叠"
				entries = append(entries, entry)
				continue
			}
			// Same peer but interface/gateway changed: remove stale owned route.
			if !rm.removeOwnedRouteLocked(cidr, peerKey) {
				entry.State = "error"
				entry.Detail = "清理旧路由失败"
				entries = append(entries, entry)
				continue
			}
		}
		if conflict := rm.findRouteConflictLocked(cidr, interfaceNetworks, systemRoutes); conflict != "" {
			entry.State = "conflict"
			entry.Detail = conflict
			entries = append(entries, entry)
			continue
		}
		if err := rm.ops.AddRoute(baseRoute); err != nil {
			entry.State = "error"
			entry.Detail = err.Error()
			entries = append(entries, entry)
			continue
		}
		rm.owned[cidr] = ownedRoute{peerKey: peerKey, route: baseRoute}
		entry.Installed = true
		entry.State = "installed"
		entry.Detail = "路由已安装"
		entries = append(entries, entry)
	}
	rec.entries = entries
}

func (rm *RouteManager) findRouteConflictLocked(cidr string, interfaceNetworks, systemRoutes []string) string {
	for _, network := range interfaceNetworks {
		if network == "" || network == "0.0.0.0/0" {
			continue
		}
		if PrefixesOverlap(cidr, network) {
			return "与本机接口网段 " + network + " 重叠"
		}
	}
	for _, existing := range systemRoutes {
		if existing == "" || existing == "0.0.0.0/0" || existing == "default" {
			continue
		}
		if _, owned := rm.owned[existing]; owned {
			continue
		}
		if PrefixesOverlap(cidr, existing) {
			return "与系统现有路由 " + existing + " 重叠"
		}
	}
	for network, owned := range rm.owned {
		if network == cidr {
			continue
		}
		if PrefixesOverlap(cidr, network) {
			return "与已安装的对端路由 " + network + " (" + shortPeerKey(owned.peerKey) + ") 重叠"
		}
	}
	return ""
}

func shortPeerKey(key string) string {
	if len(key) > 12 {
		return key[:12] + "…"
	}
	return key
}

// OnPeerTunActivated reconciles existing advertisements after TUN comes up,
// advertises our shared LANs (if any) and asks the peer to advertise its LANs.
func (rm *RouteManager) OnPeerTunActivated(info *Info) {
	if rm == nil || info == nil {
		return
	}
	snap := info.tunSnapshot()
	if !snap.Active {
		return
	}
	peerKey := info.GetPubKey()
	rm.mu.Lock()
	if rec := rm.peers[peerKey]; rec != nil {
		rec.info = info
		rm.reconcilePeerLocked(peerKey, snap)
	}
	rm.mu.Unlock()
	go rm.sendCurrentAdvertisement(info)
	go rm.sendRouteRequest(info)
}

// OnPeerTunClosed removes all routes associated with the peer's TUN and
// withdraws our advertisement if we had sent one over the current control path.
func (rm *RouteManager) OnPeerTunClosed(info *Info) {
	if rm == nil || info == nil {
		return
	}
	peerKey := info.GetPubKey()
	rm.mu.Lock()
	wasAdvertised := rm.advertised[peerKey]
	rm.removePeerRecordLocked(peerKey, true)
	delete(rm.advertised, peerKey)
	rm.reconcileAllPeersLocked()
	rm.mu.Unlock()
	if wasAdvertised && info.GetStatus() == "Online" && info.grpcClient != nil && info.peerAuthorized() {
		go rm.sendAdvertisementPayload(info, RouteAdvertisement{Version: RouteAdvertiseVersion, SharedLANs: []string{}})
	}
}

func (info *Info) notifyRoutesPeerOffline() {
	if m := GetManager(); m != nil && m.routes != nil {
		m.routes.OnPeerOffline(info)
	}
}

// OnPeerOffline clears all consumed routes and state for a disconnected peer.
func (rm *RouteManager) OnPeerOffline(info *Info) {
	if rm == nil || info == nil {
		return
	}
	peerKey := info.GetPubKey()
	rm.mu.Lock()
	rm.removePeerRecordLocked(peerKey, true)
	delete(rm.advertised, peerKey)
	rm.reconcileAllPeersLocked()
	rm.mu.Unlock()
}

// ReconcilePeer recomputes routes for one peer using its cached advertisements
// (used after permission changes).
func (rm *RouteManager) ReconcilePeer(peerKey string) {
	if rm == nil {
		return
	}
	peerKey = strings.ToLower(strings.TrimSpace(peerKey))
	rm.mu.Lock()
	if rec := rm.peers[peerKey]; rec != nil {
		snap := rm.tunSnapshotForInfo(rec.info)
		rm.reconcilePeerLocked(peerKey, snap)
	} else {
		rm.removeOwnedForPeerLocked(peerKey)
	}
	rm.mu.Unlock()
}

func (rm *RouteManager) tunSnapshotForInfo(info *Info) peerTunSnapshot {
	if info == nil {
		return peerTunSnapshot{}
	}
	return info.tunSnapshot()
}

// ReconcilePeerRoutes recomputes routes for one peer after a permission change.
func (m *NatInfoManager) ReconcilePeerRoutes(peerKey string) {
	if m == nil || m.routes == nil {
		return
	}
	m.routes.ReconcilePeer(peerKey)
}

// ReconcileAll recomputes routes for all known peers.
func (rm *RouteManager) ReconcileAll() {
	if rm == nil {
		return
	}
	rm.mu.Lock()
	rm.reconcileAllPeersLocked()
	rm.mu.Unlock()
}

func (rm *RouteManager) reconcileAllPeersLocked() {
	keys := make([]string, 0, len(rm.peers))
	for key := range rm.peers {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	for _, key := range keys {
		var snap peerTunSnapshot
		if rec := rm.peers[key]; rec != nil && rec.info != nil {
			snap = rec.info.tunSnapshot()
		}
		rm.reconcilePeerLocked(key, snap)
	}
}

// Shutdown removes all routes owned by the manager. It never deletes foreign
// routes.
func (rm *RouteManager) Shutdown() {
	if rm == nil {
		return
	}
	rm.mu.Lock()
	defer rm.mu.Unlock()
	for cidr, owned := range rm.owned {
		if err := rm.ops.DeleteRoute(owned.route); err != nil {
			logger.Sugar.Warnf("关闭时清理对端路由 %s 失败: %v", cidr, err)
			continue
		}
		delete(rm.owned, cidr)
	}
	rm.peers = make(map[string]*peerRouteRecord)
	rm.advertised = make(map[string]bool)
}

func (rm *RouteManager) sendCurrentAdvertisement(info *Info) {
	if rm == nil || info == nil {
		return
	}
	if !info.peerAuthorized() || info.GetStatus() != "Online" {
		return
	}
	m := rm.manager
	if m == nil || m.Config == nil || !m.Config.tunReady() || !m.Config.AllowsTunJoin(info.GetPubKey()) {
		// Withdraw a previous advertisement when local TUN/permission is gone.
		peerKey := info.GetPubKey()
		rm.mu.Lock()
		was := rm.advertised[peerKey]
		delete(rm.advertised, peerKey)
		rm.mu.Unlock()
		if was {
			rm.sendAdvertisementPayload(info, RouteAdvertisement{Version: RouteAdvertiseVersion, SharedLANs: []string{}})
		}
		return
	}
	snap := info.tunSnapshot()
	rm.mu.Lock()
	settings := rm.settings
	rm.mu.Unlock()
	peerKey := info.GetPubKey()
	if len(settings.SharedLANs) == 0 || !snap.Active {
		rm.mu.Lock()
		was := rm.advertised[peerKey]
		delete(rm.advertised, peerKey)
		rm.mu.Unlock()
		if was {
			rm.sendAdvertisementPayload(info, RouteAdvertisement{Version: RouteAdvertiseVersion, SharedLANs: []string{}})
		}
		return
	}
	payload := RouteAdvertisement{
		Version:    RouteAdvertiseVersion,
		GatewayIP:  snap.LocalIP,
		SharedLANs: append([]string(nil), settings.SharedLANs...),
	}
	if err := rm.sendAdvertisementPayload(info, payload); err == nil {
		rm.mu.Lock()
		rm.advertised[peerKey] = true
		rm.mu.Unlock()
	}
}

func (rm *RouteManager) sendAdvertisementPayload(info *Info, payload RouteAdvertisement) error {
	if info == nil || !info.peerAuthorized() || info.GetStatus() != "Online" || info.grpcClient == nil {
		return errors.New("对端控制通道不可用")
	}
	data, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	err = info.ControlStreamSendMsg(Msg{Type: RouteMsgAdvertise, Success: true, Data: data})
	if err != nil {
		logger.Sugar.Debugf("向 %s 通告局域网路由未成功（旧版本对端会忽略）: %v", info.GetName(), err)
		return err
	}
	return nil
}

func (rm *RouteManager) sendRouteRequest(info *Info) {
	if info == nil || !info.peerAuthorized() || info.GetStatus() != "Online" || info.grpcClient == nil {
		return
	}
	if err := info.ControlStreamSendMsg(Msg{Type: RouteMsgRequest, Success: true}); err != nil {
		logger.Sugar.Debugf("向 %s 请求局域网路由通告未成功（旧版本对端会忽略）: %v", info.GetName(), err)
	}
}

// HandleRouteRequest responds to a peer's RequestRoutes by sending our current
// shared LAN advertisement if TUN is active and the peer is allowed.
func (rm *RouteManager) HandleRouteRequest(info *Info) error {
	if rm == nil || info == nil {
		return errors.New("无效的路由请求")
	}
	if !info.peerAuthorized() || info.GetStatus() != "Online" {
		return errors.New("对端尚未认证或不在线")
	}
	peerKey := info.GetPubKey()
	m := rm.manager
	if m == nil || m.Config == nil {
		return errors.New("核心配置不可用")
	}
	if !m.Config.tunReady() || !m.Config.AllowsTunJoin(peerKey) || !m.Config.allowsPeerFeatures(peerKey) {
		return nil
	}
	if !info.tunSnapshot().Active {
		return nil
	}
	go rm.sendCurrentAdvertisement(info)
	return nil
}

// PeerRoutes returns the advertised route status for one peer (for device
// permission dialogs).
func (m *NatInfoManager) PeerRoutes(peerKey string) ([]PeerRouteState, bool) {
	if m == nil {
		return nil, false
	}
	peerKey = strings.ToLower(strings.TrimSpace(peerKey))
	accountPeer := m.Config != nil && m.Config.IsAccountPeer(peerKey)
	if m.routes == nil {
		return nil, accountPeer
	}
	m.routes.mu.Lock()
	defer m.routes.mu.Unlock()
	rec := m.routes.peers[peerKey]
	if rec == nil || len(rec.entries) == 0 {
		return nil, accountPeer
	}
	return append([]PeerRouteState(nil), rec.entries...), accountPeer
}

// RouteStatus returns all per-peer route entries in stable order.
func (m *NatInfoManager) RouteStatus() []RouteStatusEntry {
	if m == nil || m.routes == nil {
		return nil
	}
	rm := m.routes
	rm.mu.Lock()
	defer rm.mu.Unlock()
	keys := make([]string, 0, len(rm.peers))
	for key := range rm.peers {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	result := make([]RouteStatusEntry, 0)
	for _, key := range keys {
		rec := rm.peers[key]
		if rec == nil {
			continue
		}
		updated := rec.updatedAt.UTC().Format(time.RFC3339)
		for _, entry := range rec.entries {
			result = append(result, RouteStatusEntry{
				PublicKey:  key,
				PeerName:   rec.peerName,
				Network:    entry.Network,
				GatewayIP:  rec.gatewayIP,
				Interface:  rec.iface,
				Authorized: entry.Authorized,
				Installed:  entry.Installed,
				State:      entry.State,
				Detail:     entry.Detail,
				UpdatedAt:  updated,
			})
		}
	}
	return result
}

// LocalTunStatus reports whether local TUN is enabled and gives the first
// active peer TUN interface/IP for display.
func (m *NatInfoManager) LocalTunStatus() (active bool, iface, localIP string) {
	if m == nil || m.Config == nil || !m.Config.tunReady() {
		return false, "", ""
	}
	active = true
	for _, info := range m.GetAllConnections() {
		snap := info.tunSnapshot()
		if snap.Active {
			return true, snap.Interface, snap.LocalIP
		}
	}
	return active, "", ""
}
