package JettyNat

import (
	"context"
	"testing"

	"core/tun"
)

func TestTunPeersReturnsActiveSnapshotsSorted(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	canceledCtx, canceledCancel := context.WithCancel(context.Background())
	canceledCancel()

	devA := tun.Device(fakeManagedTunDevice{name: "gx-iface-a"})
	devB := tun.Device(fakeManagedTunDevice{name: "gx-iface-b"})

	alice := &Info{Name: "alice", PublicKey: "key-alice", Status: "Online"}
	alice.SetTun(Tun{
		tunAddr: "10.240.1.2", localAddr: "10.240.1.1", CIDR: "10.240.1.0/24",
		dev: &devA, ctx: ctx, cancel: cancel,
	})
	bobZ := &Info{Name: "bob", PublicKey: "key-zz", Status: "Online"}
	bobZ.SetTun(Tun{
		tunAddr: "10.240.2.2", localAddr: "10.240.2.1", CIDR: "10.240.2.0/24",
		dev: &devB, ctx: ctx, cancel: cancel,
	})
	bobA := &Info{Name: "bob", PublicKey: "key-aa", Status: "Online"}
	bobA.SetTun(Tun{
		tunAddr: "10.240.3.2", localAddr: "10.240.3.1", CIDR: "10.240.3.0/24",
		dev: &devB, ctx: ctx, cancel: cancel,
	})
	unnamedKey := "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"
	unnamed := &Info{Name: "", PublicKey: unnamedKey, Status: "Online"}
	unnamed.SetTun(Tun{
		tunAddr: "10.240.4.2", localAddr: "10.240.4.1", CIDR: "10.240.4.0/24",
		dev: &devB, ctx: ctx, cancel: cancel,
	})
	noTun := &Info{Name: "ghost", PublicKey: "key-ghost", Status: "Online"}
	canceled := &Info{Name: "closed", PublicKey: "key-closed", Status: "Online"}
	canceled.SetTun(Tun{
		tunAddr: "10.240.5.2", localAddr: "10.240.5.1", CIDR: "10.240.5.0/24",
		dev: &devB, ctx: canceledCtx, cancel: canceledCancel,
	})

	m := &NatInfoManager{Config: &AppConfig{}, jetty: map[string]*Info{
		"a": alice, "b": bobZ, "c": bobA, "d": unnamed, "e": noTun, "f": canceled,
	}}
	peers := m.TunPeers()
	if len(peers) != 4 {
		t.Fatalf("expected 4 active tun peers, got %d: %+v", len(peers), peers)
	}
	wantNames := []string{"alice", "bob", "bob", shortPeerKey(unnamedKey)}
	wantKeys := []string{"key-alice", "key-aa", "key-zz", unnamedKey}
	for i := range peers {
		if peers[i].PeerName != wantNames[i] || peers[i].PublicKey != wantKeys[i] {
			t.Fatalf("peer[%d] = %q/%q, want %q/%q", i, peers[i].PeerName, peers[i].PublicKey, wantNames[i], wantKeys[i])
		}
		if !peers[i].Active || peers[i].Interface == "" || peers[i].LocalIP == "" || peers[i].RemoteIP == "" || peers[i].CIDR == "" {
			t.Fatalf("peer[%d] missing fields: %+v", i, peers[i])
		}
	}
	if peers[0].Interface != "gx-iface-a" || peers[0].LocalIP != "10.240.1.1" || peers[0].RemoteIP != "10.240.1.2" || peers[0].CIDR != "10.240.1.0/24" {
		t.Fatalf("alice snapshot mismatch: %+v", peers[0])
	}
	if peers[3].CIDR != "10.240.4.0/24" || peers[3].PeerName != shortPeerKey(unnamedKey) {
		t.Fatalf("unnamed peer fallback mismatch: %+v", peers[3])
	}

	var nilManager *NatInfoManager
	if got := nilManager.TunPeers(); len(got) != 0 {
		t.Fatalf("nil manager must return no peers, got %+v", got)
	}
	empty := &NatInfoManager{Config: &AppConfig{}}
	if got := empty.TunPeers(); len(got) != 0 {
		t.Fatalf("empty manager must return no peers, got %+v", got)
	}
}
