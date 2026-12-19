package integration

import (
	"context"
	pb "core/core_grpc"
	"io"
	"net"
	"os"
	"testing"
	"time"
)

func TestTrustedDeviceRelayFallback(t *testing.T) {
	t.Run("public_key", func(t *testing.T) { testTrustedDeviceRelayFallback(t, false) })
	t.Run("pinned_address", func(t *testing.T) { testTrustedDeviceRelayFallback(t, true) })
}

func testTrustedDeviceRelayFallback(t *testing.T, addressMode bool) {
	binary := os.Getenv("GULLIX_TEST_BINARY")
	if binary == "" {
		t.Skip("set GULLIX_TEST_BINARY for process integration")
	}
	source := startNode(t, binary, "relay-source")
	relay := startNode(t, binary, "relay-peer")
	target := startNode(t, binary, "relay-target")
	for _, pair := range [][2]*node{{source, relay}, {source, target}, {relay, target}} {
		for _, order := range [][2]*node{pair, {pair[1], pair[0]}} {
			r, err := order[0].api.TrustPeer(order[0].ctx, &pb.TrustPeerRequest{PublicKey: order[1].pub, Label: "relay fixture"})
			must(t, r, err)
		}
	}
	for _, pair := range [][2]*node{{source, relay}, {relay, target}} {
		ctx, cancel := context.WithTimeout(pair[0].ctx, 8*time.Second)
		r, err := pair[0].api.Connect(ctx, &pb.ConnectRequest{Target: pair[1].udp})
		cancel()
		must(t, r, err)
	}
	ctx, cancel := context.WithTimeout(source.ctx, 25*time.Second)
	defer cancel()
	view, err := source.api.GetViewInfo(ctx, &pb.NullRequest{})
	if err != nil || !view.GetSupportsPinnedAddressFallback() {
		t.Fatalf("new core must advertise authenticated address fallback: %v", err)
	}
	request := &pb.ConnectRequest{Target: target.pub}
	if addressMode {
		// Answering at the entered IP does not authorize the wrong device.
		request = &pb.ConnectRequest{Target: relay.udp, ExpectedPeerKey: target.pub}
	}
	r, err := source.api.Connect(ctx, request)
	must(t, r, err)
	graph, err := source.api.GetLocalTopology(ctx, &pb.NullRequest{})
	if err != nil || graph.GetNodes()[source.pub].GetRelay()[target.pub] != relay.pub {
		t.Fatalf("expected fallback through the authorized relay: %v", err)
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	go func() {
		conn, err := listener.Accept()
		if err == nil {
			defer conn.Close()
			_, _ = conn.Write([]byte("relay-data"))
		}
	}()
	_, port, _ := net.SplitHostPort(listener.Addr().String())
	r, err = target.api.SetNewForward(target.ctx, &pb.SetNewForwardRequest{IP: "127.0.0.1", Proto: "tcp", Ports: []string{port}})
	must(t, r, err)
	services, err := source.api.GetInfoForwards(ctx, &pb.GetInfoByNameRequest{Name: target.pub})
	if err != nil || len(services.GetList()) != 1 {
		t.Fatalf("target service unavailable over relay: %v", err)
	}
	grantForwardAccessBoth(t, source, target, "127.0.0.1", port, "tcp")
	address := freeTCP(t)
	r, err = source.api.OpenForward(ctx, &pb.OpenForwardRequest{TargetName: target.pub, ForwardName: services.GetList()[0].GetName(), ListenAddr: address})
	must(t, r, err)
	conn, err := net.DialTimeout("tcp", address, time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
	buf := make([]byte, len("relay-data"))
	if _, err := io.ReadFull(conn, buf); err != nil || string(buf) != "relay-data" {
		t.Fatalf("relay data round trip failed: %v", err)
	}
	r, err = source.api.DisconnectInfoByName(ctx, &pb.GetInfoByNameRequest{Name: relay.pub})
	must(t, r, err)
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		connections, err := source.api.GetAllConnections(ctx, &pb.GetAllConnectionsRequest{})
		if err != nil {
			t.Fatal(err)
		}
		online := false
		for _, peer := range connections.GetList() {
			online = online || (peer.GetPublicKey() == target.pub && peer.GetStatus() == "Online")
		}
		if !online {
			return
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatal("relay dependency failed to disconnect the target")
}
