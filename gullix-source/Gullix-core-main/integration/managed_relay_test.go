package integration

import (
	"context"
	pb "core/core_grpc"
	"core/relaypolicy"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"gopkg.in/ini.v1"
)

// Run a transfer through the managed lighthouse's real UDP data path. A small
// server-defined policy makes it possible to verify throttling on loopback.
func TestManagedLighthouseRelayMetersDatagrams(t *testing.T) {
	binary := os.Getenv("GULLIX_TEST_BINARY")
	if binary == "" {
		t.Skip("set GULLIX_TEST_BINARY for process integration")
	}
	const serverRate = 64 * 1024
	var used atomic.Int64
	var granted atomic.Bool
	credential := strings.Repeat("b", 64)
	source := startNode(t, binary, "managed-source")
	target := startNode(t, binary, "managed-target")
	registry := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer "+credential {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		switch r.URL.Path {
		case "/api/lighthouse/cluster":
			_ = json.NewEncoder(w).Encode(map[string]any{"sites": []relaypolicy.Site{{PublicKey: r.Header.Get("X-Gullix-Lighthouse"), Address: "127.0.0.1:5504", ManagedRelay: true}}})
		case "/api/relay/lease":
			var req relaypolicy.LeaseRequest
			if json.NewDecoder(r.Body).Decode(&req) != nil || req.SourceKey != source.pub || req.TargetKey != target.pub {
				w.WriteHeader(http.StatusForbidden)
				return
			}
			if !granted.Load() {
				w.WriteHeader(http.StatusPaymentRequired)
				return
			}
			_ = json.NewEncoder(w).Encode(relaypolicy.Lease{ID: req.ID, Bytes: relaypolicy.BlockSize, ValidForMs: 30_000, Scope: relaypolicy.Scope{ID: "account:fixture", BytesPerSecond: serverRate}})
		case "/api/relay/report":
			var report relaypolicy.Report
			if json.NewDecoder(r.Body).Decode(&report) != nil {
				w.WriteHeader(http.StatusBadRequest)
				return
			}
			used.Add(report.UsedBytes)
			_ = json.NewEncoder(w).Encode(map[string]bool{"ok": true})
		default:
			http.NotFound(w, r)
		}
	}))
	defer registry.Close()
	tokenPath := filepath.Join(t.TempDir(), "registry.key")
	if err := os.WriteFile(tokenPath, []byte(credential), 0600); err != nil {
		t.Fatal(err)
	}
	relay := startNode(t, binary, "managed-lighthouse", func(cfg *ini.File) {
		section := cfg.Section("LighthouseConfig")
		section.Key("Serve").SetValue("true")
		section.Key("ManagedRelay").SetValue("true")
		section.Key("RegistryURL").SetValue(registry.URL)
		section.Key("RegistryTokenFile").SetValue(tokenPath)
		cfg.Section("CommonConfig").Key("WhiteListMode").SetValue("false")
	})
	for _, local := range []*node{source, target} {
		label := relaypolicy.ManagedRelayLabel + "test lighthouse"
		if local == source {
			label = "relay fixture"
		} // Force the fallback instead of same-lighthouse direct discovery.
		r, err := local.api.TrustPeer(local.ctx, &pb.TrustPeerRequest{PublicKey: relay.pub, Label: label})
		must(t, r, err)
		ctx, cancel := context.WithTimeout(local.ctx, 8*time.Second)
		r, err = local.api.Connect(ctx, &pb.ConnectRequest{Target: relay.udp})
		cancel()
		must(t, r, err)
	}
	for _, pair := range [][2]*node{{source, target}, {target, source}} {
		r, err := pair[0].api.TrustPeer(pair[0].ctx, &pb.TrustPeerRequest{PublicKey: pair[1].pub, Label: "authorized peer"})
		must(t, r, err)
	}
	ctx, cancel := context.WithTimeout(source.ctx, 25*time.Second)
	defer cancel()
	request := &pb.ConnectRequest{Target: target.pub}
	if r, err := source.api.Connect(ctx, request); err == nil && r.GetSuccess() {
		t.Fatal("relay passed without allowance")
	}
	granted.Store(true)
	r, err := source.api.Connect(ctx, request)
	must(t, r, err)
	topology, err := source.api.GetLocalTopology(ctx, &pb.NullRequest{})
	if err != nil || topology.GetNodes()[source.pub].GetRelay()[target.pub] != relay.pub {
		t.Fatalf("expected managed relay path: %v", err)
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	payload := strings.Repeat("gullix", 32*1024)
	go func() {
		conn, err := listener.Accept()
		if err == nil {
			defer conn.Close()
			_, _ = io.WriteString(conn, payload)
		}
	}()
	_, port, _ := net.SplitHostPort(listener.Addr().String())
	r, err = target.api.SetNewForward(target.ctx, &pb.SetNewForwardRequest{IP: "127.0.0.1", Proto: "tcp", Ports: []string{port}})
	must(t, r, err)
	forwards, err := source.api.GetInfoForwards(ctx, &pb.GetInfoByNameRequest{Name: target.pub})
	if err != nil || len(forwards.GetList()) != 1 {
		t.Fatalf("target service unavailable over managed relay: %v", err)
	}
	grantForwardAccessBoth(t, source, target, "127.0.0.1", port, "tcp")
	address := freeTCP(t)
	r, err = source.api.OpenForward(ctx, &pb.OpenForwardRequest{TargetName: target.pub, ForwardName: forwards.GetList()[0].GetName(), ListenAddr: address})
	must(t, r, err)
	conn, err := net.DialTimeout("tcp", address, time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	_ = conn.SetReadDeadline(time.Now().Add(10 * time.Second))
	started := time.Now()
	buf := make([]byte, len(payload))
	if _, err = io.ReadFull(conn, buf); err != nil || string(buf) != payload {
		t.Fatalf("managed datagram delivery: %v", err)
	}
	elapsed := time.Since(started)
	if elapsed < 2*time.Second {
		t.Fatalf("the lighthouse rate limit did not control the transfer: %v", elapsed)
	}
	r, err = source.api.DisconnectInfoByName(ctx, &pb.GetInfoByNameRequest{Name: relay.pub})
	must(t, r, err)
	deadline := time.Now().Add(4 * time.Second)
	for used.Load() < int64(len(payload)) && time.Now().Before(deadline) {
		time.Sleep(50 * time.Millisecond)
	}
	if used.Load() < int64(len(payload)) {
		t.Fatalf("settled only %d bytes for a %d-byte payload", used.Load(), len(payload))
	}
	t.Logf("forwarded %d application bytes in %v, settled %d UDP payload bytes", len(payload), elapsed.Round(time.Millisecond), used.Load())
}
