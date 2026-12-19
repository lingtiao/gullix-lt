package JettyNat

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"strings"

	"core/logger"
)

const forwardBlockedAddressesName = "forward-blocked-addresses.json"

func forwardAddressPrefixes(addresses []string) ([]netip.Prefix, error) {
	prefixes := make([]netip.Prefix, 0, len(addresses))
	seen := make(map[netip.Prefix]struct{}, len(addresses))
	for _, address := range addresses {
		address = strings.TrimSpace(address)
		prefix, err := netip.ParsePrefix(address)
		if err != nil {
			ip, err := netip.ParseAddr(address)
			if err != nil || ip.Zone() != "" {
				return nil, fmt.Errorf("禁用地址必须是 IP 或 CIDR：%q", address)
			}
			prefix = netip.PrefixFrom(ip, ip.BitLen())
		}
		if prefix.Addr().Is4In6() && prefix.Bits() >= 96 {
			prefix = netip.PrefixFrom(prefix.Addr().Unmap(), prefix.Bits()-96)
		}
		prefix = prefix.Masked()
		if _, exists := seen[prefix]; !exists {
			seen[prefix] = struct{}{}
			prefixes = append(prefixes, prefix)
		}
	}
	return prefixes, nil
}

func forwardAddressStrings(prefixes []netip.Prefix) []string {
	addresses := make([]string, 0, len(prefixes))
	for _, prefix := range prefixes {
		if prefix.Bits() == prefix.Addr().BitLen() {
			addresses = append(addresses, prefix.Addr().String())
		} else {
			addresses = append(addresses, prefix.String())
		}
	}
	return addresses
}

func (a *AppConfig) loadForwardBlockedAddresses(configPath string) error {
	a.forwardBlockedAddressesFile = filepath.Join(filepath.Dir(configPath), forwardBlockedAddressesName)
	data, err := os.ReadFile(a.forwardBlockedAddressesFile)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	var addresses []string
	if err := json.Unmarshal(data, &addresses); err != nil {
		return err
	}
	a.forwardBlockedAddresses, err = forwardAddressPrefixes(addresses)
	return err
}

func (a *AppConfig) GetForwardBlockedAddresses() []string {
	a.mu.RLock()
	defer a.mu.RUnlock()
	return forwardAddressStrings(a.forwardBlockedAddresses)
}

func (a *AppConfig) SetForwardBlockedAddresses(addresses []string) error {
	prefixes, err := forwardAddressPrefixes(addresses)
	if err != nil {
		return err
	}
	path := a.forwardBlockedAddressesFile
	if path == "" {
		path = filepath.Join(filepath.Dir(ConfigPath), forwardBlockedAddressesName)
	}
	desktopConfigMu.Lock()
	defer desktopConfigMu.Unlock()
	if err := writePermissionFile(path, forwardAddressStrings(prefixes)); err != nil {
		return err
	}
	a.mu.Lock()
	a.forwardBlockedAddresses = prefixes
	a.mu.Unlock()
	if m := GetManager(); m != nil && m.Config == a {
		for _, peer := range m.GetAllConnections() {
			peer.remoteForwardMu.Lock()
			for _, forward := range peer.snapshotForwards() {
				if !forward.Master && !a.forwardTargetAllowed(forward.Info.LAddr) {
					forward.Stop()
				}
			}
			peer.remoteForwardMu.Unlock()
		}
	}
	return nil
}

type forwardTarget struct {
	addr netip.Addr
	port uint16
}

func parseForwardTarget(endpoint string) (forwardTarget, error) {
	target, err := netip.ParseAddrPort(endpoint)
	if err != nil || target.Port() == 0 {
		if err == nil {
			err = errors.New("端口不能为 0")
		}
		logger.Sugar.Warnf("无法解析转发目标地址 %q，按拒绝处理: %v", endpoint, err)
		return forwardTarget{}, fmt.Errorf("转发目标地址无效: %q", endpoint)
	}
	return forwardTarget{
		addr: target.Addr().WithZone("").Unmap(),
		port: target.Port(),
	}, nil
}

func (a *AppConfig) forwardTargetAllowedLocked(target forwardTarget) bool {
	loopback4 := netip.AddrFrom4([4]byte{127, 0, 0, 1})
	for _, prefix := range a.forwardBlockedAddresses {
		if prefix.Contains(target.addr) {
			return false
		}
		// An unspecified dial can reach loopback. Go may use IPv4 loopback
		// for either unspecified address on Windows.
		if target.addr.IsUnspecified() && (prefix.Contains(loopback4) || target.addr.Is6() && prefix.Contains(netip.IPv6Loopback())) {
			return false
		}
	}
	return true
}

func (a *AppConfig) forwardTargetAllowed(endpoint string) bool {
	target, err := parseForwardTarget(endpoint)
	if err != nil {
		return false
	}
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.forwardTargetAllowedLocked(target)
}
