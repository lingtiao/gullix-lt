package JettyNat

import (
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"runtime"
	"strings"
	"testing"
	"time"
)

func TestLANRouteCIDRValidationAndSettings(t *testing.T) {
	if got, err := NormalizeLANRouteCIDR(" 192.168.2.37/24 "); err != nil || got != "192.168.2.0/24" {
		t.Fatalf("normalize host bits: %q %v", got, err)
	}
	for _, valid := range []string{"192.168.2.0/24", "10.20.0.0/16", "172.16.5.0/24", "192.168.0.0/16"} {
		if _, err := NormalizeLANRouteCIDR(valid); err != nil {
			t.Fatalf("valid CIDR %q rejected: %v", valid, err)
		}
	}
	for _, bad := range []string{
		"", "not-a-cidr", "192.168.2.1", "fd00::/64", "0.0.0.0/0", "0.0.0.0/8",
		"127.0.0.0/8", "127.0.0.1/32", "169.254.10.0/24", "224.0.0.0/4", "239.1.0.0/16",
		"240.0.0.0/4", "255.255.255.255/32", "10.240.0.0/16", "10.240.1.0/24", "10.0.0.0/8",
	} {
		if cidr, err := NormalizeLANRouteCIDR(bad); err == nil {
			t.Fatalf("dangerous CIDR %q accepted as %q", bad, cidr)
		}
	}
	if _, err := NormalizeLANRouteList([]string{"192.168.2.0/24", "192.168.2.128/25"}); err == nil {
		t.Fatal("overlapping shared LAN list must be rejected")
	}
	if _, err := NormalizeLANRouteList([]string{"192.168.2.0/24", "192.168.2.0/24"}); err == nil {
		t.Fatal("duplicate shared LAN list must be rejected")
	}
	tooMany := []string{"192.168.1.0/24", "192.168.2.0/24", "192.168.3.0/24", "192.168.4.0/24", "192.168.5.0/24", "192.168.6.0/24", "192.168.7.0/24", "192.168.8.0/24", "192.168.9.0/24"}
	if _, err := NormalizeLANRouteList(tooMany); err == nil {
		t.Fatal("more than 8 shared LANs must be rejected")
	}

	t.Chdir(t.TempDir())
	path := filepath.Join("config", "gateway-settings.json")
	loaded, err := LoadRouteSettings(path)
	if err != nil || !loaded.AutoRoute || len(loaded.SharedLANs) != 0 {
		t.Fatalf("missing settings defaults: %+v %v", loaded, err)
	}
	if err := SaveRouteSettings(path, RouteSettings{SharedLANs: []string{" 192.168.2.9/24 "}, AutoRoute: false}); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if runtime.GOOS != "windows" && info.Mode().Perm() != 0o600 {
		t.Fatalf("settings file mode: %v", info.Mode().Perm())
	}
	loaded, err = LoadRouteSettings(path)
	if err != nil || loaded.AutoRoute || !reflect.DeepEqual(loaded.SharedLANs, []string{"192.168.2.0/24"}) {
		t.Fatalf("settings roundtrip: %+v %v", loaded, err)
	}
	// Installer/legacy files may omit auto_route: it must default to true.
	legacy := []byte("{\"shared_lans\":[\"192.168.4.0/24\"]}")
	if err := os.WriteFile(path, legacy, 0o600); err != nil {
		t.Fatal(err)
	}
	loaded, err = LoadRouteSettings(path)
	if err != nil || !loaded.AutoRoute || !reflect.DeepEqual(loaded.SharedLANs, []string{"192.168.4.0/24"}) {
		t.Fatalf("legacy installer settings default: %+v %v", loaded, err)
	}
	if err := SaveRouteSettings(path, RouteSettings{SharedLANs: []string{"0.0.0.0/0"}, AutoRoute: true}); err == nil {
		t.Fatal("invalid shared LAN must not save")
	}
	raw, _ := os.ReadFile(path)
	if !strings.Contains(string(raw), "192.168.4.0/24") {
		t.Fatalf("invalid save modified file: %s", raw)
	}
	var parsed map[string]any
	if err := json.Unmarshal(raw, &parsed); err != nil {
		t.Fatal(err)
	}
}

