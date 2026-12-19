package JettyNat

import (
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const PeerPermissionsPath = "./config/peer-permissions.json"

const (
	CapabilityTunJoin       = "tun.join"
	CapabilityForwardAccess = "forward.access"
)

type PeerPermission struct {
	TunJoin            bool           `json:"-"`
	ForwardAccess      bool           `json:"-"`
	DenyAccountTUN     bool           `json:"deny_account_tun,omitempty"`
	DenyAccountForward bool           `json:"deny_account_forward,omitempty"`
	AllowTun           bool           `json:"allow_tun,omitempty"`
	AllowForward       bool           `json:"allow_forward,omitempty"`
	ForwardGrants      []ForwardGrant `json:"forward_grants,omitempty"`
	AllowLANRoutes     []string       `json:"allow_lan_routes,omitempty"`
	DenyLANRoutes      []string       `json:"deny_lan_routes,omitempty"`
}

func LoadPeerPermissions(path string) (map[string]PeerPermission, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return map[string]PeerPermission{}, nil
		}
		return nil, err
	}
	permissions := make(map[string]PeerPermission)
	if err := json.Unmarshal(data, &permissions); err != nil {
		return nil, fmt.Errorf("读取对端权限配置失败: %w", err)
	}
	for key, permission := range permissions {
		decoded, err := hex.DecodeString(key)
		if err != nil || len(decoded) != 32 || strings.ToLower(key) != key {
			return nil, errors.New("对端权限配置包含无效公钥")
		}
		grants, err := normalizeForwardGrants(permission.ForwardGrants)
		if err != nil {
			return nil, fmt.Errorf("对端权限配置包含无效转发规则: %w", err)
		}
		permission.ForwardGrants = grants
		allowLAN, err := normalizeLANRouteGrants(permission.AllowLANRoutes, "对端权限配置")
		if err != nil {
			return nil, err
		}
		denyLAN, err := normalizeLANRouteGrants(permission.DenyLANRoutes, "对端权限配置")
		if err != nil {
			return nil, err
		}
		permission.AllowLANRoutes = allowLAN
		permission.DenyLANRoutes = denyLAN
		permissions[key] = permission
	}
	return permissions, nil
}

func SavePeerPermissions(path string, permissions map[string]PeerPermission) error {
	return writePermissionFile(path, permissions)
}

func writePermissionFile(path string, value any) error {
	data, err := json.MarshalIndent(value, "", "  ")
	if err != nil {
		return err
	}
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0700); err != nil {
		return err
	}
	f, err := os.CreateTemp(dir, "."+filepath.Base(path)+"-*.tmp")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(data)
	if err == nil {
		err = f.Sync()
	}
	if err := errors.Join(err, f.Close()); err != nil {
		return err
	}
	return replaceWhitelistFile(f.Name(), path)
}

func (a *AppConfig) SetTunPermission(key string, allow bool) error {
	decoded, err := hex.DecodeString(key)
	if err != nil || len(decoded) != 32 {
		return errors.New("需要 64 位十六进制设备公钥")
	}
	key = strings.ToLower(key)
	desktopConfigMu.Lock()
	defer desktopConfigMu.Unlock()
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.Lock()
	defer a.mu.Unlock()
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return errors.New("只有已准入设备可以设置 TUN 权限")
	}
	next := clonePeerPermissions(a.PeerPermissions)
	permission := next[key]
	accountPeer := a.isAccountPeerLocked(key)
	if accountPeer {
		permission.DenyAccountTUN = !allow
	} else {
		permission.AllowTun = allow
	}
	if permissionIsEmpty(permission) {
		delete(next, key)
	} else {
		next[key] = permission
	}
	if err := SavePeerPermissions(PeerPermissionsPath, next); err != nil {
		return err
	}
	a.PeerPermissions = next
	return nil
}

func (a *AppConfig) SetForwardAccess(key string, allow bool) error {
	decoded, err := hex.DecodeString(key)
	if err != nil || len(decoded) != 32 {
		return errors.New("需要 64 位十六进制设备公钥")
	}
	key = strings.ToLower(key)
	desktopConfigMu.Lock()
	defer desktopConfigMu.Unlock()
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.Lock()
	defer a.mu.Unlock()
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return errors.New("只有已准入设备可以设置服务访问权限")
	}
	next := clonePeerPermissions(a.PeerPermissions)
	permission := next[key]
	accountPeer := a.isAccountPeerLocked(key)
	if accountPeer {
		permission.DenyAccountForward = !allow
	} else {
		permission.AllowForward = allow
	}
	if permissionIsEmpty(permission) {
		delete(next, key)
	} else {
		next[key] = permission
	}
	if err := SavePeerPermissions(PeerPermissionsPath, next); err != nil {
		return err
	}
	a.PeerPermissions = next
	return nil
}

func (a *AppConfig) PeerPermissionSnapshot(key string) (permission PeerPermission, known bool) {
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.RLock()
	defer a.mu.RUnlock()
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return PeerPermission{}, false
	}
	permission = a.PeerPermissions[key].clone()
	permission.TunJoin = a.allowsTunJoinLocked(key, temporaryAdmission)
	permission.ForwardAccess = a.allowsForwardAccessLocked(key, temporaryAdmission)
	return permission, true
}

func (a *AppConfig) AllowsTunJoin(key string) bool {
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.allowsTunJoinLocked(key, temporaryAdmission)
}

func (a *AppConfig) AllowsForwardAccess(key string) bool {
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.allowsForwardAccessLocked(key, temporaryAdmission)
}

