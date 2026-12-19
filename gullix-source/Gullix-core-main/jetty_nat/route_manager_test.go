package JettyNat

import (
	"context"
	"encoding/json"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"

	"core/jetty_grpc"
	"core/tun"

	"google.golang.org/grpc"
)

type fakeManagedTunDevice struct{ name string }

func (d fakeManagedTunDevice) Read([]byte) (int, error)    { return 0, nil }
func (d fakeManagedTunDevice) Write(p []byte) (int, error) { return len(p), nil }
func (d fakeManagedTunDevice) Close() error                { return nil }
func (d fakeManagedTunDevice) Name() string                { return d.name }

type fakeRouteOps struct {
	ifaces     []string
	routes     []string
	addErr     error
	deleteErr  error
	added      []tun.ManagedRoute
	deleted    []tun.ManagedRoute
	listAddErr error
}

func (f *fakeRouteOps) ListInterfaceNetworks() ([]string, error) {
	return append([]string(nil), f.ifaces...), nil
}
func (f *fakeRouteOps) ListRouteNetworks() ([]string, error) {
	return append([]string(nil), f.routes...), nil
}
func (f *fakeRouteOps) AddRoute(route tun.ManagedRoute) error {
	if f.addErr != nil {
		return f.addErr
	}
	f.added = append(f.added, route)
	f.routes = append(f.routes, route.CIDR)
	return nil
}
func (f *fakeRouteOps) DeleteRoute(route tun.ManagedRoute) error {
	if f.deleteErr != nil {
		return f.deleteErr
	}
	f.deleted = append(f.deleted, route)
	for i, existing := range f.routes {
		if existing == route.CIDR {
			f.routes = append(f.routes[:i], f.routes[i+1:]...)
			break
		}
	}
	return nil
}

type fakeControlClient struct {
	jetty_grpc.ControlServiceClient
	mu   sync.Mutex
	sent []*jetty_grpc.ControlMsg
}

func (f *fakeControlClient) SendCommand(ctx context.Context, in *jetty_grpc.ControlMsg, _ ...grpc.CallOption) (*jetty_grpc.ControlMsg, error) {
	f.mu.Lock()
	f.sent = append(f.sent, in)
	f.mu.Unlock()
	return &jetty_grpc.ControlMsg{Type: Response, Success: true}, nil
}

func newTestAccountPeerConfig(accountKey, crossKey string) *AppConfig {
	cfg := &AppConfig{
		Whitelist:         map[string]string{},
		PeerPermissions:   map[string]PeerPermission{},
		accountPeers:      map[string]string{accountKey: "AccountPeer"},
		accountPeersUntil: time.Now().Add(time.Hour),
	}
	if crossKey != "" {
		cfg.Whitelist[crossKey] = "TrustedCrossKey"
	}
	cfg.Tun.On = true
	return cfg
}

func newTestRouteManager(t *testing.T, cfg *AppConfig, ops routeOps) *NatInfoManager {
	t.Helper()
	t.Chdir(t.TempDir())
	m := &NatInfoManager{Config: cfg, jetty: map[string]*Info{}}
	rm := &RouteManager{
		manager:    m,
		settings:   DefaultRouteSettings(),
		peers:      map[string]*peerRouteRecord{},
		owned:      map[string]ownedRoute{},
		advertised: map[string]bool{},
		ops:        ops,
		now:        time.Now,
	}
	m.routes = rm
	return m
}

func newTestPeerInfo(t *testing.T, key, name, localIP, remoteIP string, active bool) *Info {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	info := &Info{
		ctx:           ctx,
		cancel:        cancel,
		Name:          name,
		PublicKey:     key,
		Status:        "Online",
		authenticated: make(chan struct{}),
		authorized:    make(chan struct{}),
	}
	close(info.authenticated)
	close(info.authorized)
	if active {
		var dev tun.Device = fakeManagedTunDevice{name: "gx-0123456789ab"}
		info.tun = &Tun{
			tunAddr:   remoteIP,
			localAddr: localIP,
			dev:       &dev,
			ctx:       ctx,
			cancel:    cancel,
		}
	}
	return info
}

