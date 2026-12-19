package engine

import (
	"context"
	"strings"
	"testing"

	pb "core/core_grpc"
	JettyNat "core/jetty_nat"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

func TestRoutePermissionRPCAndDefaults(t *testing.T) {
	t.Chdir(t.TempDir())
	key := strings.Repeat("cd", 32)
	cidr := "192.168.2.0/24"
	cfg := &JettyNat.AppConfig{
		Whitelist:       map[string]string{key: "Gateway"},
		PeerPermissions: map[string]JettyNat.PeerPermission{},
	}
	server := &CoreGrpcServer{coreMgr: &JettyNat.NatInfoManager{Config: cfg}}
	ctx := context.Background()

	// lan.route requires a valid CIDR and no protocol/port filters.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{PublicKey: key, Capability: JettyNat.CapabilityLANRoute}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("lan.route without network should be InvalidArgument: %v", err)
	}
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{PublicKey: key, Capability: JettyNat.CapabilityLANRoute, Network: cidr, Protocol: "tcp"}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("lan.route with protocol should be InvalidArgument: %v", err)
	}
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{PublicKey: key, Capability: JettyNat.CapabilityLANRoute, Network: "0.0.0.0/0"}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("lan.route default CIDR should be InvalidArgument: %v", err)
	}
	// Cross-account peer needs tun.join AND an explicit lan.route grant.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{PublicKey: key, Capability: JettyNat.CapabilityLANRoute, Network: cidr}); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsLANRoute(key, cidr) {
		t.Fatal("cross-account LAN route must remain denied without tun.join")
	}
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{PublicKey: key, Capability: JettyNat.CapabilityTunJoin}); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsLANRoute(key, cidr) {
		t.Fatal("cross-account LAN route should be allowed after tun.join + lan.route")
	}
	resp, err := server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil {
		t.Fatal(err)
	}
	if resp.GetAccountPeer() {
		t.Fatal("cross-account peer must not be AccountPeer")
	}
	found := false
	for _, grant := range resp.GetGrants() {
		if grant.GetCapability() == JettyNat.CapabilityLANRoute && grant.GetNetwork() == cidr {
			found = true
		}
	}
	if !found {
		t.Fatalf("GetPeerPermissions missing lan.route grant: %+v", resp.GetGrants())
	}
	// Revocation removes the grant.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{PublicKey: key, Capability: JettyNat.CapabilityLANRoute, Network: cidr, Remove: true}); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsLANRoute(key, cidr) {
		t.Fatal("revoked LAN route grant still allowed")
	}
	resp, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil {
		t.Fatal(err)
	}
	for _, grant := range resp.GetGrants() {
		if grant.GetCapability() == JettyNat.CapabilityLANRoute {
			t.Fatalf("revoked lan.route grant still returned: %+v", grant)
		}
	}
}

func TestRouteSettingsRPCValidationAndDefaults(t *testing.T) {
	t.Chdir(t.TempDir())
	server := &CoreGrpcServer{coreMgr: &JettyNat.NatInfoManager{Config: &JettyNat.AppConfig{PeerPermissions: map[string]JettyNat.PeerPermission{}}}}
	ctx := context.Background()
	settings, err := server.GetRouteSettings(ctx, &pb.NullRequest{})
	if err != nil || !settings.GetAutoRoute() || len(settings.GetSharedLANs()) != 0 {
		t.Fatalf("default route settings: %+v %v", settings, err)
	}
	statusResp, err := server.GetRouteStatus(ctx, &pb.NullRequest{})
	if err != nil || statusResp.GetSettings() == nil || !statusResp.GetSettings().GetAutoRoute() {
		t.Fatalf("default route status: %+v %v", statusResp, err)
	}
	if _, err := server.SetRouteSettings(ctx, &pb.RouteSettings{SharedLANs: []string{"0.0.0.0/0"}, AutoRoute: true}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("default route CIDR should be InvalidArgument: %v", err)
	}
	if _, err := server.SetRouteSettings(ctx, &pb.RouteSettings{SharedLANs: []string{"10.240.1.0/24"}, AutoRoute: true}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("TUN overlapping CIDR should be InvalidArgument: %v", err)
	}
	if _, err := server.SetRouteSettings(ctx, nil); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("nil route settings should be InvalidArgument: %v", err)
	}
}
