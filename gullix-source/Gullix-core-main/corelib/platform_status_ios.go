//go:build ios

package corelib

import "core/tun"

func platformStatus() PlatformStatus {
	info := tun.BridgeInfo()
	return PlatformStatus{
		BridgeAttached:     info.Attached,
		BridgePeers:        info.Peers,
		BridgeReadFromOS:   info.ReadFromOS,
		BridgeWroteToOS:    info.WroteToOS,
		BridgeDropped:      info.Dropped,
		BridgeProbeEchoes:  info.ProbeEchoes,
		BaseRoutes:         []string{tun.IOSVirtualRouteBase},
		IncludedRoutes:     tun.IncludedRoutes(),
		ManagedLANs:        tun.VirtualManagedRoutes(),
		RouteBackend:       RouteBackendIOS,
		RouteConflictScope: RouteConflictScopeIOS,
		RouteLimitation:    RouteLimitationIOS,
	}
}