func advertisePayload(t *testing.T, gatewayIP string, cidrs []string) []byte {
	t.Helper()
	data, err := json.Marshal(RouteAdvertisement{Version: RouteAdvertiseVersion, GatewayIP: gatewayIP, SharedLANs: cidrs})
	if err != nil {
		t.Fatal(err)
	}
	return data
}

func TestRouteManagerAdvertiseInstallIdempotentAndCleanup(t *testing.T) {
	accountKey := strings.Repeat("1", 64)
	cfg := newTestAccountPeerConfig(accountKey, "")
	ops := &fakeRouteOps{}
	m := newTestRouteManager(t, cfg, ops)
	info := newTestPeerInfo(t, accountKey, "GatewayB", "10.240.0.2", "10.240.0.1", true)
	payload := advertisePayload(t, "10.240.0.1", []string{"192.168.2.0/24"})
	if err := m.routes.HandleAdvertisement(info, payload); err != nil {
		t.Fatal(err)
	}
	want := tun.ManagedRoute{CIDR: "192.168.2.0/24", GatewayIP: "10.240.0.1", Interface: "gx-0123456789ab"}
	if len(ops.added) != 1 || ops.added[0] != want {
		t.Fatalf("route not installed correctly: %+v", ops.added)
	}
	routes, account := m.PeerRoutes(accountKey)
	if !account || len(routes) != 1 || !routes[0].Authorized || !routes[0].Installed || routes[0].State != "installed" {
		t.Fatalf("peer route status: %+v account=%v", routes, account)
	}
	status := m.RouteStatus()
	if len(status) != 1 || status[0].Network != want.CIDR || status[0].Interface != want.Interface || !status[0].Installed {
		t.Fatalf("aggregate route status: %+v", status)
	}
	// Duplicate advertisement is idempotent (no second add).
	if err := m.routes.HandleAdvertisement(info, payload); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 1 || len(ops.deleted) != 0 {
		t.Fatalf("duplicate advertisement changed routes: added=%v deleted=%v", ops.added, ops.deleted)
	}
	// Updated advertisement replaces the old route.
	if err := m.routes.HandleAdvertisement(info, advertisePayload(t, "10.240.0.1", []string{"192.168.3.0/24"})); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 2 || ops.added[1].CIDR != "192.168.3.0/24" || len(ops.deleted) != 1 || ops.deleted[0].CIDR != "192.168.2.0/24" {
		t.Fatalf("updated advertisement replace: added=%+v deleted=%+v", ops.added, ops.deleted)
	}
	// Empty advertisement withdraws route and record.
	if err := m.routes.HandleAdvertisement(info, advertisePayload(t, "", nil)); err != nil {
		t.Fatal(err)
	}
	if len(ops.deleted) != 2 || len(m.RouteStatus()) != 0 {
		t.Fatalf("empty advertisement cleanup: deleted=%+v status=%+v", ops.deleted, m.RouteStatus())
	}
}

