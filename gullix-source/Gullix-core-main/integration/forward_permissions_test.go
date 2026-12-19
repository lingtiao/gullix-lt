package integration

import (
	"io"
	"net"
	"os"
	"strconv"
	"testing"
	"time"

	pb "core/core_grpc"
	JettyNat "core/jetty_nat"
)

func grantForwardAccessBoth(t *testing.T, a, b *node, targetIP, targetPort, proto string) {
	t.Helper()
	portNumber, err := strconv.ParseUint(targetPort, 10, 32)
	if err != nil {
		t.Fatal(err)
	}
	for _, pair := range []struct {
		api *node
		key string
	}{{a, b.pub}, {b, a.pub}} {
		grant := &pb.SetPeerPermissionRequest{
			PublicKey: pair.key, Capability: JettyNat.CapabilityForwardAccess,
			Network: targetIP, Protocol: proto, PortStart: uint32(portNumber), PortEnd: uint32(portNumber),
		}
		r, e := pair.api.api.SetPeerPermission(pair.api.ctx, grant)
		must(t, r, e)
	}
}

func waitOnline(t *testing.T, n *node, publicKey string) {
	t.Helper()
	for i := 0; i < 80; i++ {
		list, err := n.api.GetAllConnections(n.ctx, &pb.GetAllConnectionsRequest{})
		if err != nil {
			t.Fatal(err)
		}
		for _, peer := range list.List {
			if peer.PublicKey == publicKey && peer.Status == "Online" {
				return
			}
		}
		time.Sleep(100 * time.Millisecond)
	}
	t.Fatalf("peer %s did not become online", publicKey)
}

func TestForwardAccessRulesRealCore(t *testing.T) {
	binary := os.Getenv("GULLIX_TEST_BINARY")
	if binary == "" {
		t.Skip("set GULLIX_TEST_BINARY to run real two-process integration")
	}
	a := startNode(t, binary, "Permissions consumer")
	b := startNode(t, binary, "Permissions publisher")
	r, err := a.api.TrustPeer(a.ctx, &pb.TrustPeerRequest{PublicKey: b.pub, Label: "B"})
	must(t, r, err)
	r, err = b.api.TrustPeer(b.ctx, &pb.TrustPeerRequest{PublicKey: a.pub, Label: "A"})
	must(t, r, err)
	r, err = a.api.DirectConnect(a.ctx, &pb.DirectConnectRequest{Addr: b.udp})
	must(t, r, err)
	waitOnline(t, a, b.pub)
	waitOnline(t, b, a.pub)

	grants, err := a.api.GetPeerPermissions(a.ctx, &pb.GetPeerPermissionsRequest{PublicKey: b.pub})
	if err != nil || len(grants.GetGrants()) != 0 {
		t.Fatalf("manually trusted peer should default to no access: %v, %v", grants, err)
	}

	echo, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer echo.Close()
	go func() {
		for {
			conn, err := echo.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				_, _ = io.Copy(c, c)
			}(conn)
		}
	}()
	ip, portText, _ := net.SplitHostPort(echo.Addr().String())
	portValue, err := strconv.ParseUint(portText, 10, 32)
	if err != nil {
		t.Fatal(err)
	}
	r, err = b.api.SetNewForward(b.ctx, &pb.SetNewForwardRequest{IP: ip, Proto: "tcp", Ports: []string{portText}})
	must(t, r, err)
	services, err := a.api.GetInfoForwards(a.ctx, &pb.GetInfoByNameRequest{Name: b.pub})
	if err != nil || len(services.GetList()) != 1 {
		t.Fatalf("remote discovery: %v, %v", services, err)
	}
	service := services.List[0]

	// Default deny on the trusted cross-account peer must block OpenForward.
	blockedListen := freeTCP(t)
	if resp, err := a.api.OpenForward(a.ctx, &pb.OpenForwardRequest{
		TargetName: b.pub, ForwardName: service.Name, ListenAddr: blockedListen,
	}); err == nil && (resp == nil || resp.Success) {
		t.Fatalf("default-deny forward unexpectedly succeeded: %v", resp)
	}

	// Both sides need a matching rule (consumer permits the remote target and
	// publisher permits the remote peer to reach its published service).
	rule := &pb.SetPeerPermissionRequest{
		Capability: JettyNat.CapabilityForwardAccess,
		Network:    ip,
		Protocol:   "tcp",
		PortStart:  uint32(portValue),
		PortEnd:    uint32(portValue),
	}
	rule.PublicKey = b.pub
	r, err = a.api.SetPeerPermission(a.ctx, rule)
	must(t, r, err)
	rule.PublicKey = a.pub
	r, err = b.api.SetPeerPermission(b.ctx, rule)
	must(t, r, err)

	grants, err = a.api.GetPeerPermissions(a.ctx, &pb.GetPeerPermissionsRequest{PublicKey: b.pub})
	if err != nil || len(grants.GetGrants()) != 1 || grants.Grants[0].Capability != JettyNat.CapabilityForwardAccess ||
		grants.Grants[0].Network != ip || grants.Grants[0].Protocol != "tcp" ||
		grants.Grants[0].PortStart != uint32(portValue) || grants.Grants[0].PortEnd != uint32(portValue) {
		t.Fatalf("rule grant missing or non-normalized: %v, %v", grants, err)
	}

	listen := freeTCP(t)
	r, err = a.api.OpenForward(a.ctx, &pb.OpenForwardRequest{
		TargetName: b.pub, ForwardName: service.Name, ListenAddr: listen,
	})
	must(t, r, err)
	conn, err := net.DialTimeout("tcp", listen, 3*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	_ = conn.SetDeadline(time.Now().Add(3 * time.Second))
	if _, err := io.WriteString(conn, "rule"); err != nil {
		t.Fatal(err)
	}
	var reply [4]byte
	if _, err := io.ReadFull(conn, reply[:]); err != nil || string(reply[:]) != "rule" {
		t.Fatalf("rule-authorized forward round trip: %q, %v", reply, err)
	}
	_ = conn.Close()

	// A non-matching port must be rejected by the same rules.
	otherListen := freeTCP(t)
	otherRule := &pb.SetPeerPermissionRequest{
		PublicKey: b.pub, Capability: JettyNat.CapabilityForwardAccess,
		Network: ip, Protocol: "tcp", PortStart: uint32(portValue + 1), PortEnd: uint32(portValue + 1),
	}
	r, err = a.api.SetPeerPermission(a.ctx, otherRule)
	must(t, r, err)
	otherRule.PublicKey = a.pub
	r, err = b.api.SetPeerPermission(b.ctx, otherRule)
	must(t, r, err)
	// Removing the original rule on the publisher must deny a new OpenForward.
	remove := &pb.SetPeerPermissionRequest{
		PublicKey: a.pub, Capability: JettyNat.CapabilityForwardAccess,
		Network: ip, Protocol: "tcp", PortStart: uint32(portValue), PortEnd: uint32(portValue),
		Remove: true,
	}
	r, err = b.api.SetPeerPermission(b.ctx, remove)
	must(t, r, err)
	if resp, err := a.api.OpenForward(a.ctx, &pb.OpenForwardRequest{
		TargetName: b.pub, ForwardName: service.Name, ListenAddr: otherListen,
	}); err == nil && (resp == nil || resp.Success) {
		t.Fatalf("forward after publisher rule removal unexpectedly succeeded: %v", resp)
	}
}
