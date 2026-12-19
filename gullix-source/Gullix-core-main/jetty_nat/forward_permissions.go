package JettyNat

import (
	"encoding/hex"
	"errors"
	"fmt"
	"net/netip"
	"strings"
)

const MaxForwardGrantsPerPeer = 64

// ForwardGrant allows a peer to access published services whose target matches
// the network, protocol and port range. Empty fields are wildcards; 0/0 ports
// mean any port; a single port is normalized to PortStart == PortEnd.
type ForwardGrant struct {
	Network   string `json:"network,omitempty"`
	Protocol  string `json:"protocol,omitempty"`
	PortStart uint32 `json:"port_start,omitempty"`
	PortEnd   uint32 `json:"port_end,omitempty"`
}

func NormalizeForwardGrant(network, protocol string, portStart, portEnd uint32) (ForwardGrant, error) {
	netValue, err := normalizeForwardNetwork(network)
	if err != nil {
		return ForwardGrant{}, err
	}
	proto := strings.ToLower(strings.TrimSpace(protocol))
	if proto != "" && proto != "tcp" && proto != "udp" {
		return ForwardGrant{}, fmt.Errorf("不支持的转发协议：%q（仅支持 tcp、udp 或留空）", protocol)
	}
	if portStart > 65535 || portEnd > 65535 {
		return ForwardGrant{}, errors.New("端口必须在 0–65535 范围内")
	}
	start, end := portStart, portEnd
	switch {
	case start == 0 && end == 0:
		start, end = 0, 0
	case start == 0:
		start = end
	case end == 0:
		end = start
	case start > end:
		return ForwardGrant{}, errors.New("起始端口不能大于结束端口")
	}
	return ForwardGrant{Network: netValue, Protocol: proto, PortStart: start, PortEnd: end}, nil
}

func normalizeForwardNetwork(value string) (string, error) {
	text := strings.TrimSpace(value)
	if text == "" {
		return "", nil
	}
	if strings.Contains(text, "/") {
		prefix, err := netip.ParsePrefix(text)
		if err != nil || prefix.Addr().Zone() != "" {
			return "", fmt.Errorf("无效的目标地址或 CIDR：%q", value)
		}
		if prefix.Addr().Is4In6() && prefix.Bits() >= 96 {
			prefix = netip.PrefixFrom(prefix.Addr().Unmap(), prefix.Bits()-96)
		}
		return prefix.Masked().String(), nil
	}
	addr, err := netip.ParseAddr(text)
	if err != nil || addr.Zone() != "" {
		return "", fmt.Errorf("无效的目标地址或 CIDR：%q", value)
	}
	return addr.Unmap().String(), nil
}

func normalizeForwardGrants(grants []ForwardGrant) ([]ForwardGrant, error) {
	if len(grants) == 0 {
		return nil, nil
	}
	normalized := make([]ForwardGrant, 0, len(grants))
	for _, grant := range grants {
		next, err := NormalizeForwardGrant(grant.Network, grant.Protocol, grant.PortStart, grant.PortEnd)
		if err != nil {
			return nil, err
		}
		duplicate := false
		for _, existing := range normalized {
			if existing == next {
				duplicate = true
				break
			}
		}
		if !duplicate {
			normalized = append(normalized, next)
		}
	}
	if len(normalized) > MaxForwardGrantsPerPeer {
		return nil, fmt.Errorf("每台设备最多允许 %d 条服务访问规则", MaxForwardGrantsPerPeer)
	}
	return normalized, nil
}

func (g ForwardGrant) matches(target forwardTarget, protocol string) bool {
	if g.Protocol != "" && g.Protocol != protocol {
		return false
	}
	if g.PortStart != 0 || g.PortEnd != 0 {
		port := uint32(target.port)
		if port < g.PortStart || port > g.PortEnd {
			return false
		}
	}
	if g.Network == "" {
		return true
	}
	if strings.Contains(g.Network, "/") {
		prefix, err := netip.ParsePrefix(g.Network)
		if err != nil {
			return false
		}
		return prefix.Contains(target.addr)
	}
	addr, err := netip.ParseAddr(g.Network)
	if err != nil {
		return false
	}
	return addr.Unmap() == target.addr
}

