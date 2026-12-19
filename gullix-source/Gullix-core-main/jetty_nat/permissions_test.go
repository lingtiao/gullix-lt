package JettyNat

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

func TestAdmittedPeerDefaultsAndTUNOverride(t *testing.T) {
	t.Chdir(t.TempDir())
	trusted := strings.Repeat("ab", 32)
	account := strings.Repeat("ef", 32)
	unknown := strings.Repeat("cd", 32)
	cfg := &AppConfig{
		Whitelist:         map[string]string{trusted: "trusted"},
		accountPeers:      map[string]string{account: "account peer"},
		accountPeersUntil: time.Now().Add(time.Minute),
	}
	service := &ForwardServer{Name: "published", LAddr: "127.0.0.1:8080", Proto: "tcp"}
	m := &NatInfoManager{Config: cfg, ForwardServer: map[string]*ForwardServer{service.Name: service}}
	forward := &Forward{Name: service.Name, Info: ForwardInfo{LAddr: service.LAddr, RAddr: "127.0.0.1:15000", Proto: service.Proto}, requested: true}
	permission, known := cfg.PeerPermissionSnapshot(trusted)
	if !known || permission.TunJoin || permission.ForwardAccess ||
		cfg.AllowsTunJoin(trusted) || cfg.AllowsForwardAccess(trusted) || cfg.allowsForwardListen(trusted, forward) {
		t.Fatal("manually trusted peers should default to no TUN or service access")
	}
	permission, known = cfg.PeerPermissionSnapshot(account)
	if !known || !permission.TunJoin || !permission.ForwardAccess || !m.allowsForwardDial(account, forward) || !cfg.allowsForwardListen(account, forward) {
		t.Fatal("same-account peers should keep default feature access")
	}
	if cfg.AllowsTunJoin(unknown) || m.allowsForwardDial(unknown, forward) || cfg.allowsForwardListen(unknown, forward) {
		t.Fatal("unknown peer had feature access")
	}
	if err := cfg.SetTunPermission(trusted, true); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadPeerPermissions(PeerPermissionsPath)
	if err != nil || !loaded[trusted].AllowTun {
		t.Fatalf("TUN grant was not persisted: %v, %v", loaded, err)
	}
	if !cfg.AllowsTunJoin(trusted) || cfg.AllowsForwardAccess(trusted) {
		t.Fatal("TUN grant should not grant service access")
	}
	if err := cfg.SetForwardAccess(trusted, true); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsForwardAccess(trusted) || !cfg.allowsForwardListen(trusted, forward) {
		t.Fatal("service grant was not applied")
	}
	if err := cfg.SetTunPermission(trusted, false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsTunJoin(trusted) || !cfg.AllowsForwardAccess(trusted) {
		t.Fatal("TUN revocation should leave service access available")
	}
	if err := cfg.SetTunPermission(account, false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsTunJoin(account) || !cfg.AllowsForwardAccess(account) {
		t.Fatal("same-account TUN revocation should leave service access available")
	}
	cfg.accountPeersUntil = time.Now().Add(-time.Second)
	if cfg.AllowsTunJoin(account) || m.allowsForwardDial(account, forward) || cfg.allowsForwardListen(account, forward) {
		t.Fatal("expired account trust retained feature permissions")
	}
}

func TestTemporarilyAdmittedPeerDefaultsToNoFeatureAccess(t *testing.T) {
	t.Chdir(t.TempDir())
	key := strings.Repeat("ab", 32)
	authorized := make(chan struct{})
	close(authorized)
	peer := &Info{PublicKey: key, ctx: context.Background(), authorized: authorized, approvedOnce: true}
	cfg := &AppConfig{Common: CommonConfig{WhiteListMode: true}}
	oldManager := NatInfoMgr
	NatInfoMgr = &NatInfoManager{Config: cfg, jetty: map[string]*Info{key: peer}}
	t.Cleanup(func() { NatInfoMgr = oldManager })
	if cfg.AllowsTunJoin(key) || !cfg.allowsPeerFeatures(key) {
		t.Fatal("temporarily admitted peers should be denied TUN by default")
	}
	if err := cfg.SetTunPermission(key, true); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsTunJoin(key) {
		t.Fatal("TUN grant should apply to temporary approvals")
	}
}

func TestLegacyPeerPermissionsKeepTUNOverride(t *testing.T) {
	key := strings.Repeat("ab", 32)
	path := filepath.Join(t.TempDir(), "peer-permissions.json")
	oldPermissions := `{"` + key + `":{"tun_join":true,"deny_account_tun":true,"deny_account_forward":true,"forward_listen":[{"network":"127.0.0.0/8","protocol":"tcp","port_start":8080,"port_end":8080}]}}`
	if err := os.WriteFile(path, []byte(oldPermissions), 0600); err != nil {
		t.Fatal(err)
	}
	permissions, err := LoadPeerPermissions(path)
	if err != nil {
		t.Fatal(err)
	}
	cfg := &AppConfig{Whitelist: map[string]string{key: "trusted"}, PeerPermissions: permissions}
	if cfg.AllowsTunJoin(key) || !cfg.allowsPeerFeatures(key) {
		t.Fatal("legacy TUN denial should remain in effect independently of forwarding")
	}
}

func TestForwardRequestRequiresMatchingLocalAddress(t *testing.T) {
	peer := &Info{}
	request := peer.registerForwardRequest("service", "127.0.0.1:15000")
	if request == nil || peer.registerForwardRequest("service", "127.0.0.1:15000") != nil {
		t.Fatal("expected only one pending request for the service")
	}
	if peer.takeForwardRequest("service", "127.0.0.1:15001") || peer.takeForwardRequest("other", "127.0.0.1:15000") {
		t.Fatal("unrequested listeners matched")
	}
	if !peer.takeForwardRequest("service", "127.0.0.1:15000") || peer.takeForwardRequest("service", "127.0.0.1:15000") {
		t.Fatal("a matching request must be consumed once")
	}
}

func TestForwardBlockedAddressesApplyToPublishedTargetsAndPersist(t *testing.T) {
	key := strings.Repeat("ab", 32)
	configPath := filepath.Join(t.TempDir(), "core.ini")
	cfg := &AppConfig{
		Whitelist:       map[string]string{key: "trusted"},
		PeerPermissions: map[string]PeerPermission{key: {AllowForward: true}},
	}
	if err := cfg.loadForwardBlockedAddresses(configPath); err != nil {
		t.Fatal(err)
	}
	service := &ForwardServer{Name: "published", LAddr: "10.20.1.10:443", Proto: "tcp"}
	forward := &Forward{Name: service.Name, Info: ForwardInfo{LAddr: service.LAddr, RAddr: "127.0.0.1:15000", Proto: service.Proto}}
	connContext, cancel := context.WithCancel(context.Background())
	defer cancel()
	forward.cancel = cancel
	peer := &Info{Forwards: map[string]*Forward{forward.Name: forward}}
	m := &NatInfoManager{Config: cfg, ForwardServer: map[string]*ForwardServer{service.Name: service}, jetty: map[string]*Info{key: peer}}
	oldManager := NatInfoMgr
	NatInfoMgr = m
	t.Cleanup(func() { NatInfoMgr = oldManager })
	if !m.allowsForwardDial(key, forward) {
		t.Fatal("the published destination should be available with an empty policy")
	}
	unpublished := &Forward{Name: service.Name, Info: ForwardInfo{LAddr: "10.20.1.10:444", Proto: service.Proto}}
	if m.allowsForwardDial(key, unpublished) {
		t.Fatal("an unpublished destination should be rejected")
	}
	if err := cfg.SetForwardBlockedAddresses([]string{" 10.20.1.2/16 ", "::ffff:10.20.0.0/112", "fd00::1"}); err != nil {
		t.Fatal(err)
	}
	if m.allowsForwardDial(key, forward) || connContext.Err() == nil {
		t.Fatal("the address policy should reject and stop active mappings")
	}
	for _, blocked := range []string{"10.20.2.10:8000", "[::ffff:10.20.2.10]:9000", "[fd00::1]:9000"} {
		if cfg.forwardTargetAllowed(blocked) {
			t.Errorf("target matched the deny list: %s", blocked)
		}
	}
	if !cfg.forwardTargetAllowed("[fd00::2]:9000") || !cfg.forwardTargetAllowed(forward.Info.RAddr) {
		t.Fatal("unrelated addresses must stay available")
	}
	if err := cfg.SetForwardBlockedAddresses([]string{"10.21.0.0/16", "not-an-address"}); err == nil {
		t.Fatal("malformed update was accepted")
	}
	reloaded := &AppConfig{}
	if err := reloaded.loadForwardBlockedAddresses(configPath); err != nil {
		t.Fatal(err)
	}
	want := []string{"10.20.0.0/16", "fd00::1"}
	if !slices.Equal(cfg.GetForwardBlockedAddresses(), want) || !slices.Equal(reloaded.GetForwardBlockedAddresses(), want) {
		t.Fatal("the address policy was not normalized and persisted atomically")
	}
	if err := cfg.SetForwardBlockedAddresses(nil); err != nil {
		t.Fatal(err)
	}
	if !m.allowsForwardDial(key, forward) {
		t.Fatal("clearing the policy should allow fresh mappings")
	}
}

func TestForwardBlockedAddressesCoverUnspecifiedDialTargets(t *testing.T) {
	cfg := &AppConfig{}
	for _, test := range []struct {
		address string
		targets []string
	}{
		{address: "127.0.0.1", targets: []string{"0.0.0.0:80", "[::]:80"}},
		{address: "::1", targets: []string{"[::]:80"}},
		{address: "0.0.0.0", targets: []string{"0.0.0.0:80"}},
	} {
		prefixes, err := forwardAddressPrefixes([]string{test.address})
		if err != nil {
			t.Fatal(err)
		}
		cfg.forwardBlockedAddresses = prefixes
		for _, target := range test.targets {
			if cfg.forwardTargetAllowed(target) {
				t.Errorf("%s should block %s", test.address, target)
			}
		}
	}
}
