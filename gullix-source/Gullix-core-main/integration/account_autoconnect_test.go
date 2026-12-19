package integration

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	pb "core/core_grpc"

	"gopkg.in/ini.v1"
)

func accountPeerOnline(t *testing.T, n *node, pub string) bool {
	t.Helper()
	connections, err := n.api.GetAllConnections(n.ctx, &pb.GetAllConnectionsRequest{})
	if err != nil {
		return false
	}
	for _, peer := range connections.GetList() {
		if peer.GetPublicKey() == pub && peer.GetStatus() == "Online" {
			return true
		}
	}
	return false
}

// TestSameAccountAutoConnectWithoutClient verifies that a core running without
// any GUI client automatically connects to other devices of the same account
// once the periodic account-peers refresh reports them.
func TestSameAccountAutoConnectWithoutClient(t *testing.T) {
	binary := os.Getenv("GULLIX_TEST_BINARY")
	if binary == "" {
		t.Skip("set GULLIX_TEST_BINARY to run real two-process integration")
	}
	portal := startAccountRosterPortal(t)
	t.Setenv("GULLIX_PORTAL_URL", portal.url)

	lighthouse := startNode(t, binary, "integration-lighthouse", func(c *ini.File) {
		c.Section("LighthouseConfig").Key("Serve").SetValue("true")
		c.Section("CommonConfig").Key("WhiteListMode").SetValue("false")
		c.Section("ForwardConfig").Key("On").SetValue("false")
	})
	b := startNodeWithToken(t, binary, "AutoConnect-B", strings.Repeat("b", 64))
	portal.waitRoster(t, b.pub)

	a := startNodeWithToken(t, binary, "AutoConnect-A", strings.Repeat("a", 64))
	portal.waitRoster(t, a.pub)

	for _, n := range []*node{a, b} {
		r, e := n.api.TrustPeer(n.ctx, &pb.TrustPeerRequest{
			PublicKey: lighthouse.pub,
			Label:     "@lighthouse: integration",
		})
		must(t, r, e)
		ctx, cancel := context.WithTimeout(n.ctx, 25*time.Second)
		r, e = n.api.DirectConnect(ctx, &pb.DirectConnectRequest{Addr: lighthouse.udp})
		cancel()
		must(t, r, e)
		ready := false
		for i := 0; i < 40; i++ {
			response, e := n.api.GetInfoConnections(n.ctx, &pb.GetInfoByNameRequest{Name: lighthouse.pub})
			if e == nil && response.Success && len(response.List) == 1 && response.List[0] == n.pub {
				ready = true
				break
			}
			time.Sleep(100 * time.Millisecond)
		}
		if !ready {
			t.Fatalf("%s was not registered with the lighthouse", n.pub)
		}
	}
	// Allow the lighthouse heartbeat to mark both nodes online for discovery.
	time.Sleep(2300 * time.Millisecond)
	portal.sharePeers()

	deadline := time.Now().Add(45 * time.Second)
	reported := false
	for {
		aSeesB := accountPeerOnline(t, a, b.pub)
		bSeesA := accountPeerOnline(t, b, a.pub)
		if aSeesB && bSeesA {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("same-account peers were not auto-connected: a->b=%v b->a=%v", aSeesB, bSeesA)
		}
		if !reported && (aSeesB || bSeesA) {
			t.Logf("auto-connect progress: a->b=%v b->a=%v", aSeesB, bSeesA)
			reported = true
		}
		select {
		case <-a.done:
			t.Fatal("node A exited before auto-connect completed")
		case <-b.done:
			t.Fatal("node B exited before auto-connect completed")
		case <-time.After(250 * time.Millisecond):
		}
	}
}

type rosterPortal struct {
	url     string
	mu      sync.Mutex
	roster  map[string]string
	sharing bool
}

func (p *rosterPortal) sharePeers() {
	p.mu.Lock()
	p.sharing = true
	p.mu.Unlock()
}

func (p *rosterPortal) waitRoster(t *testing.T, pub string) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		p.mu.Lock()
		_, ok := p.roster[pub]
		p.mu.Unlock()
		if ok {
			return
		}
		time.Sleep(100 * time.Millisecond)
	}
	t.Fatalf("node %s did not query account peers", pub)
}

func startAccountRosterPortal(t *testing.T) *rosterPortal {
	t.Helper()
	p := &rosterPortal{roster: make(map[string]string)}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var request struct {
			PublicKey string `json:"publicKey"`
		}
		if err := json.NewDecoder(r.Body).Decode(&request); err != nil {
			http.Error(w, "invalid request", http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		switch r.URL.Path {
		case "/api/device/challenge":
			_ = json.NewEncoder(w).Encode(map[string]string{
				"challengeId": "test",
				"challenge":   "test",
			})
		case "/api/device/account-peers":
			p.mu.Lock()
			p.roster[request.PublicKey] = "Account peer"
			peers := map[string]string{}
			if p.sharing {
				for key, name := range p.roster {
					if key != request.PublicKey {
						peers[key] = name
					}
				}
			}
			p.mu.Unlock()
			_ = json.NewEncoder(w).Encode(peers)
		default:
			http.NotFound(w, r)
		}
	}))
	t.Cleanup(server.Close)
	p.url = server.URL
	return p
}