func TestRouteManagerCrossKeyAuthorizationAndTunJoinRequirement(t *testing.T) {
	accountKey := strings.Repeat("1", 64)
	crossKey := strings.Repeat("2", 64)
	cfg := newTestAccountPeerConfig(accountKey, crossKey)
	ops := &fakeRouteOps{}
	m := newTestRouteManager(t, cfg, ops)
	info := newTestPeerInfo(t, crossKey, "CrossPeer", "10.240.0.2", "10.240.0.1", true)
	payload := advertisePayload(t, "10.240.0.1", []string{"192.168.2.0/24"})
	// Before tun.join is allowed, the advertisement itself is rejected.
	if err := m.routes.HandleAdvertisement(info, payload); err == nil {
		t.Fatal("advertisement without tun.join permission must be ignored")
	}
	if err := cfg.SetTunPermission(crossKey, true); err != nil {
		t.Fatal(err)
	}
	if err := m.routes.HandleAdvertisement(info, payload); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 0 {
		t.Fatalf("cross-key route installed without LAN grant: %+v", ops.added)
	}
	routes, account := m.PeerRoutes(crossKey)
	if account || len(routes) != 1 || routes[0].Authorized || routes[0].Installed || routes[0].State != "denied" {
		t.Fatalf("cross-key default deny status: %+v", routes)
	}
	if err := cfg.SetLANRoutePermission(crossKey, "192.168.2.0/24", true); err != nil {
		t.Fatal(err)
	}
	m.ReconcilePeerRoutes(crossKey)
	if len(ops.added) != 1 || ops.added[0].CIDR != "192.168.2.0/24" {
		t.Fatalf("authorized cross-key route not installed: %+v", ops.added)
	}
	routes, _ = m.PeerRoutes(crossKey)
	if len(routes) != 1 || !routes[0].Authorized || !routes[0].Installed || routes[0].State != "installed" {
		t.Fatalf("authorized route status: %+v", routes)
	}
	// Revoking the per-CIDR grant removes the route.
	if err := cfg.SetLANRoutePermission(crossKey, "192.168.2.0/24", false); err != nil {
		t.Fatal(err)
	}
	m.ReconcilePeerRoutes(crossKey)
	if len(ops.deleted) != 1 || ops.deleted[0].CIDR != "192.168.2.0/24" || len(ops.added) != 1 {
		t.Fatalf("revoked grant did not clean route: added=%+v deleted=%+v", ops.added, ops.deleted)
	}
	routes, _ = m.PeerRoutes(crossKey)
	if len(routes) != 1 || routes[0].Authorized || routes[0].Installed || routes[0].State != "denied" {
		t.Fatalf("revoked route status: %+v", routes)
	}
	// Re-grant, then revoke tun.join: route must be removed.
	if err := cfg.SetLANRoutePermission(crossKey, "192.168.2.0/24", true); err != nil {
		t.Fatal(err)
	}
	m.ReconcilePeerRoutes(crossKey)
	if len(ops.added) != 2 {
		t.Fatalf("re-granted route not installed: %+v", ops.added)
	}
	if err := cfg.SetTunPermission(crossKey, false); err != nil {
		t.Fatal(err)
	}
	m.ReconcilePeerRoutes(crossKey)
	if len(ops.deleted) != 2 {
		t.Fatalf("tun.join revocation did not remove route: %+v", ops.deleted)
	}
}

func TestRouteManagerSameAccountPerCIDRDenyAndAutoRouteToggle(t *testing.T) {
	accountKey := strings.Repeat("3", 64)
	cfg := newTestAccountPeerConfig(accountKey, "")
	ops := &fakeRouteOps{}
	m := newTestRouteManager(t, cfg, ops)
	info := newTestPeerInfo(t, accountKey, "SamePeer", "10.240.0.2", "10.240.0.1", true)
	if err := m.routes.HandleAdvertisement(info, advertisePayload(t, "10.240.0.1", []string{"192.168.2.0/24", "192.168.3.0/24"})); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 2 {
		t.Fatalf("same-account default should install both routes: %+v", ops.added)
	}
	// Per-CIDR deny for account peer removes only that route.
	if err := cfg.SetLANRoutePermission(accountKey, "192.168.2.0/24", false); err != nil {
		t.Fatal(err)
	}
	m.ReconcilePeerRoutes(accountKey)
	if len(ops.deleted) != 1 || ops.deleted[0].CIDR != "192.168.2.0/24" {
		t.Fatalf("account per-CIDR deny cleanup: %+v", ops.deleted)
	}
	routes, _ := m.PeerRoutes(accountKey)
	if len(routes) != 2 || routes[0].Authorized || !routes[1].Authorized || !routes[1].Installed {
		t.Fatalf("account per-CIDR status: %+v", routes)
	}
	// Global auto-route off removes remaining route and marks disabled.
	if err := m.SetRouteSettings(RouteSettings{AutoRoute: false}); err != nil {
		t.Fatal(err)
	}
	if len(ops.deleted) != 2 {
		t.Fatalf("auto-route off did not remove installed route: %+v", ops.deleted)
	}
	routes, _ = m.PeerRoutes(accountKey)
	if len(routes) != 2 || routes[1].Installed || routes[1].State != "disabled" || !routes[1].Authorized {
		t.Fatalf("auto-route off status: %+v", routes)
	}
	// Re-enable: authorized route is installed again, denied route stays off.
	if err := m.SetRouteSettings(RouteSettings{AutoRoute: true}); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 3 || ops.added[2].CIDR != "192.168.3.0/24" {
		t.Fatalf("auto-route re-enable did not restore authorized route: %+v", ops.added)
	}
}