func (a *AppConfig) allowsTunJoinLocked(key string, temporaryAdmission bool) bool {
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return false
	}
	permission := a.PeerPermissions[key]
	if a.isAccountPeerLocked(key) {
		return !permission.DenyAccountTUN
	}
	return permission.AllowTun
}

func (a *AppConfig) allowsForwardAccessLocked(key string, temporaryAdmission bool) bool {
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return false
	}
	permission := a.PeerPermissions[key]
	if a.isAccountPeerLocked(key) {
		return !permission.DenyAccountForward
	}
	return permission.AllowForward
}

func (a *AppConfig) allowsPeerFeatures(key string) bool {
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.allowsPeerFeaturesLocked(key, temporaryAdmission)
}

func (a *AppConfig) hasTemporaryAdmission(key string) bool {
	m := GetManager()
	if m == nil || m.Config != a {
		return false
	}
	peer, ok := m.GetInfoByPubKey(key)
	return ok && peer != nil && peer.peerAuthorized() && (peer.approvedOnce || !a.Common.WhiteListMode)
}

func (a *AppConfig) allowsPeerFeaturesLocked(key string, temporaryAdmission bool) bool {
	return !a.Lighthouse.Serve && !strings.HasPrefix(a.Whitelist[key], "@lighthouse:") &&
		!a.peerBlocks[key].active(time.Now()) && (temporaryAdmission || a.isKeyAllowedLocked(key))
}

func clonePeerPermissions(permissions map[string]PeerPermission) map[string]PeerPermission {
	copy := make(map[string]PeerPermission, len(permissions))
	for key, permission := range permissions {
		copy[key] = permission.clone()
	}
	return copy
}

func (a *AppConfig) allowsForwardListen(key string, forward *Forward) bool {
	if forward == nil || !forward.requested {
		return false
	}
	return a.AllowsForwardTarget(key, forward.Info.LAddr, forward.Info.Proto)
}

const maxRemoteForwardsPerPeer = 32

func (info *Info) StartRemoteForward(forward *Forward) error {
	if info == nil || forward == nil || !forward.Master {
		return errors.New("无效的对端转发请求")
	}
	if (forward.Info.Proto != "tcp" && forward.Info.Proto != "udp") || !IsValidIPPort(forward.Info.LAddr) || forward.Name == "" {
		return errors.New("对端转发参数无效")
	}
	listenAddress, err := netip.ParseAddrPort(forward.Info.RAddr)
	if err != nil || listenAddress.Port() == 0 {
		return errors.New("对端监听地址或端口无效")
	}
	if !info.peerAuthorized() {
		return errors.New("对端身份尚未准入")
	}
	info.remoteForwardMu.Lock()
	defer info.remoteForwardMu.Unlock()
	forward.requested = info.takeForwardRequest(forward.Name, forward.Info.RAddr)
	m := GetManager()
	if m == nil || !m.Config.allowsForwardListen(info.GetPubKey(), forward) {
		return errors.New("本机没有匹配的服务访问请求")
	}
	active := 0
	for _, current := range info.snapshotForwards() {
		if current.Master {
			active++
		}
	}
	if active >= maxRemoteForwardsPerPeer {
		return errors.New("此对端的运行时转发数量已达上限")
	}
	return info.StartForward(forward)
}

func (f *Forward) canDialTarget() bool {
	m := GetManager()
	return !f.Master && f.Target != nil && f.Target.peerAuthorized() && m != nil &&
		m.allowsForwardDial(f.Target.GetPubKey(), f)
}

func (m *NatInfoManager) allowsForwardDial(key string, forward *Forward) bool {
	return m.checkPublishedForward(key, forward) == nil
}

func (m *NatInfoManager) checkPublishedForward(key string, forward *Forward) error {
	if forward == nil {
		return errors.New("无效的转发请求")
	}
	if !m.Config.allowsPeerFeatures(key) {
		return errors.New("对端身份尚未准入")
	}
	if !m.Config.forwardTargetAllowed(forward.Info.LAddr) {
		return errors.New("发布设备禁止访问该转发目标")
	}
	service, ok := m.GetForwardServerByName(forward.Name)
	if !ok || service.LAddr != forward.Info.LAddr || service.Proto != forward.Info.Proto {
		return errors.New("未找到转发服务")
	}
	if !m.Config.AllowsForwardTarget(key, forward.Info.LAddr, forward.Info.Proto) {
		return errors.New("对端没有访问该转发目标的权限")
	}
	return nil
}

func (a *AppConfig) EnforcePeerPermissions(key string) {
	m := GetManager()
	if m == nil || m.Config != a {
		return
	}
	if peer, ok := m.GetInfoByPubKey(key); ok && peer != nil {
		m.tunMu.Lock()
		if !a.AllowsTunJoin(key) {
			peer.mu.Lock()
			tun := peer.tun
			peer.mu.Unlock()
			if tun != nil && tun.cancel != nil {
				tun.cancel()
			}
		}
		m.tunMu.Unlock()
		peer.remoteForwardMu.Lock()
		defer peer.remoteForwardMu.Unlock()
		for _, forward := range peer.snapshotForwards() {
			if forward.Master && !a.allowsForwardListen(key, forward) ||
				!forward.Master && !m.allowsForwardDial(key, forward) {
				forward.Stop()
			}
		}
	}
	if m.routes != nil {
		m.routes.ReconcilePeer(key)
	}
}
