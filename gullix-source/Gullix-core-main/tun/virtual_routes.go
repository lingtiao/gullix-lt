package tun

import (
	"errors"
	"fmt"
	"net"
	"net/netip"
	"sort"
	"strings"
	"sync"
)

const (
	// IOSVirtualRouteBase is the virtual Gullix network always routed into the
	// iOS packet tunnel. It is never a default route.
	IOSVirtualRouteBase = "10.240.0.0/24"
	// IOSTunnelLocalIP is the local address assigned to the iOS utun-equivalent.
	// Peer traffic is rewritten between this address and each peer's negotiated
	// virtual address. It sits inside the base /24 so the interface's connected
	// route matches the required virtual route.
	// IOSTunnelLocalIP is the local address assigned to the iOS utun-equivalent.
	// It must stay outside the 10.240.0.0/16 overlay: an in-overlay /24 local
	// interface makes the core's IP-pool allocator skip 10.240.0.0/24 and choose
	// 10.240.1.0/24 for the first peer, which the required includedRoutes
	// 10.240.0.0/24 would not cover.
	IOSTunnelLocalIP = "10.255.255.254"
)

var forbiddenIncludedPrefixes = []netip.Prefix{
	netip.MustParsePrefix("0.0.0.0/8"),
	netip.MustParsePrefix("127.0.0.0/8"),
	netip.MustParsePrefix("169.254.0.0/16"),
	netip.MustParsePrefix("224.0.0.0/4"),
	netip.MustParsePrefix("240.0.0.0/4"),
	netip.MustParsePrefix("10.240.0.0/16"),
}

type virtualRouteEntry struct {
	route  ManagedRoute
	prefix netip.Prefix
}

var virtualRoutes = struct {
	mu      sync.RWMutex
	entries map[string]virtualRouteEntry
}{entries: make(map[string]virtualRouteEntry)}

func parseIncludedPrefix(raw string) (netip.Prefix, error) {
	text := strings.TrimSpace(raw)
	if text == "" {
		return netip.Prefix{}, errors.New("路由网段不能为空")
	}
	prefix, err := netip.ParsePrefix(text)
	if err != nil || !prefix.Addr().Is4() || prefix.Addr().Zone() != "" {
		return netip.Prefix{}, fmt.Errorf("无效的 IPv4 路由 CIDR: %q", raw)
	}
	prefix = prefix.Masked()
	if prefix.Bits() == 0 {
		return netip.Prefix{}, errors.New("不能添加默认路由 0.0.0.0/0")
	}
	return prefix, nil
}

func canonicalIncludedRoute(raw string) (string, netip.Prefix, error) {
	prefix, err := parseIncludedPrefix(raw)
	if err != nil {
		return "", netip.Prefix{}, err
	}
	for _, forbidden := range forbiddenIncludedPrefixes {
		if prefix.Overlaps(forbidden) {
			return "", netip.Prefix{}, fmt.Errorf("路由 %s 与保留网段 %s 重叠", prefix, forbidden)
		}
	}
	return prefix.String(), prefix, nil
}

// IncludedRoutesFor builds the complete iOS includedRoutes list from managed
// shared-LAN CIDRs. The virtual base route is always present, default/reserved/
// virtual-overlay routes are rejected, duplicates are removed, and the result is
// deterministic (base first, then sorted valid routes).
func IncludedRoutesFor(extra []string) (included []string, rejected []string) {
	base := netip.MustParsePrefix(IOSVirtualRouteBase).String()
	included = []string{base}
	seen := map[string]bool{base: true}
	var valid []string
	for _, raw := range extra {
		cidr, _, err := canonicalIncludedRoute(raw)
		if err != nil {
			rejected = append(rejected, raw)
			continue
		}
		if seen[cidr] {
			continue
		}
		seen[cidr] = true
		valid = append(valid, cidr)
	}
	sortRouteCIDRs(valid)
	included = append(included, valid...)
	return included, rejected
}

// IncludedRoutes returns the virtual base route plus currently installed
// shared-LAN routes. It never includes a default route.
func IncludedRoutes() []string {
	managed := VirtualManagedRoutes()
	included, _ := IncludedRoutesFor(managed)
	return included
}

// VirtualManagedRoutes returns a sorted snapshot of the virtual routes currently
// installed by the route manager.
func VirtualManagedRoutes() []string {
	virtualRoutes.mu.RLock()
	defer virtualRoutes.mu.RUnlock()
	result := make([]string, 0, len(virtualRoutes.entries))
	for cidr := range virtualRoutes.entries {
		result = append(result, cidr)
	}
	sortRouteCIDRs(result)
	return result
}

func sortRouteCIDRs(routes []string) {
	sort.Slice(routes, func(i, j int) bool {
		left, leftErr := netip.ParsePrefix(routes[i])
		right, rightErr := netip.ParsePrefix(routes[j])
		if leftErr != nil || rightErr != nil {
			return routes[i] < routes[j]
		}
		if cmp := left.Addr().Compare(right.Addr()); cmp != 0 {
			return cmp < 0
		}
		return left.Bits() < right.Bits()
	})
}

func addVirtualRoute(route ManagedRoute) error {
	if err := validateManagedRoute(route); err != nil {
		return err
	}
	cidr, prefix, err := canonicalIncludedRoute(route.CIDR)
	if err != nil {
		return err
	}
	route.CIDR = cidr
	virtualRoutes.mu.Lock()
	defer virtualRoutes.mu.Unlock()
	for existingCIDR, existing := range virtualRoutes.entries {
		if !existing.prefix.Overlaps(prefix) {
			continue
		}
		if existing.route == route {
			return nil
		}
		return fmt.Errorf("虚拟路由 %s 与已安装路由 %s 重叠", cidr, existingCIDR)
	}
	virtualRoutes.entries[cidr] = virtualRouteEntry{route: route, prefix: prefix}
	return nil
}

func deleteVirtualRoute(route ManagedRoute) error {
	cidr, _, err := canonicalIncludedRoute(route.CIDR)
	if err != nil {
		return err
	}
	virtualRoutes.mu.Lock()
	defer virtualRoutes.mu.Unlock()
	existing, ok := virtualRoutes.entries[cidr]
	if !ok {
		return nil
	}
	if route.Interface != "" && existing.route.Interface != route.Interface {
		return fmt.Errorf("虚拟路由 %s 属于其他对端", cidr)
	}
	delete(virtualRoutes.entries, cidr)
	return nil
}

// VirtualRouteFor returns the longest-prefix virtual managed route containing
// ip. It is used by the iOS packet bridge to map shared-LAN traffic to a peer.
func VirtualRouteFor(ip net.IP) (ManagedRoute, bool) {
	addr, ok := netip.AddrFromSlice(ip)
	if !ok {
		return ManagedRoute{}, false
	}
	addr = addr.Unmap()
	if !addr.Is4() {
		return ManagedRoute{}, false
	}
	virtualRoutes.mu.RLock()
	defer virtualRoutes.mu.RUnlock()
	bestBits := -1
	var best ManagedRoute
	for _, entry := range virtualRoutes.entries {
		if entry.prefix.Contains(addr) && entry.prefix.Bits() > bestBits {
			best = entry.route
			bestBits = entry.prefix.Bits()
		}
	}
	return best, bestBits >= 0
}

// ClearVirtualRoutes removes all virtual managed routes. The embedded iOS core
// calls it after stopping so the next extension route refresh returns only the
// base virtual route.
func ClearVirtualRoutes() {
	virtualRoutes.mu.Lock()
	virtualRoutes.entries = make(map[string]virtualRouteEntry)
	virtualRoutes.mu.Unlock()
}