func TestRouteManagerConflictsOwnershipAndOfflineCleanup(t *testing.T) {
	accountKey := strings.Repeat("4", 64)
	crossKey := strings.Repeat("5", 64)
	cfg := newTestAccountPeerConfig(accountKey, crossKey)
	ops := &fakeRouteOps{ifaces: []string{"192.168.2.0/24"}, routes: []string{"192.168.3.0/24", "10.99.0.0/16"}}
	m := newTestRouteManager(t, cfg, ops)
	infoA := newTestPeerInfo(t, accountKey, "PeerA", "10.240.0.2", "10.240.0.1", true)
	// Overlaps local interface -> conflict, no OS add.
	if err := m.routes.HandleAdvertisement(infoA, advertisePayload(t, "10.240.0.1", []string{"192.168.2.0/24"})); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 0 {
		t.Fatalf("local interface conflict was installed: %+v", ops.added)
	}
	routes, _ := m.PeerRoutes(accountKey)
	if len(routes) != 1 || routes[0].State != "conflict" || routes[0].Installed {
		t.Fatalf("interface conflict state: %+v", routes)
	}
	// Overlaps existing foreign system route -> conflict.
	if err := m.routes.HandleAdvertisement(infoA, advertisePayload(t, "10.240.0.1", []string{"192.168.3.0/24"})); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 0 {
		t.Fatalf("existing system route conflict was installed: %+v", ops.added)
	}
	routes, _ = m.PeerRoutes(accountKey)
	if len(routes) != 1 || routes[0].State != "conflict" || !strings.Contains(routes[0].Detail, "192.168.3.0/24") {
		t.Fatalf("system route conflict state: %+v", routes)
	}
	// Peer A installs 192.168.5.0/24; peer B advertising same/overlap conflicts;
	// when A goes offline B's route becomes installable (and A's route is removed).
	if err := m.routes.HandleAdvertisement(infoA, advertisePayload(t, "10.240.0.1", []string{"192.168.5.0/24"})); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 1 || ops.added[0].CIDR != "192.168.5.0/24" {
		t.Fatalf("peer A route not installed: %+v", ops.added)
	}
	infoB := newTestPeerInfo(t, crossKey, "PeerB", "10.240.0.2", "10.240.0.1", true)
	if err := cfg.SetTunPermission(crossKey, true); err != nil {
		t.Fatal(err)
	}
	if err := cfg.SetLANRoutePermission(crossKey, "192.168.5.0/24", true); err != nil {
		t.Fatal(err)
	}
	if err := m.routes.HandleAdvertisement(infoB, advertisePayload(t, "10.240.0.1", []string{"192.168.5.0/24"})); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 1 {
		t.Fatalf("overlapping peer route should be rejected: %+v", ops.added)
	}
	routesB, _ := m.PeerRoutes(crossKey)
	if len(routesB) != 1 || routesB[0].State != "conflict" {
		t.Fatalf("peer B conflict state: %+v", routesB)
	}
	m.routes.OnPeerOffline(infoA)
	if len(ops.added) != 2 || ops.added[1].CIDR != "192.168.5.0/24" || ops.added[1].GatewayIP != "10.240.0.1" || ops.added[1].Interface != "gx-0123456789ab" {
		t.Fatalf("peer B route was not promoted after peer A offline: %+v", ops.added)
	}
	if len(ops.deleted) != 1 || ops.deleted[0].CIDR != "192.168.5.0/24" {
		t.Fatalf("peer A offline cleanup: %+v", ops.deleted)
	}
	// TUN close removes the peer's routes and record; no foreign route deleted.
	m.routes.OnPeerTunClosed(infoB)
	if len(ops.deleted) != 2 || len(m.RouteStatus()) != 0 {
		t.Fatalf("tun close cleanup: deleted=%+v status=%+v", ops.deleted, m.RouteStatus())
	}
	// Reinstall a peer route and then shut down: only owned routes are deleted.
	if err := m.routes.HandleAdvertisement(infoA, advertisePayload(t, "10.240.0.1", []string{"192.168.6.0/24"})); err != nil {
		t.Fatal(err)
	}
	m.routes.Shutdown()
	for _, deleted := range ops.deleted {
		if deleted.CIDR == "10.99.0.0/16" || deleted.CIDR == "192.168.3.0/24" {
			t.Fatalf("foreign route was deleted: %+v", deleted)
		}
	}
	// Non-trusted peer advertisement is ignored; untrusted/unauthorized check.
	infoUnauthorized := newTestPeerInfo(t, strings.Repeat("6", 64), "Unknown", "10.240.0.2", "10.240.0.1", true)
	infoUnauthorized.authorized = make(chan struct{}) // not closed -> peerAuthorized false
	if err := m.routes.HandleAdvertisement(infoUnauthorized, advertisePayload(t, "10.240.0.1", []string{"192.168.7.0/24"})); err == nil {
		t.Fatal("unauthorized peer advertisement should be rejected")
	}
}

