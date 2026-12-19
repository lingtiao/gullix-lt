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

func TestPeerPermissionRPCForwardGrantSemantics(t *testing.T) {
	t.Chdir(t.TempDir())
	key := strings.Repeat("ab", 32)
	cfg := &JettyNat.AppConfig{Whitelist: map[string]string{key: "trusted"}}
	server := &CoreGrpcServer{coreMgr: &JettyNat.NatInfoManager{Config: cfg}}
	ctx := context.Background()

	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityTunJoin, Protocol: "tcp",
	}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("TUN grant with filters should be rejected: %v", err)
	}

	// Empty forward.access grants full access and removes it again.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Remove: false,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err := server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 1 {
		t.Fatalf("full forward grant: %v, %v", grants, err)
	}
	grant := grants.Grants[0]
	if grant.Capability != JettyNat.CapabilityForwardAccess || grant.Network != "" || grant.Protocol != "" || grant.PortStart != 0 || grant.PortEnd != 0 {
		t.Fatalf("full grant should have empty filters: %v", grant)
	}
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Remove: true,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 0 {
		t.Fatalf("removing full forward grant: %v, %v", grants, err)
	}

	// A filtered grant is normalized; a single PortStart becomes PortStart=PortEnd.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityForwardAccess,
		Network: " 10.0.0.5/8 ", Protocol: " TCP ", PortStart: 80, PortEnd: 0,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 1 {
		t.Fatalf("rule grant: %v, %v", grants, err)
	}
	grant = grants.Grants[0]
	if grant.Capability != JettyNat.CapabilityForwardAccess || grant.Network != "10.0.0.0/8" ||
		grant.Protocol != "tcp" || grant.PortStart != 80 || grant.PortEnd != 80 {
		t.Fatalf("normalized rule grant mismatch: %v", grant)
	}

	for _, bad := range []*pb.SetPeerPermissionRequest{
		{PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Protocol: "icmp"},
		{PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Network: "10.0.0.0/33"},
		{PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, PortStart: 9000, PortEnd: 8000},
		{PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, PortStart: 65536, PortEnd: 65536},
	} {
		if _, err := server.SetPeerPermission(ctx, bad); status.Code(err) != codes.InvalidArgument {
			t.Fatalf("invalid grant should be rejected with InvalidArgument: %+v -> %v", bad, err)
		}
	}

	// Full access hides fine rules in GetPeerPermissions; disabling it shows them again.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Remove: false,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 1 || grants.Grants[0].Network != "" || grants.Grants[0].PortStart != 0 {
		t.Fatalf("full access should return only the empty grant: %v, %v", grants, err)
	}
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Remove: true,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 1 || grants.Grants[0].Network != "10.0.0.0/8" {
		t.Fatalf("stored rules should reappear after disabling full access: %v, %v", grants, err)
	}

	// TUN and rule grants coexist; deleting the rule by normalized fields works.
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityTunJoin, Remove: false,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 2 ||
		grants.Grants[0].Capability != JettyNat.CapabilityTunJoin ||
		grants.Grants[1].Capability != JettyNat.CapabilityForwardAccess {
		t.Fatalf("TUN + rule grants: %v, %v", grants, err)
	}
	if _, err := server.SetPeerPermission(ctx, &pb.SetPeerPermissionRequest{
		PublicKey: key, Capability: JettyNat.CapabilityForwardAccess, Remove: true,
		Network: "10.0.0.0/8", Protocol: "tcp", PortStart: 80, PortEnd: 80,
	}); err != nil {
		t.Fatal(err)
	}
	grants, err = server.GetPeerPermissions(ctx, &pb.GetPeerPermissionsRequest{PublicKey: key})
	if err != nil || len(grants.GetGrants()) != 1 || grants.Grants[0].Capability != JettyNat.CapabilityTunJoin {
		t.Fatalf("rule removal should leave only TUN grant: %v, %v", grants, err)
	}
}
