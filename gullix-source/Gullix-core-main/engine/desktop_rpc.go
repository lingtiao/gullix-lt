package engine

import (
	"context"
	"core/core_grpc"
	JettyNat "core/jetty_nat"
	"core/tun"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/proto"
	"strings"
)

func (s *CoreGrpcServer) GetMyForwardServers(context.Context, *core_grpc.NullRequest) (*core_grpc.GetInfoForwardsResponse, error) {
	list := s.coreMgr.GetMyForwardServers()
	out := &core_grpc.GetInfoForwardsResponse{Success: true}
	for _, v := range list {
		out.List = append(out.List, v.DTO())
	}
	return out, nil
}
func (s *CoreGrpcServer) OpenForward(ctx context.Context, r *core_grpc.OpenForwardRequest) (*core_grpc.BaseResponse, error) {
	listenAddr, ok := JettyNat.ForwardListenAddress(r.GetListenAddr())
	if !ok {
		return nil, status.Error(codes.InvalidArgument, "请输入本机 IP 地址和端口（1–65535），IPv6 地址请用方括号括起")
	}
	info, ok := s.coreMgr.GetByName(r.TargetName)
	if !ok {
		return nil, status.Error(codes.NotFound, "设备不存在")
	}
	success, err := info.SendOpenForwardName(r.ForwardName, listenAddr)
	if err != nil {
		return nil, status.Error(codes.FailedPrecondition, err.Error())
	}
	return &core_grpc.BaseResponse{Success: success}, nil
}
func (s *CoreGrpcServer) TrustPeer(ctx context.Context, r *core_grpc.TrustPeerRequest) (*core_grpc.BaseResponse, error) {
	if err := s.coreMgr.GetConfig().TrustPeer(r.PublicKey, r.Label, r.Remove); err != nil {
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	return &core_grpc.BaseResponse{Success: true}, nil
}

func (s *CoreGrpcServer) GetPeerPermissions(_ context.Context, r *core_grpc.GetPeerPermissionsRequest) (*core_grpc.GetPeerPermissionsResponse, error) {
	cfg := s.coreMgr.GetConfig()
	permission, known := cfg.PeerPermissionSnapshot(r.GetPublicKey())
	if !known {
		return nil, status.Error(codes.NotFound, "设备尚未准入或已被屏蔽")
	}
	key := strings.ToLower(strings.TrimSpace(r.GetPublicKey()))
	response := &core_grpc.GetPeerPermissionsResponse{AccountPeer: cfg.IsAccountPeer(key)}
	if permission.TunJoin {
		response.Grants = append(response.Grants, &core_grpc.PeerPermissionGrant{Capability: JettyNat.CapabilityTunJoin})
	}
	if permission.ForwardAccess {
		response.Grants = append(response.Grants, &core_grpc.PeerPermissionGrant{Capability: JettyNat.CapabilityForwardAccess})
	} else {
		for _, grant := range permission.ForwardGrants {
			response.Grants = append(response.Grants, &core_grpc.PeerPermissionGrant{
				Capability: JettyNat.CapabilityForwardAccess,
				Network:    grant.Network,
				Protocol:   grant.Protocol,
				PortStart:  grant.PortStart,
				PortEnd:    grant.PortEnd,
			})
		}
	}
	lanGrants := make(map[string]bool)
	appendLANRouteGrant := func(network string) {
		if network == "" || lanGrants[network] {
			return
		}
		lanGrants[network] = true
		response.Grants = append(response.Grants, &core_grpc.PeerPermissionGrant{
			Capability: JettyNat.CapabilityLANRoute,
			Network:    network,
		})
	}
	if routes, _ := s.coreMgr.PeerRoutes(key); len(routes) > 0 {
		for _, route := range routes {
			response.Routes = append(response.Routes, &core_grpc.PeerAdvertisedRoute{
				Network:    route.Network,
				Authorized: route.Authorized,
				Installed:  route.Installed,
				State:      route.State,
				Detail:     route.Detail,
			})
			if route.Authorized {
				appendLANRouteGrant(route.Network)
			}
		}
	}
	if !response.AccountPeer {
		for _, network := range permission.AllowLANRoutes {
			appendLANRouteGrant(network)
		}
	}
	return response, nil
}

func (s *CoreGrpcServer) SetPeerPermission(_ context.Context, r *core_grpc.SetPeerPermissionRequest) (*core_grpc.BaseResponse, error) {
	if r == nil {
		return nil, status.Error(codes.InvalidArgument, "权限请求参数无效")
	}
	cfg := s.coreMgr.GetConfig()
	switch r.GetCapability() {
	case JettyNat.CapabilityTunJoin:
		if r.Network != "" || r.Protocol != "" || r.PortStart != 0 || r.PortEnd != 0 {
			return nil, status.Error(codes.InvalidArgument, "TUN 权限请求参数无效")
		}
		if err := cfg.SetTunPermission(r.PublicKey, !r.Remove); err != nil {
			return nil, status.Error(codes.InvalidArgument, err.Error())
		}
	case JettyNat.CapabilityForwardAccess:
		network := strings.TrimSpace(r.Network)
		protocol := strings.TrimSpace(r.Protocol)
		if network == "" && protocol == "" && r.PortStart == 0 && r.PortEnd == 0 {
			if err := cfg.SetForwardAccess(r.PublicKey, !r.Remove); err != nil {
				return nil, status.Error(codes.InvalidArgument, err.Error())
			}
		} else {
			grant, err := JettyNat.NormalizeForwardGrant(network, protocol, r.PortStart, r.PortEnd)
			if err != nil {
				return nil, status.Error(codes.InvalidArgument, err.Error())
			}
			if err := cfg.SetForwardGrant(r.PublicKey, grant, r.Remove); err != nil {
				return nil, status.Error(codes.InvalidArgument, err.Error())
			}
		}
	case JettyNat.CapabilityLANRoute:
		if strings.TrimSpace(r.Protocol) != "" || r.PortStart != 0 || r.PortEnd != 0 || strings.TrimSpace(r.Network) == "" {
			return nil, status.Error(codes.InvalidArgument, "局域网路由权限需要且仅需要 Network CIDR")
		}
		if err := cfg.SetLANRoutePermission(r.PublicKey, r.Network, !r.Remove); err != nil {
			return nil, status.Error(codes.InvalidArgument, err.Error())
		}
	default:
		return nil, status.Error(codes.InvalidArgument, "不支持的能力")
	}
	cfg.EnforcePeerPermissions(r.PublicKey)
	s.coreMgr.ReconcilePeerRoutes(r.PublicKey)
	return &core_grpc.BaseResponse{Success: true}, nil
}

func (s *CoreGrpcServer) GetRouteSettings(context.Context, *core_grpc.NullRequest) (*core_grpc.RouteSettings, error) {
	settings := JettyNat.DefaultRouteSettings()
	if s.coreMgr != nil {
		settings = s.coreMgr.GetRouteSettings()
	}
	return &core_grpc.RouteSettings{
		SharedLANs: append([]string(nil), settings.SharedLANs...),
		AutoRoute:  settings.AutoRoute,
	}, nil
}

func (s *CoreGrpcServer) SetRouteSettings(_ context.Context, r *core_grpc.RouteSettings) (*core_grpc.BaseResponse, error) {
	if r == nil {
		return nil, status.Error(codes.InvalidArgument, "缺少路由配置")
	}
	if s.coreMgr == nil {
		return nil, status.Error(codes.Unavailable, "核心未运行")
	}
	if err := s.coreMgr.SetRouteSettings(JettyNat.RouteSettings{
		SharedLANs: append([]string(nil), r.GetSharedLANs()...),
		AutoRoute:  r.GetAutoRoute(),
	}); err != nil {
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	return &core_grpc.BaseResponse{Success: true, Message: "路由配置已保存并生效"}, nil
}

func (s *CoreGrpcServer) GetRouteStatus(context.Context, *core_grpc.NullRequest) (*core_grpc.RouteStatusResponse, error) {
	response := &core_grpc.RouteStatusResponse{}
	settings := JettyNat.DefaultRouteSettings()
	tunActive, tunIface, tunIP := false, "", ""
	var entries []JettyNat.RouteStatusEntry
	if s.coreMgr != nil {
		settings = s.coreMgr.GetRouteSettings()
		entries = s.coreMgr.RouteStatus()
		tunActive, tunIface, tunIP = s.coreMgr.LocalTunStatus()
	}
	response.Settings = &core_grpc.RouteSettings{
		SharedLANs: append([]string(nil), settings.SharedLANs...),
		AutoRoute:  settings.AutoRoute,
	}
	response.TunActive = tunActive
	response.TunInterface = tunIface
	response.TunLocalIP = tunIP
	for _, entry := range entries {
		response.Routes = append(response.Routes, &core_grpc.RouteStatusEntry{
			PublicKey:  entry.PublicKey,
			PeerName:   entry.PeerName,
			Network:    entry.Network,
			GatewayIP:  entry.GatewayIP,
			Interface:  entry.Interface,
			Authorized: entry.Authorized,
			Installed:  entry.Installed,
			State:      entry.State,
			Detail:     entry.Detail,
			UpdatedAt:  entry.UpdatedAt,
		})
	}
	return response, nil
}

func (s *CoreGrpcServer) GetForwardBlockedAddresses(context.Context, *core_grpc.NullRequest) (*core_grpc.ForwardBlockedAddresses, error) {
	return &core_grpc.ForwardBlockedAddresses{Addresses: s.coreMgr.GetConfig().GetForwardBlockedAddresses()}, nil
}

func (s *CoreGrpcServer) SetForwardBlockedAddresses(_ context.Context, r *core_grpc.ForwardBlockedAddresses) (*core_grpc.BaseResponse, error) {
	if err := s.coreMgr.GetConfig().SetForwardBlockedAddresses(r.GetAddresses()); err != nil {
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	return &core_grpc.BaseResponse{Success: true}, nil
}

func (s *CoreGrpcServer) UpdateConfig(ctx context.Context, r *core_grpc.UpdateConfigRequest) (*core_grpc.BaseResponse, error) {
	if r.Data == nil {
		return nil, status.Error(codes.InvalidArgument, "缺少配置")
	}
	// Permit only the display name and the explicit TUN consent switch.
	current := s.coreMgr.GetConfig().DTO()
	candidate := proto.Clone(r.Data).(*core_grpc.AppConfigDTO)
	candidateName := candidate.Name
	candidate.Name = current.Name
	candidate.TunOn = current.TunOn
	defer func() { candidate.Name = candidateName }()
	if !proto.Equal(candidate, current) {
		return nil, status.Error(codes.InvalidArgument, "仅支持修改设备名称和 TUN 组网开关；其他字段不可修改")
	}
	if r.Data.TunOn && (!current.TunOn || !tun.Ready()) {
		if err := tun.CheckPermission(ctx); err != nil {
			return nil, status.Error(codes.FailedPrecondition, err.Error())
		}
	}
	on := r.Data.TunOn
	savedName := candidateName
	if savedName == current.Name {
		savedName = ""
	} // Preserve a rename awaiting restart.
	if err := JettyNat.SaveDesktopSettings(savedName, &on); err != nil {
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	if on != current.TunOn || on {
		s.coreMgr.ApplyTunEnabled(on)
	}
	return &core_grpc.BaseResponse{Success: true, Message: "TUN 开关已生效；名称修改在重启核心后生效"}, nil
}