func TestRouteManagerInvalidAdvertisementAndTunInactive(t *testing.T) {
	accountKey := strings.Repeat("7", 64)
	cfg := newTestAccountPeerConfig(accountKey, "")
	ops := &fakeRouteOps{}
	m := newTestRouteManager(t, cfg, ops)
	info := newTestPeerInfo(t, accountKey, "Peer", "10.240.0.2", "10.240.0.1", true)
	// Invalid entries (default/loopback/link-local/multicast/TUN/invalid) are
	// filtered; only the valid CIDR is installed.
	badList := []string{"0.0.0.0/0", "127.0.0.0/8", "169.254.1.0/24", "224.0.0.0/4", "10.240.5.0/24", "not-a-cidr", "192.168.8.0/24"}
	payload := advertisePayload(t, "10.240.0.1", badList)
	if err := m.routes.HandleAdvertisement(info, payload); err != nil {
		t.Fatal(err)
	}
	if len(ops.added) != 1 || ops.added[0].CIDR != "192.168.8.0/24" {
		t.Fatalf("invalid advertisement entries not filtered: %+v", ops.added)
	}
	// Mismatched gateway IP is rejected without changing the installed route.
	if err := m.routes.HandleAdvertisement(info, advertisePayload(t, "10.240.9.9", []string{"192.168.9.0/24"})); err == nil {
		t.Fatal("mismatched advertisement gateway IP should be rejected")
	}
	if len(ops.added) != 1 {
		t.Fatalf("mismatched advertisement modified routes: %+v", ops.added)
	}
	// No local TUN / peer TUN inactive: advertisement ignored and routes cleared.
	cfg.Tun.On = false
	if err := m.routes.HandleAdvertisement(info, payload); err == nil {
		t.Fatal("advertisement with local TUN off should be ignored")
	}
	if len(ops.deleted) != 1 || len(m.RouteStatus()) != 0 {
		t.Fatalf("TUN off did not clean route/state: %+v", ops.deleted)
	}
	cfg.Tun.On = true
	infoNoTun := newTestPeerInfo(t, accountKey, "Peer", "10.240.0.2", "10.240.0.1", false)
	if err := m.routes.HandleAdvertisement(infoNoTun, payload); err == nil {
		t.Fatal("advertisement without active TUN should be ignored")
	}
	if len(ops.added) != 1 {
		t.Fatalf("inactive TUN advertisement installed route: %+v", ops.added)
	}
}

