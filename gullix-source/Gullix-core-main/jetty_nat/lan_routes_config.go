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
)

const (
	MaxSharedLANs            = 8
	MaxLANRouteGrantsPerPeer = 64
	GatewaySettingsPath      = "./config/gateway-settings.json"
	CapabilityLANRoute       = "lan.route"
)

// RouteSettings controls Phase 2 LAN route sharing:
//   - SharedLANs are the LAN CIDRs this node advertises to authorized TUN peers
//     (empty on ordinary client nodes).
//   - AutoRoute enables automatic installation of peer-advertised LAN routes on
//     this node (default true). Manual system routes remain independent.
type RouteSettings struct {
	SharedLANs []string `json:"shared_lans,omitempty"`
	AutoRoute  bool     `json:"auto_route"`
}

type gatewaySettingsFile struct {
	SharedLANs []string `json:"shared_lans"`
	AutoRoute  *bool    `json:"auto_route"`
}

var forbiddenLANRoutePrefixes = []struct {
	prefix netip.Prefix
	label  string
}{
	{netip.MustParsePrefix("0.0.0.0/8"), "未指定/本网络"},
	{netip.MustParsePrefix("127.0.0.0/8"), "回环"},
	{netip.MustParsePrefix("169.254.0.0/16"), "链路本地"},
	{netip.MustParsePrefix("224.0.0.0/4"), "组播"},
	{netip.MustParsePrefix("240.0.0.0/4"), "保留/广播"},
	{netip.MustParsePrefix("10.240.0.0/16"), "Gullix TUN 虚拟网段"},
}

func DefaultRouteSettings() RouteSettings {
	return RouteSettings{AutoRoute: true}
}

// NormalizeLANRouteCIDR validates and canonicalizes one explicitly shared IPv4
// LAN prefix. Default routes, loopback, link-local, multicast, reserved and the
// Gullix TUN supernet (10.240.0.0/16) are rejected.
func NormalizeLANRouteCIDR(raw string) (string, error) {
	text := strings.TrimSpace(raw)
	if text == "" {
		return "", errors.New("局域网网段不能为空")
	}
	prefix, err := netip.ParsePrefix(text)
	if err != nil || prefix.Addr().Zone() != "" || !prefix.Addr().Is4() {
		return "", fmt.Errorf("无效的 IPv4 局域网 CIDR: %q", raw)
	}
	prefix = prefix.Masked()
	if prefix.Bits() == 0 {
		return "", errors.New("不能共享默认路由 0.0.0.0/0")
	}
	for _, forbidden := range forbiddenLANRoutePrefixes {
		if prefix.Overlaps(forbidden.prefix) {
			return "", fmt.Errorf("局域网网段 %s 与保留网段 %s（%s）重叠", prefix.String(), forbidden.prefix.String(), forbidden.label)
		}
	}
	return prefix.String(), nil
}

// NormalizeLANRouteList validates a gateway shared-LAN list (max 8, normalized,
// no overlaps/duplicates). A nil or empty input is valid.
func NormalizeLANRouteList(list []string) ([]string, error) {
	if len(list) == 0 {
		return nil, nil
	}
	if len(list) > MaxSharedLANs {
		return nil, fmt.Errorf("最多共享 %d 个局域网网段", MaxSharedLANs)
	}
	result := make([]string, 0, len(list))
	prefixes := make([]netip.Prefix, 0, len(list))
	for _, raw := range list {
		cidr, err := NormalizeLANRouteCIDR(raw)
		if err != nil {
			return nil, err
		}
		prefix := netip.MustParsePrefix(cidr)
		for _, existing := range prefixes {
			if prefix.Overlaps(existing) {
				return nil, fmt.Errorf("共享局域网网段 %s 与 %s 重叠", cidr, existing.String())
			}
		}
		prefixes = append(prefixes, prefix)
		result = append(result, cidr)
	}
	return result, nil
}

func NormalizeRouteSettings(settings RouteSettings) (RouteSettings, error) {
	shared, err := NormalizeLANRouteList(settings.SharedLANs)
	if err != nil {
		return RouteSettings{}, err
	}
	return RouteSettings{SharedLANs: shared, AutoRoute: settings.AutoRoute}, nil
}

// LoadRouteSettings reads gateway-settings.json. A missing file yields the
// defaults (no shared LANs, AutoRoute=true); a missing "auto_route" field in an
// older/installer-written file also defaults to true.
func LoadRouteSettings(path string) (RouteSettings, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return DefaultRouteSettings(), nil
		}
		return RouteSettings{}, fmt.Errorf("读取网关路由配置失败: %w", err)
	}
	var raw gatewaySettingsFile
	if err := json.Unmarshal(data, &raw); err != nil {
		return RouteSettings{}, fmt.Errorf("网关路由配置格式无效: %w", err)
	}
	autoRoute := true
	if raw.AutoRoute != nil {
		autoRoute = *raw.AutoRoute
	}
	shared, err := NormalizeLANRouteList(raw.SharedLANs)
	if err != nil {
		return RouteSettings{}, fmt.Errorf("网关共享网段配置无效: %w", err)
	}
	return RouteSettings{SharedLANs: shared, AutoRoute: autoRoute}, nil
}