// Matches reports whether an endpoint ("ip:port" or "[v6]:port") and protocol
// match this grant. Invalid endpoints never match.
func (g ForwardGrant) Matches(endpoint, protocol string) bool {
	target, err := parseForwardTarget(endpoint)
	if err != nil {
		return false
	}
	proto := strings.ToLower(strings.TrimSpace(protocol))
	if proto != "tcp" && proto != "udp" {
		return false
	}
	return g.matches(target, proto)
}

func permissionIsEmpty(p PeerPermission) bool {
	return !p.DenyAccountTUN && !p.DenyAccountForward && !p.AllowTun && !p.AllowForward &&
		len(p.ForwardGrants) == 0 && len(p.AllowLANRoutes) == 0 && len(p.DenyLANRoutes) == 0
}

func (p PeerPermission) clone() PeerPermission {
	if len(p.ForwardGrants) > 0 {
		p.ForwardGrants = append([]ForwardGrant(nil), p.ForwardGrants...)
	} else {
		p.ForwardGrants = nil
	}
	if len(p.AllowLANRoutes) > 0 {
		p.AllowLANRoutes = append([]string(nil), p.AllowLANRoutes...)
	} else {
		p.AllowLANRoutes = nil
	}
	if len(p.DenyLANRoutes) > 0 {
		p.DenyLANRoutes = append([]string(nil), p.DenyLANRoutes...)
	} else {
		p.DenyLANRoutes = nil
	}
	return p
}

// SetForwardGrant adds (remove=false) or removes (remove=true) one normalized
// forwarding rule for an admitted peer. Full-allow flags are untouched, so
// disabling full access keeps previously configured fine-grained rules.
func (a *AppConfig) SetForwardGrant(key string, grant ForwardGrant, remove bool) error {
	decoded, err := hex.DecodeString(key)
	if err != nil || len(decoded) != 32 {
		return errors.New("需要 64 位十六进制设备公钥")
	}
	key = strings.ToLower(key)
	normalized, err := NormalizeForwardGrant(grant.Network, grant.Protocol, grant.PortStart, grant.PortEnd)
	if err != nil {
		return err
	}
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
	found := -1
	for i := range permission.ForwardGrants {
		if permission.ForwardGrants[i] == normalized {
			found = i
			break
		}
	}
	if remove {
		if found >= 0 {
			permission.ForwardGrants = append(permission.ForwardGrants[:found], permission.ForwardGrants[found+1:]...)
		}
	} else {
		if found >= 0 {
			return nil
		}
		if len(permission.ForwardGrants) >= MaxForwardGrantsPerPeer {
			return fmt.Errorf("每台设备最多允许 %d 条服务访问规则", MaxForwardGrantsPerPeer)
		}
		permission.ForwardGrants = append(permission.ForwardGrants, normalized)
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

// AllowsForwardTarget reports whether this device's per-peer policy permits
// the peer to access a published service with the given target address and
// protocol. The global blocked-target list always takes precedence.
func (a *AppConfig) AllowsForwardTarget(key, endpoint, protocol string) bool {
	target, err := parseForwardTarget(endpoint)
	if err != nil {
		return false
	}
	proto := strings.ToLower(strings.TrimSpace(protocol))
	if proto != "tcp" && proto != "udp" {
		return false
	}
	temporaryAdmission := a.hasTemporaryAdmission(key)
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.allowsForwardTargetLocked(key, temporaryAdmission, target, proto)
}

func (a *AppConfig) allowsForwardTargetLocked(key string, temporaryAdmission bool, target forwardTarget, protocol string) bool {
	if !a.allowsPeerFeaturesLocked(key, temporaryAdmission) {
		return false
	}
	if !a.forwardTargetAllowedLocked(target) {
		return false
	}
	permission := a.PeerPermissions[key]
	if a.isAccountPeerLocked(key) {
		if !permission.DenyAccountForward {
			return true
		}
	} else if permission.AllowForward {
		return true
	}
	for i := range permission.ForwardGrants {
		if permission.ForwardGrants[i].matches(target, protocol) {
			return true
		}
	}
	return false
}