func TestLANRoutePermissionPolicies(t *testing.T) {
	t.Chdir(t.TempDir())
	accountKey := strings.Repeat("a", 64)
	crossKey := strings.Repeat("b", 64)
	cidr := "192.168.2.0/24"
	cfg := &AppConfig{
		Whitelist:         map[string]string{crossKey: "trusted"},
		accountPeers:      map[string]string{accountKey: "SameAccount"},
		accountPeersUntil: time.Now().Add(time.Hour),
		PeerPermissions:   map[string]PeerPermission{},
	}
	// Same-account default allows LAN routes while TUN join is allowed.
	if !cfg.AllowsLANRoute(accountKey, cidr) {
		t.Fatal("same-account peer should default allow LAN route")
	}
	if cfg.AllowsLANRoute(crossKey, cidr) {
		t.Fatal("cross-account peer must default deny LAN route")
	}
	if err := cfg.SetLANRoutePermission(accountKey, " 192.168.2.8/24 ", false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsLANRoute(accountKey, cidr) {
		t.Fatal("per-CIDR deny must override account default")
	}
	if err := cfg.SetLANRoutePermission(accountKey, cidr, true); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsLANRoute(accountKey, cidr) {
		t.Fatal("re-allowing account CIDR failed")
	}
	if err := cfg.SetTunPermission(crossKey, true); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsLANRoute(crossKey, cidr) {
		t.Fatal("cross-account LAN route must still be denied without per-CIDR grant")
	}
	if err := cfg.SetLANRoutePermission(crossKey, cidr, true); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsLANRoute(crossKey, cidr) {
		t.Fatal("explicit cross-account LAN route grant not effective")
	}
	if err := cfg.SetLANRoutePermission(crossKey, cidr, false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsLANRoute(crossKey, cidr) {
		t.Fatal("revoked cross-account LAN route grant still allowed")
	}
	// TUN join permission is mandatory for LAN routes.
	if err := cfg.SetLANRoutePermission(crossKey, cidr, true); err != nil {
		t.Fatal(err)
	}
	if !cfg.AllowsLANRoute(crossKey, cidr) {
		t.Fatal("grant should work with tun.join")
	}
	if err := cfg.SetTunPermission(crossKey, false); err != nil {
		t.Fatal(err)
	}
	if cfg.AllowsLANRoute(crossKey, cidr) {
		t.Fatal("LAN route must be denied when tun.join is denied")
	}
	if _, err := NormalizeLANRouteCIDR("10.240.0.0/16"); err == nil {
		t.Fatal("TUN subnet must be rejected in permission validation")
	}
	if err := cfg.SetLANRoutePermission(crossKey, "0.0.0.0/0", true); err == nil {
		t.Fatal("default route must be rejected in permission validation")
	}
	// Persistence keeps allowed/denied LAN CIDR lists and old files remain valid.
	loaded, err := LoadPeerPermissions(PeerPermissionsPath)
	if err != nil {
		t.Fatal(err)
	}
	if got := loaded[crossKey].AllowLANRoutes; len(got) != 1 || got[0] != cidr {
		t.Fatalf("persisted cross-key allow list: %+v", loaded[crossKey])
	}
	if loaded[crossKey].AllowTun {
		t.Fatal("cross-key tun denial should be persisted as AllowTun=false")
	}
	legacy := map[string]PeerPermission{crossKey: {AllowTun: true}}
	data, _ := json.Marshal(legacy)
	if err := os.WriteFile(PeerPermissionsPath, data, 0o600); err != nil {
		t.Fatal(err)
	}
	loaded, err = LoadPeerPermissions(PeerPermissionsPath)
	if err != nil || !loaded[crossKey].AllowTun || len(loaded[crossKey].AllowLANRoutes) != 0 {
		t.Fatalf("legacy permission file load: %+v %v", loaded, err)
	}
}