func TestRouteManagerAdvertisementPayloadWithdrawalAndOnTunClosed(t *testing.T) {
	accountKey := strings.Repeat("8", 64)
	cfg := newTestAccountPeerConfig(accountKey, "")
	ops := &fakeRouteOps{}
	m := newTestRouteManager(t, cfg, ops)
	if err := m.SetRouteSettings(RouteSettings{SharedLANs: []string{"192.168.2.0/24"}, AutoRoute: true}); err != nil {
		t.Fatal(err)
	}
	if err := m.SetRouteSettings(RouteSettings{SharedLANs: []string{"0.0.0.0/0"}, AutoRoute: true}); err == nil {
		t.Fatal("invalid shared LAN must be rejected by SetRouteSettings")
	}
	saved, err := LoadRouteSettings(GatewaySettingsPath)
	if err != nil || len(saved.SharedLANs) != 1 || saved.SharedLANs[0] != "192.168.2.0/24" || !saved.AutoRoute {
		t.Fatalf("persisted settings: %+v %v", saved, err)
	}
	// This node is the gateway: local TUN IP is 10.240.0.1, remote peer 10.240.0.2.
	info := newTestPeerInfo(t, accountKey, "ClientA", "10.240.0.1", "10.240.0.2", true)
	client := &fakeControlClient{}
	info.grpcClient = client
	m.routes.sendCurrentAdvertisement(info)
	client.mu.Lock()
	sent := append([]*jetty_grpc.ControlMsg(nil), client.sent...)
	client.mu.Unlock()
	if len(sent) != 1 || sent[0].Type != RouteMsgAdvertise || !sent[0].Success {
		t.Fatalf("advertisement not sent: %+v", sent)
	}
	var adv RouteAdvertisement
	if err := json.Unmarshal(sent[0].Data, &adv); err != nil {
		t.Fatal(err)
	}
	if adv.Version != RouteAdvertiseVersion || adv.GatewayIP != "10.240.0.1" || !reflect.DeepEqual(adv.SharedLANs, []string{"192.168.2.0/24"}) {
		t.Fatalf("advertisement payload: %+v", adv)
	}
	// Clearing shared LANs sends an explicit empty withdrawal.
	if err := m.SetRouteSettings(RouteSettings{SharedLANs: []string{}, AutoRoute: true}); err != nil {
		t.Fatal(err)
	}
	m.routes.mu.Lock()
	wasAdvertised := m.routes.advertised[accountKey]
	m.routes.mu.Unlock()
	if !wasAdvertised {
		// applySettings may have already broadcast empty withdrawal; if so advertised is cleared.
		client.mu.Lock()
		n := len(client.sent)
		client.mu.Unlock()
		if n < 2 {
			t.Fatalf("expected advertisement state or withdrawal; sent=%d", n)
		}
	} else {
		m.routes.sendCurrentAdvertisement(info)
	}
	client.mu.Lock()
	sent = append([]*jetty_grpc.ControlMsg(nil), client.sent...)
	client.mu.Unlock()
	last := sent[len(sent)-1]
	var withdrawn RouteAdvertisement
	if err := json.Unmarshal(last.Data, &withdrawn); err != nil {
		t.Fatal(err)
	}
	if len(withdrawn.SharedLANs) != 0 {
		t.Fatalf("expected empty advertisement withdrawal, got %+v", withdrawn)
	}
	// TUN close on a previously advertised peer triggers an empty withdrawal
	// and removes any consumed routes.
	if err := m.SetRouteSettings(RouteSettings{SharedLANs: []string{"192.168.4.0/24"}, AutoRoute: true}); err != nil {
		t.Fatal(err)
	}
	m.routes.sendCurrentAdvertisement(info)
	client.mu.Lock()
	beforeClose := len(client.sent)
	client.mu.Unlock()
	m.routes.OnPeerTunClosed(info)
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		client.mu.Lock()
		n := len(client.sent)
		client.mu.Unlock()
		if n > beforeClose {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	client.mu.Lock()
	afterClose := append([]*jetty_grpc.ControlMsg(nil), client.sent...)
	client.mu.Unlock()
	if len(afterClose) <= beforeClose {
		t.Fatal("TUN close did not send advertisement withdrawal")
	}
	var closing RouteAdvertisement
	if err := json.Unmarshal(afterClose[len(afterClose)-1].Data, &closing); err != nil {
		t.Fatal(err)
	}
	if len(closing.SharedLANs) != 0 {
		t.Fatalf("TUN close withdrawal not empty: %+v", closing)
	}
}