func SaveRouteSettings(path string, settings RouteSettings) error {
	normalized, err := NormalizeRouteSettings(settings)
	if err != nil {
		return err
	}
	auto := normalized.AutoRoute
	payload := gatewaySettingsFile{SharedLANs: normalized.SharedLANs, AutoRoute: &auto}
	data, err := json.MarshalIndent(payload, "", "  ")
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

func normalizeLANRouteGrants(list []string, label string) ([]string, error) {
	if len(list) == 0 {
		return nil, nil
	}
	seen := make(map[string]bool, len(list))
	result := make([]string, 0, len(list))
	for _, raw := range list {
		cidr, err := NormalizeLANRouteCIDR(raw)
		if err != nil {
			return nil, fmt.Errorf("%s包含无效网段: %w", label, err)
		}
		if seen[cidr] {
			continue
		}
		seen[cidr] = true
		result = append(result, cidr)
		if len(result) > MaxLANRouteGrantsPerPeer {
			return nil, fmt.Errorf("每台设备最多允许 %d 个局域网网段", MaxLANRouteGrantsPerPeer)
		}
	}
	return result, nil
}

func containsString(list []string, value string) bool {
	for _, item := range list {
		if item == value {
			return true
		}
	}
	return false
}

func removeString(list []string, value string) []string {
	out := make([]string, 0, len(list))
	for _, item := range list {
		if item != value {
			out = append(out, item)
		}
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

// PrefixesOverlap reports whether two CIDRs overlap. Invalid input returns false.
func PrefixesOverlap(cidrA, cidrB string) bool {
	a, errA := netip.ParsePrefix(strings.TrimSpace(cidrA))
	b, errB := netip.ParsePrefix(strings.TrimSpace(cidrB))
	if errA != nil || errB != nil {
		return false
	}
	if a.Addr().Is4() != b.Addr().Is4() {
		return false
	}
	return a.Masked().Overlaps(b.Masked())
}

// SetLANRoutePermission updates a peer's LAN-route authorization:
//   - same-account peers are allowed by default; allow=false records a per-CIDR
//     deny, allow=true removes that deny.
//   - cross-account/manually trusted peers are denied by default; allow=true
//     records an explicit per-CIDR grant, allow=false removes it.
func (a *AppConfig) SetLANRoutePermission(key, network string, allow bool) error {
	decoded, err := hexDecodeKey(key)
	if err != nil {
		return err
	}
	key = strings.ToLower(strings.TrimSpace(key))
	cidr, err := NormalizeLANRouteCIDR(network)
	if err != nil {
		return err
	}
	desktopConfigMu.Lock()
	defer desktopConfigMu.Unlock()
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.Lock()
	defer a.mu.Unlock()
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return errors.New("只有已准入设备可以设置局域网路由权限")
	}
	next := clonePeerPermissions(a.PeerPermissions)
	permission := next[key]
	if a.isAccountPeerLocked(key) {
		if allow {
			permission.DenyLANRoutes = removeString(permission.DenyLANRoutes, cidr)
		} else if !containsString(permission.DenyLANRoutes, cidr) {
			if len(permission.DenyLANRoutes) >= MaxLANRouteGrantsPerPeer {
				return fmt.Errorf("每台设备最多设置 %d 个局域网网段差异项", MaxLANRouteGrantsPerPeer)
			}
			permission.DenyLANRoutes = append(permission.DenyLANRoutes, cidr)
		}
		permission.AllowLANRoutes = removeString(permission.AllowLANRoutes, cidr)
	} else {
		permission.DenyLANRoutes = removeString(permission.DenyLANRoutes, cidr)
		if allow {
			if !containsString(permission.AllowLANRoutes, cidr) {
				if len(permission.AllowLANRoutes) >= MaxLANRouteGrantsPerPeer {
					return fmt.Errorf("每台设备最多允许 %d 个局域网网段", MaxLANRouteGrantsPerPeer)
				}
				permission.AllowLANRoutes = append(permission.AllowLANRoutes, cidr)
			}
		} else {
			permission.AllowLANRoutes = removeString(permission.AllowLANRoutes, cidr)
		}
	}
	_ = decoded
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

// AllowsLANRoute reports whether this node may automatically install a route
// for the peer's advertised CIDR. TUN join permission is required for every
// peer; same-account peers default to allow unless explicitly denied per CIDR;
// cross-account/manually trusted peers require an explicit per-CIDR grant.
func (a *AppConfig) AllowsLANRoute(key, network string) bool {
	cidr, err := NormalizeLANRouteCIDR(network)
	if err != nil {
		return false
	}
	key = strings.ToLower(strings.TrimSpace(key))
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.RLock()
	defer a.mu.RUnlock()
	if !a.allowsTunJoinLocked(key, temporaryAdmission) {
		return false
	}
	permission := a.PeerPermissions[key]
	if a.isAccountPeerLocked(key) {
		return !containsString(permission.DenyLANRoutes, cidr)
	}
	return containsString(permission.AllowLANRoutes, cidr)
}

// IsAccountPeer reports whether the key belongs to the current activation key's
// same-account peer set.
func (a *AppConfig) IsAccountPeer(key string) bool {
	key = strings.ToLower(strings.TrimSpace(key))
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.isAccountPeerLocked(key)
}

func hexDecodeKey(key string) ([]byte, error) {
	decoded, err := hex.DecodeString(key)
	if err != nil || len(decoded) != 32 {
		return nil, errors.New("需要 64 位十六进制设备公钥")
	}
	return decoded, nil
}
