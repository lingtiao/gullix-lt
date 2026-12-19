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

func forwardPermissionFixture(t *testing.T) (*AppConfig, *NatInfoManager, string, string, *Forward) {
	t.Helper()
	t.Chdir(t.TempDir())
	account := strings.Repeat("ef", 32)
	trusted := strings.Repeat("ab", 32)
	cfg := &AppConfig{
		Whitelist:         map[string]string{trusted: "trusted"},
		accountPeers:      map[string]string{account: "account peer"},
		accountPeersUntil: time.Now().Add(time.Hour),
	}
	service := &ForwardServer{Name: "published", LAddr: "10.20.1.10:8080", Proto: "tcp"}
	forward := &Forward{
		Name:      service.Name,
		Info:      ForwardInfo{LAddr: service.LAddr, RAddr: "127.0.0.1:15000", Proto: service.Proto},
		requested: true,
	}
	m := &NatInfoManager{
		Config:        cfg,
		ForwardServer: map[string]*ForwardServer{service.Name: service},
	}
	return cfg, m, account, trusted, forward
}

func TestForwardGrantsDefaultPoliciesAndRuleMatching(t *testing.T) {
	cfg, m, account, trusted, forward := forwardPermissionFixture(t)
	// Same-account devices are allowed everything by default.
	if !cfg.AllowsForwardAccess(account) || !cfg.allowsForwardListen(account, forward) || !m.allowsForwardDial(account, forward) {
		t.Fatal("same-account peers should allow all published services by default")
	}
	// Manually trusted peers are denied by default on both permission checks.
	if cfg.AllowsForwardAccess(trusted) || cfg.allowsForwardListen(trusted, forward) || m.allowsForwardDial(trusted, forward) {
		t.Fatal("manually trusted peers should be denied published services by default")
	}
	// Turning off full access for a same-account peer falls back to deny-all.
	if err := cfg.SetForwardAccess(account, false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsForwardAccess(account) || cfg.allowsForwardListen(account, forward) || m.allowsForwardDial(account, forward) {
		t.Fatal("disabling full access should switch the account peer to deny-by-default")
	}
	// A fine-grained rule re-allows only the matching target.
	grant, err := NormalizeForwardGrant("10.20.0.0/16", "tcp", 8080, 0)
	if err != nil {
		t.Fatal(err)
	}
	if grant.PortStart != 8080 || grant.PortEnd != 8080 {
		t.Fatalf("single port should normalize to both bounds: %+v", grant)
	}
	if err := cfg.SetForwardGrant(account, grant, false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsForwardAccess(account) {
		t.Fatal("a rule grant must not report full access")
	}
	if !cfg.allowsForwardListen(account, forward) || !m.allowsForwardDial(account, forward) {
		t.Fatal("matching rule should allow the published target")
	}
	if cfg.AllowsForwardTarget(account, "10.21.2.10:8080", "tcp") {
		t.Fatal("address outside the rule CIDR must be denied")
	}
	if cfg.AllowsForwardTarget(account, "10.20.1.10:8081", "tcp") {
		t.Fatal("port outside the rule must be denied")
	}
	if cfg.AllowsForwardTarget(account, "10.20.1.10:8080", "udp") {
		t.Fatal("protocol mismatch must be denied")
	}
	// A second rule is OR-combined with the first.
	udpRule, err := NormalizeForwardGrant("10.20.1.10", "udp", 0, 0)
	if err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardGrant(account, udpRule, false); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsForwardTarget(account, "10.20.1.10:53", "udp") {
		t.Fatal("second rule should be OR-combined")
	}
	if !cfg.AllowsForwardTarget(account, "10.20.1.10:5353", "udp") {
		t.Fatal("unused ports of an address-only rule should match")
	}
	// Wildcard protocol/port rule and IPv6 CIDR rule.
	v6Rule, err := NormalizeForwardGrant("fd00::/8", "", 0, 0)
	if err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardGrant(trusted, v6Rule, false); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsForwardTarget(trusted, "[fd00::5]:443", "tcp") || !cfg.AllowsForwardTarget(trusted, "[fd00::6]:5353", "udp") {
		t.Fatal("IPv6 CIDR rule with wildcard protocol/port should match")
	}
	if cfg.AllowsForwardTarget(trusted, "[fe80::1]:443", "tcp") {
		t.Fatal("IPv6 address outside the rule must be denied")
	}
	// Full allow keeps fine rules in storage and restores them when disabled.
	snapshot, known := cfg.PeerPermissionSnapshot(account)
	if !known || snapshot.ForwardAccess || len(snapshot.ForwardGrants) != 2 {
		t.Fatalf("unexpected snapshot for rule-only permission: %+v known=%v", snapshot, known)
	}
	if err := cfg.SetForwardAccess(account, true); err != nil {
		t.Fatal(err)
	}
	snapshot, _ = cfg.PeerPermissionSnapshot(account)
	if !snapshot.ForwardAccess || len(snapshot.ForwardGrants) != 2 {
		t.Fatal("enabling full access should keep stored rules")
	}
	if err := cfg.SetForwardAccess(account, false); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsForwardTarget(account, "10.20.1.10:8080", "tcp") {
		t.Fatal("disabling full access should re-enable existing rules")
	}
	// Removing a rule revokes it immediately.
	if err := cfg.SetForwardGrant(account, grant, true); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsForwardTarget(account, "10.20.1.10:8080", "tcp") {
		t.Fatal("removed rule must no longer allow access")
	}
	if !cfg.AllowsForwardTarget(account, "10.20.1.10:53", "udp") {
		t.Fatal("unrelated remaining rule should still apply")
	}
}

func TestForwardGrantNormalizationValidationAndPersistence(t *testing.T) {
	t.Chdir(t.TempDir())
	cases := []struct {
		network, protocol string
		start, end        uint32
		want              ForwardGrant
	}{
		{" 10.20.1.5/16 ", " TCP ", 0, 8080, ForwardGrant{Network: "10.20.0.0/16", Protocol: "tcp", PortStart: 8080, PortEnd: 8080}},
		{"::ffff:10.20.0.0/112", "Udp", 8000, 0, ForwardGrant{Network: "10.20.0.0/16", Protocol: "udp", PortStart: 8000, PortEnd: 8000}},
		{"fd00::1", "", 1000, 2000, ForwardGrant{Network: "fd00::1", Protocol: "", PortStart: 1000, PortEnd: 2000}},
		{"", "", 0, 0, ForwardGrant{}},
	}
	for _, tc := range cases {
		got, err := NormalizeForwardGrant(tc.network, tc.protocol, tc.start, tc.end)
		if err != nil || got != tc.want {
			t.Fatalf("NormalizeForwardGrant(%q,%q,%d,%d) = %+v, %v; want %+v", tc.network, tc.protocol, tc.start, tc.end, got, err, tc.want)
		}
	}
	for _, bad := range []struct {
		network, protocol string
		start, end        uint32
	}{
		{"10.0.0.0/33", "tcp", 0, 0},
		{"fe80::1%eth0", "tcp", 0, 0},
		{"not-an-address", "tcp", 0, 0},
		{"", "icmp", 0, 0},
		{"", "tcp", 9000, 8000},
		{"", "tcp", 65536, 65536},
	} {
		if _, err := NormalizeForwardGrant(bad.network, bad.protocol, bad.start, bad.end); err == nil {
			t.Fatalf("invalid grant accepted: %+v", bad)
		}
	}

	// Persist, reload and verify compatibility with legacy JSON fields.
	key := strings.Repeat("ab", 32)
	cfg := &AppConfig{Whitelist: map[string]string{key: "trusted"}}
	rule, _ := NormalizeForwardGrant("10.0.0.0/8", "tcp", 443, 443)
	if err := cfg.SetForwardGrant(key, rule, false); err != nil {
		t.Fatal(err)
	}
	loaded, err := LoadPeerPermissions(PeerPermissionsPath)
	if err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(loaded[key].ForwardGrants, []ForwardGrant{rule}) {
		t.Fatalf("forward grants were not persisted: %+v", loaded[key])
	}
	reloaded := &AppConfig{Whitelist: map[string]string{key: "trusted"}, PeerPermissions: loaded}
	if !reloaded.AllowsForwardTarget(key, "10.1.2.3:443", "tcp") {
		t.Fatal("reloaded forward grant did not match")
	}
	if err := reloaded.SetForwardGrant(key, rule, true); err != nil {
		t.Fatal(err)
	}
	loaded, err = LoadPeerPermissions(PeerPermissionsPath)
	if err != nil || len(loaded[key].ForwardGrants) != 0 {
		t.Fatalf("removed rule was not persisted: %+v, %v", loaded[key], err)
	}

	legacyPath := filepath.Join(t.TempDir(), "legacy.json")
	legacy := `{"` + key + `":{"deny_account_tun":true,"deny_account_forward":true,"allow_tun":false,"allow_forward":false}}`
	if err := os.WriteFile(legacyPath, []byte(legacy), 0600); err != nil {
		t.Fatal(err)
	}
	legacyPermissions, err := LoadPeerPermissions(legacyPath)
	if err != nil {
		t.Fatal(err)
	}
	if !legacyPermissions[key].DenyAccountTUN || !legacyPermissions[key].DenyAccountForward || len(legacyPermissions[key].ForwardGrants) != 0 {
		t.Fatalf("legacy permission fields not preserved: %+v", legacyPermissions[key])
	}
}

func TestForwardGrantLimitAndDuplicates(t *testing.T) {
	cfg, _, account, _, _ := forwardPermissionFixture(t)
	if err := cfg.SetForwardAccess(account, false); err != nil {
		t.Fatal(err)
	}
	first, _ := NormalizeForwardGrant("", "tcp", 1000, 1000)
	if err := cfg.SetForwardGrant(account, first, false); err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardGrant(account, first, false); err != nil {
		t.Fatal(err)
	}
	if got := len(cfg.PeerPermissions[account].ForwardGrants); got != 1 {
		t.Fatalf("duplicate grant should be ignored, got %d rules", got)
	}
	for i := 0; i < MaxForwardGrantsPerPeer-1; i++ {
		grant, _ := NormalizeForwardGrant("", "tcp", uint32(1001+i), uint32(1001+i))
		if err := cfg.SetForwardGrant(account, grant, false); err != nil {
			t.Fatalf("rule %d failed: %v", i, err)
		}
	}
	extra, _ := NormalizeForwardGrant("", "udp", 9999, 9999)
	if err := cfg.SetForwardGrant(account, extra, false); err == nil || !strings.Contains(err.Error(), "64") {
		t.Fatalf("expected rule limit error, got %v", err)
	}
	if err := cfg.SetForwardGrant(account, first, true); err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardGrant(account, extra, false); err != nil {
		t.Fatalf("adding after removing a rule should succeed: %v", err)
	}
}

func TestForwardBlockedAddressOverridesForwardGrants(t *testing.T) {
	cfg, m, account, trusted, forward := forwardPermissionFixture(t)
	if err := cfg.SetForwardAccess(account, false); err != nil {
		t.Fatal(err)
	}
	rule, _ := NormalizeForwardGrant("10.20.0.0/16", "tcp", 8080, 8080)
	if err := cfg.SetForwardGrant(account, rule, false); err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardGrant(trusted, rule, false); err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardAccess(trusted, true); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsForwardTarget(account, forward.Info.LAddr, forward.Info.Proto) {
		t.Fatal("rule should allow before blocking")
	}
	if err := cfg.SetForwardBlockedAddresses([]string{"10.20.1.0/24"}); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{account, trusted} {
		if cfg.AllowsForwardTarget(key, forward.Info.LAddr, forward.Info.Proto) ||
			cfg.allowsForwardListen(key, forward) || m.allowsForwardDial(key, forward) {
			t.Fatalf("global blocked target must override grants for %s", key)
		}
	}
	if err := cfg.SetForwardBlockedAddresses(nil); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsForwardTarget(account, forward.Info.LAddr, forward.Info.Proto) ||
		!cfg.AllowsForwardTarget(trusted, forward.Info.LAddr, forward.Info.Proto) {
		t.Fatal("clearing the global blocklist should restore rule-based access")
	}
}

func TestEnforcePeerPermissionsStopsOnlyDisallowedForwards(t *testing.T) {
	cfg, m, _, trusted, _ := forwardPermissionFixture(t)
	other := strings.Repeat("cd", 32)
	cfg.Whitelist[other] = "other"
	if err := cfg.SetForwardAccess(trusted, false); err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetForwardAccess(other, true); err != nil {
		t.Fatal(err)
	}
	rule, _ := NormalizeForwardGrant("10.20.1.0/24", "tcp", 8080, 8080)
	if err := cfg.SetForwardGrant(trusted, rule, false); err != nil {
		t.Fatal(err)
	}
	service := m.ForwardServer["published"]
	makePeer := func(key string) (*Info, *Forward, context.Context) {
		ctx, cancel := context.WithCancel(context.Background())
		peer := &Info{PublicKey: key}
		forward := &Forward{
			Target:    peer,
			Name:      service.Name,
			Master:    true,
			Info:      ForwardInfo{LAddr: service.LAddr, RAddr: "127.0.0.1:15000", Proto: service.Proto},
			requested: true,
			cancel:    cancel,
			ctx:       ctx,
		}
		peer.Forwards = map[string]*Forward{forward.Name: forward}
		return peer, forward, ctx
	}
	trustedPeer, trustedForward, trustedCtx := makePeer(trusted)
	otherPeer, otherForward, otherCtx := makePeer(other)
	m.jetty = map[string]*Info{trusted: trustedPeer, other: otherPeer}
	oldManager := NatInfoMgr
	NatInfoMgr = m
	t.Cleanup(func() { NatInfoMgr = oldManager })

	// Rule still matches: enforcement must leave the forward running.
	cfg.EnforcePeerPermissions(trusted)
	if trustedCtx.Err() != nil {
		t.Fatal("matching rule should keep the active forward")
	}
	// Deleting the rule immediately stops the existing forward of that peer only.
	if err := cfg.SetForwardGrant(trusted, rule, true); err != nil {
		t.Fatal(err)
	}
	cfg.EnforcePeerPermissions(trusted)
	if trustedCtx.Err() == nil || trustedForward.cancel == nil {
		t.Fatal("removing the rule should stop the existing forward")
	}
	if otherCtx.Err() != nil || otherForward.cancel == nil {
		t.Fatal("enforcing one peer must not stop another peer's forward")
	}
}
