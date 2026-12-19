package web

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

const (
	testPassword       = "test-admin-password-123"
	testCorePassKey    = "CORE-PASSKEY-SECRET-123456"
	testCorePrivateKey = "CORE-PRIVATEKEY-SECRET-ABCDEF"
)

type fakeCore struct {
	mu                sync.Mutex
	pingErr           error
	config            CoreConfig
	version           CoreVersion
	view              CoreViewInfo
	connections       []CoreInfo
	onForwards        []CoreForward
	myForwards        []CoreForwardServer
	blocked           []string
	blacklist         map[string]string
	grants            []CorePermissionGrant
	routes            []CoreAdvertisedRoute
	accountPeer       bool
	grantsErr         error
	routeSettings     CoreRouteSettings
	routeStatus       CoreRouteStatus
	routeSettingsErr  error
	routeStatusErr    error
	lastRouteSettings CoreRouteSettings
	connectionsErr    error
	configErr         error
	versionErr        error
	viewErr           error
	onForwardsErr     error
	myForwardsErr     error
	blockedErr        error
	blacklistErr      error
	calls             []string
	lastPermission    CorePermissionRequest
	lastConnect       []string
}

func (f *fakeCore) record(name string) {
	f.mu.Lock()
	f.calls = append(f.calls, name)
	f.mu.Unlock()
}

func (f *fakeCore) Ping(context.Context) error { return f.pingErr }
func (f *fakeCore) Version(context.Context) (CoreVersion, error) {
	f.record("Version")
	return f.version, f.versionErr
}
func (f *fakeCore) Config(context.Context) (CoreConfig, error) {
	f.record("Config")
	if f.configErr != nil {
		return CoreConfig{}, f.configErr
	}
	return f.config, nil
}
func (f *fakeCore) View(context.Context) (CoreViewInfo, error) {
	f.record("View")
	return f.view, f.viewErr
}
func (f *fakeCore) SetTun(_ context.Context, enabled bool) (string, error) {
	f.record("SetTun")
	return "TUN 开关已生效", nil
}
func (f *fakeCore) Connections(context.Context) ([]CoreInfo, error) {
	f.record("Connections")
	return f.connections, f.connectionsErr
}
func (f *fakeCore) OnForwards(context.Context) ([]CoreForward, error) {
	f.record("OnForwards")
	return f.onForwards, f.onForwardsErr
}
func (f *fakeCore) MyForwards(context.Context) ([]CoreForwardServer, error) {
	f.record("MyForwards")
	return f.myForwards, f.myForwardsErr
}
func (f *fakeCore) GetForwardBlockedAddresses(context.Context) ([]string, error) {
	f.record("GetForwardBlockedAddresses")
	return f.blocked, f.blockedErr
}
func (f *fakeCore) SetForwardBlockedAddresses(context.Context, []string) error {
	f.record("SetForwardBlockedAddresses")
	return nil
}
func (f *fakeCore) PeerBlacklist(context.Context) (map[string]string, error) {
	f.record("PeerBlacklist")
	return f.blacklist, f.blacklistErr
}
func (f *fakeCore) SetPeerBlock(context.Context, string, string, bool, bool) error {
	f.record("SetPeerBlock")
	return nil
}
func (f *fakeCore) TrustPeer(context.Context, string, string, bool) error {
	f.record("TrustPeer")
	return nil
}
func (f *fakeCore) Connect(_ context.Context, target, expected, discovery string) error {
	f.record("Connect")
	f.mu.Lock()
	f.lastConnect = []string{target, expected, discovery}
	f.mu.Unlock()
	return nil
}
func (f *fakeCore) Disconnect(context.Context, string) error { f.record("Disconnect"); return nil }
func (f *fakeCore) Remove(context.Context, string) error     { f.record("Remove"); return nil }
func (f *fakeCore) Reconnect(context.Context, string) error  { f.record("Reconnect"); return nil }
func (f *fakeCore) GetPeerPermissions(context.Context, string) ([]CorePermissionGrant, error) {
	f.record("GetPeerPermissions")
	return f.grants, f.grantsErr
}
func (f *fakeCore) GetPeerPermissionDetails(context.Context, string) (CorePeerPermissionDetails, error) {
	f.record("GetPeerPermissionDetails")
	return CorePeerPermissionDetails{Grants: f.grants, Routes: f.routes, AccountPeer: f.accountPeer}, f.grantsErr
}
func (f *fakeCore) SetPeerPermission(_ context.Context, request CorePermissionRequest) error {
	f.record("SetPeerPermission")
	f.mu.Lock()
	f.lastPermission = request
	f.mu.Unlock()
	return nil
}
func (f *fakeCore) GetRouteSettings(context.Context) (CoreRouteSettings, error) {
	f.record("GetRouteSettings")
	return f.routeSettings, f.routeSettingsErr
}
func (f *fakeCore) SetRouteSettings(_ context.Context, settings CoreRouteSettings) error {
	f.record("SetRouteSettings")
	f.mu.Lock()
	f.lastRouteSettings = settings
	f.mu.Unlock()
	if f.routeSettingsErr == nil {
		f.routeSettings = settings
	}
	return f.routeSettingsErr
}
func (f *fakeCore) GetRouteStatus(context.Context) (CoreRouteStatus, error) {
	f.record("GetRouteStatus")
	if f.routeStatusErr != nil {
		return CoreRouteStatus{}, f.routeStatusErr
	}
	status := f.routeStatus
	if status.Settings.SharedLANs == nil && len(f.routeSettings.SharedLANs) > 0 {
		status.Settings = f.routeSettings
	}
	return status, nil
}
func (f *fakeCore) SetNewForward(context.Context, string, string, []string, string) error {
	f.record("SetNewForward")
	return nil
}
func (f *fakeCore) DeleteForward(context.Context, string) error {
	f.record("DeleteForward")
	return nil
}
func (f *fakeCore) OpenForward(context.Context, string, string, string) error {
	f.record("OpenForward")
	return nil
}
func (f *fakeCore) StopForward(context.Context, string, string) error {
	f.record("StopForward")
	return nil
}
func (f *fakeCore) CloseCore(context.Context) error { f.record("CloseCore"); return nil }

type fakeLifecycle struct {
	status     LifecycleStatus
	startMsg   string
	stopMsg    string
	restartMsg string
	startErr   error
	stopErr    error
	restartErr error
	calls      []string
}

func (f *fakeLifecycle) Status(context.Context) LifecycleStatus { return f.status }
func (f *fakeLifecycle) Start(context.Context) (string, error) {
	f.calls = append(f.calls, "start")
	if f.startErr != nil {
		return "", f.startErr
	}
	if f.startMsg == "" {
		f.startMsg = "核心已启动"
	}
	return f.startMsg, nil
}
func (f *fakeLifecycle) Stop(context.Context) (string, error) {
	f.calls = append(f.calls, "stop")
	if f.stopErr != nil {
		return "", f.stopErr
	}
	if f.stopMsg == "" {
		f.stopMsg = "核心已停止"
	}
	return f.stopMsg, nil
}
func (f *fakeLifecycle) Restart(context.Context) (string, error) {
	f.calls = append(f.calls, "restart")
	if f.restartErr != nil {
		return "", f.restartErr
	}
	if f.restartMsg == "" {
		f.restartMsg = "核心已重启"
	}
	return f.restartMsg, nil
}
func (f *fakeLifecycle) Bootstrap(context.Context) {}

type fakeAccount struct {
	activated bool
	mu        sync.Mutex
	responses map[string]string
	errors    map[string]error
	inputs    map[string][][]byte
	calls     []string
}

func (f *fakeAccount) Activated() bool { return f.activated }
func (f *fakeAccount) RunRaw(_ context.Context, action string, input []byte, _ time.Duration) (json.RawMessage, error) {
	f.mu.Lock()
	if f.inputs == nil {
		f.inputs = map[string][][]byte{}
	}
	f.inputs[action] = append(f.inputs[action], append([]byte(nil), input...))
	f.calls = append(f.calls, action)
	resp, hasResp := f.responses[action]
	err := f.errors[action]
	f.mu.Unlock()
	if err != nil {
		return nil, err
	}
	if hasResp {
		return json.RawMessage(resp), nil
	}
	return json.RawMessage("{}"), nil
}

func writeTestCoreIni(t *testing.T, dir string) {
	t.Helper()
	configDir := filepath.Join(dir, "config")
	if err := os.MkdirAll(configDir, 0o700); err != nil {
		t.Fatal(err)
	}
	ini := "[CommonConfig]\nname = TestNode\nCoreGRPCAddr = 127.0.0.1:19000\n[ListenPort]\n[KeyConfig]\nPublicKey = " + strings.Repeat("a", 64) + "\nPrivateKey = " + strings.Repeat("b", 64) + "\nPassKey = " + testCorePassKey + "\n[TunConfig]\nOn = false\n"
	if err := os.WriteFile(filepath.Join(configDir, "core.ini"), []byte(ini), 0o600); err != nil {
		t.Fatal(err)
	}
}

func newTestServer(t *testing.T, core *fakeCore, lifecycle *fakeLifecycle, account *fakeAccount) (*Server, string) {
	t.Helper()
	return newTestServerWithBoot(t, core, lifecycle, account, newFakeBootService())
}

func newTestServerWithBoot(t *testing.T, core *fakeCore, lifecycle *fakeLifecycle, account *fakeAccount, boot BootService) (*Server, string) {
	t.Helper()
	dir := t.TempDir()
	writeTestCoreIni(t, dir)
	server, err := NewServer(Config{
		DataDir: dir, Listen: "127.0.0.1:8787", Password: testPassword,
		PasswordFile:  filepath.Join(dir, "config", "web-admin-password"),
		AutoStartCore: true, BootService: boot,
	}, core, lifecycle, account)
	if err != nil {
		t.Fatal(err)
	}
	return server, dir
}

func defaultFakeCore() *fakeCore {
	return &fakeCore{
		config: CoreConfig{
			Name: "TestNode", PublicKey: strings.Repeat("c", 64), ListenPort: "5502", TunOn: false,
			WhiteListMode: true, Whitelist: map[string]string{strings.Repeat("d", 64): "friend note", strings.Repeat("e", 64): "@lighthouse: 我的灯塔"},
		},
		version:       CoreVersion{Version: "0.7.5", Commit: "abcdef0123456789", Platform: "linux/amd64", Go: "go1.27.0"},
		view:          CoreViewInfo{ConnectionNum: 1, OnForwardNum: 1, Network: "192.168.1.2:5502", NetworkDiagnostic: CoreNetworkDiagnostic{State: "ok", Reachable: true, MappedAddr: "203.0.113.10:5502", Mapping: "endpoint-independent", Filtering: "address-dependent", Server: "stun.example", CheckedAt: "2026-01-01T00:00:00Z"}},
		connections:   []CoreInfo{{Name: "PeerA", Status: "Online", PublicKey: strings.Repeat("d", 64), Addr: "192.168.1.3:5502", ForwardNum: 1}},
		onForwards:    []CoreForward{{Name: "tcp:127.0.0.1:8080", Master: true, TargetName: "PeerA", LAddr: "127.0.0.1:8080", RAddr: "127.0.0.1:18080", Proto: "tcp"}},
		myForwards:    []CoreForwardServer{{Name: "svc1", LAddr: "127.0.0.1:3000", Proto: "tcp", Notice: "demo"}},
		blocked:       []string{"10.0.0.0/8"},
		blacklist:     map[string]string{},
		routeSettings: CoreRouteSettings{AutoRoute: true},
		grants:        []CorePermissionGrant{{Capability: "tun.join"}},
	}
}

func requestJSON(handler http.Handler, method, path string, body any, cookie *http.Cookie, csrf string) *httptest.ResponseRecorder {
	var reader *bytes.Reader
	if body != nil {
		data, _ := json.Marshal(body)
		reader = bytes.NewReader(data)
	} else {
		reader = bytes.NewReader(nil)
	}
	req := httptest.NewRequest(method, "http://web.example.test"+path, reader)
	req.Host = "web.example.test"
	req.RemoteAddr = "127.0.0.1:12345"
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	req.Header.Set("Origin", "http://web.example.test")
	if cookie != nil {
		req.AddCookie(cookie)
	}
	if csrf != "" {
		req.Header.Set("X-CSRF-Token", csrf)
	}
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	return rec
}

func decodeMap(t *testing.T, rec *httptest.ResponseRecorder) map[string]any {
	t.Helper()
	var out map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatalf("response is not JSON (%d): %v body=%s", rec.Code, err, rec.Body.String())
	}
	return out
}

func loginSession(t *testing.T, handler http.Handler) (*http.Cookie, string) {
	t.Helper()
	rec := requestJSON(handler, http.MethodPost, "/api/login", map[string]any{"password": testPassword}, nil, "")
	if rec.Code != http.StatusOK {
		t.Fatalf("login failed: %d %s", rec.Code, rec.Body.String())
	}
	cookies := rec.Result().Cookies()
	var cookie *http.Cookie
	for _, item := range cookies {
		if item.Name == sessionCookieName {
			cookie = item
		}
	}
	if cookie == nil || !cookie.HttpOnly || cookie.SameSite != http.SameSiteStrictMode {
		t.Fatalf("session cookie flags invalid: %+v", cookie)
	}
	body := decodeMap(t, rec)
	csrf, _ := body["csrfToken"].(string)
	if csrf == "" {
		t.Fatal("missing csrf token")
	}
	return cookie, csrf
}

func TestValidateListenAddressLoopbackOnly(t *testing.T) {
	for _, ok := range []string{"127.0.0.1:8787", "localhost:8787", "[::1]:8787", "127.0.0.2:9000"} {
		nonLoopback, err := ValidateListenAddress(ok, false)
		if err != nil || nonLoopback {
			t.Fatalf("%s should be allowed loopback: %v nonLoopback=%v", ok, err, nonLoopback)
		}
	}
	for _, blocked := range []string{"0.0.0.0:8787", ":8787", "192.168.1.10:8787", "example.com:8787", "[::]:8787"} {
		if _, err := ValidateListenAddress(blocked, false); err == nil {
			t.Fatalf("%s must be rejected without --allow-remote", blocked)
		}
	}
	nonLoopback, err := ValidateListenAddress("0.0.0.0:8787", true)
	if err != nil || !nonLoopback {
		t.Fatalf("explicit remote should be allowed with warning flag: %v %v", err, nonLoopback)
	}
	for _, invalid := range []string{"127.0.0.1", "127.0.0.1:0", "127.0.0.1:70000", "127.0.0.1:abc"} {
		if _, err := ValidateListenAddress(invalid, true); err == nil {
			t.Fatalf("invalid listen %q should be rejected", invalid)
		}
	}
}

func TestAdminPasswordLoading(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "web-admin-password")
	if err := os.WriteFile(path, []byte("file-password-123\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	if password, source, err := LoadAdminPassword("", path); err != nil || password != "file-password-123" || source != "file" {
		t.Fatalf("file password load: %q %q %v", password, source, err)
	}
	if password, source, err := LoadAdminPassword("env-password", path); err != nil || password != "env-password" || source != "env" {
		t.Fatalf("env override: %q %q %v", password, source, err)
	}
	missing := filepath.Join(dir, "missing")
	if _, _, err := LoadAdminPassword("", missing); err == nil || strings.Contains(err.Error(), testPassword) {
		t.Fatalf("missing password should fail without leaking secret: %v", err)
	}
	if err := os.WriteFile(path, []byte("   \n"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, _, err := LoadAdminPassword("", path); err == nil {
		t.Fatal("empty password file should fail")
	}
}

func TestHTTPAuthCSRFAndLoginRateLimit(t *testing.T) {
	core := defaultFakeCore()
	lifecycle := &fakeLifecycle{status: LifecycleStatus{Reachable: true, ManagedByWeb: true}}
	account := &fakeAccount{activated: false}
	server, _ := newTestServer(t, core, lifecycle, account)
	handler := server.Handler()

	// Static page is accessible without login and embeds no secrets/external resources.
	rec := requestJSON(handler, http.MethodGet, "/", nil, nil, "")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "Gullix") {
		t.Fatalf("static page: %d", rec.Code)
	}
	if strings.Contains(rec.Body.String(), testPassword) || strings.Contains(rec.Body.String(), testCorePassKey) {
		t.Fatal("static page leaked a secret")
	}
	if rec.Header().Get("Content-Security-Policy") == "" || rec.Header().Get("X-Frame-Options") != "DENY" {
		t.Fatal("security headers missing")
	}
	for _, path := range []string{"/static/app.js", "/static/style.css"} {
		staticRec := requestJSON(handler, http.MethodGet, path, nil, nil, "")
		if staticRec.Code != http.StatusOK {
			t.Fatalf("static %s: %d", path, staticRec.Code)
		}
		text := staticRec.Body.String()
		if strings.Contains(text, "http://") && path == "/static/style.css" || strings.Contains(text, "//cdn") {
			t.Fatalf("static %s has external reference", path)
		}
	}

	// Unauthenticated API requests are 401, including POST with no origin/CSRF.
	for _, path := range []string{"/api/overview", "/api/session", "/api/devices", "/api/settings"} {
		if rec := requestJSON(handler, http.MethodGet, path, nil, nil, ""); rec.Code != http.StatusUnauthorized {
			t.Fatalf("GET %s unauth = %d", path, rec.Code)
		}
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/devices/trust", map[string]any{"publicKey": strings.Repeat("a", 64)}, nil, ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("POST unauth = %d", rec.Code)
	}

	// Login: origin required, wrong password 401, response never echoes secret.
	req := httptest.NewRequest(http.MethodPost, "http://web.example.test/api/login", strings.NewReader(`{"password":"`+testPassword+`"}`))
	req.Host = "web.example.test"
	req.RemoteAddr = "127.0.0.1:22222"
	noOrigin := httptest.NewRecorder()
	handler.ServeHTTP(noOrigin, req)
	if noOrigin.Code != http.StatusForbidden {
		t.Fatalf("login without origin = %d", noOrigin.Code)
	}
	wrong := requestJSON(handler, http.MethodPost, "/api/login", map[string]any{"password": "wrong"}, nil, "")
	if wrong.Code != http.StatusUnauthorized || strings.Contains(wrong.Body.String(), testPassword) {
		t.Fatalf("wrong password: %d %s", wrong.Code, wrong.Body.String())
	}
	cookie, csrf := loginSession(t, handler)
	if strings.Contains(rec.Body.String(), cookie.Value) {
		t.Fatal("cookie leaked in static response")
	}

	// Session endpoint and authenticated GET work.
	sessionRec := requestJSON(handler, http.MethodGet, "/api/session", nil, cookie, "")
	if sessionRec.Code != http.StatusOK || decodeMap(t, sessionRec)["csrfToken"] != csrf {
		t.Fatalf("session: %d", sessionRec.Code)
	}
	overview := requestJSON(handler, http.MethodGet, "/api/overview", nil, cookie, "")
	if overview.Code != http.StatusOK {
		t.Fatalf("overview: %d %s", overview.Code, overview.Body.String())
	}
	overviewText := overview.Body.String()
	for _, secret := range []string{testPassword, testCorePassKey, testCorePrivateKey} {
		if strings.Contains(overviewText, secret) {
			t.Fatalf("overview leaked secret %q", secret)
		}
	}
	if strings.Contains(overviewText, strings.Repeat("b", 64)) {
		t.Fatal("overview leaked core private key")
	}

	// CSRF and Origin are required on authenticated POSTs.
	startPath := "/api/core/start"
	if rec := requestJSON(handler, http.MethodPost, startPath, map[string]any{}, cookie, ""); rec.Code != http.StatusForbidden {
		t.Fatalf("missing CSRF = %d", rec.Code)
	}
	if rec := requestJSON(handler, http.MethodPost, startPath, map[string]any{}, cookie, "wrong-csrf"); rec.Code != http.StatusForbidden {
		t.Fatalf("wrong CSRF = %d", rec.Code)
	}
	// Correct CSRF but cross-origin request must be rejected.
	req = httptest.NewRequest(http.MethodPost, "http://web.example.test/api/core/start", strings.NewReader("{}"))
	req.Host = "web.example.test"
	req.RemoteAddr = "127.0.0.1:12345"
	req.Header.Set("Origin", "http://evil.example")
	req.Header.Set("X-CSRF-Token", csrf)
	req.AddCookie(cookie)
	cross := httptest.NewRecorder()
	handler.ServeHTTP(cross, req)
	if cross.Code != http.StatusForbidden {
		t.Fatalf("cross-origin POST = %d", cross.Code)
	}
	if rec := requestJSON(handler, http.MethodPost, startPath, map[string]any{}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("valid CSRF start = %d %s", rec.Code, rec.Body.String())
	}

	// Login failure throttle: 5 failures then 429, even for the correct password.
	rateServer, _ := newTestServer(t, defaultFakeCore(), &fakeLifecycle{}, &fakeAccount{})
	rateHandler := rateServer.Handler()
	for i := 0; i < 5; i++ {
		rec := requestJSON(rateHandler, http.MethodPost, "/api/login", map[string]any{"password": "bad"}, nil, "")
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("failure %d = %d", i, rec.Code)
		}
	}
	if rec := requestJSON(rateHandler, http.MethodPost, "/api/login", map[string]any{"password": "bad"}, nil, ""); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429 after failures, got %d", rec.Code)
	}
	if rec := requestJSON(rateHandler, http.MethodPost, "/api/login", map[string]any{"password": testPassword}, nil, ""); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("throttle should also reject valid password, got %d", rec.Code)
	}

	// Logout invalidates the session.
	if rec := requestJSON(handler, http.MethodPost, "/api/logout", map[string]any{}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("logout: %d", rec.Code)
	}
	if rec := requestJSON(handler, http.MethodGet, "/api/overview", nil, cookie, ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("session survived logout: %d", rec.Code)
	}
}

func TestCoreUnavailableAndLifecycleErrors(t *testing.T) {
	core := defaultFakeCore()
	core.connectionsErr = errors.New("核心未运行、正在启动或无法连接")
	lifecycle := &fakeLifecycle{status: LifecycleStatus{Reachable: false, Message: "核心未运行"}, startErr: errors.New("核心控制端口 127.0.0.1:19000 已被占用但核心尚未就绪")}
	server, _ := newTestServer(t, core, lifecycle, &fakeAccount{})
	handler := server.Handler()
	cookie, csrf := loginSession(t, handler)

	rec := requestJSON(handler, http.MethodGet, "/api/devices", nil, cookie, "")
	if rec.Code != http.StatusServiceUnavailable || !strings.Contains(rec.Body.String(), "核心未运行") {
		t.Fatalf("devices core unavailable = %d %s", rec.Code, rec.Body.String())
	}
	overview := requestJSON(handler, http.MethodGet, "/api/overview", nil, cookie, "")
	if overview.Code != http.StatusOK {
		t.Fatalf("offline overview should be 200: %d", overview.Code)
	}
	data := decodeMap(t, overview)
	coreObj, _ := data["core"].(map[string]any)
	if coreObj["reachable"] != false {
		t.Fatalf("offline overview core status: %v", coreObj)
	}
	start := requestJSON(handler, http.MethodPost, "/api/core/start", map[string]any{}, cookie, csrf)
	if start.Code != http.StatusConflict || !strings.Contains(start.Body.String(), "已被占用") {
		t.Fatalf("lifecycle port conflict = %d %s", start.Code, start.Body.String())
	}
	if len(lifecycle.calls) != 1 || lifecycle.calls[0] != "start" {
		t.Fatalf("lifecycle calls: %v", lifecycle.calls)
	}
}

func TestAPIRoutesPermissionsSettingsAndRedaction(t *testing.T) {
	core := defaultFakeCore()
	core.grants = []CorePermissionGrant{{Capability: "tun.join"}, {Capability: "forward.access", Network: "10.0.0.0/8", Protocol: "tcp", PortStart: 80, PortEnd: 80}}
	core.routes = []CoreAdvertisedRoute{{Network: "192.168.2.0/24", Authorized: true, Installed: true, State: "installed", Detail: "路由已安装"}}
	core.routeSettings = CoreRouteSettings{SharedLANs: []string{"192.168.2.0/24"}, AutoRoute: true}
	core.routeStatus = CoreRouteStatus{Settings: core.routeSettings, TunActive: true, TunInterface: "gx-0123456789ab", TunLocalIP: "10.240.0.2", Routes: []CoreRouteStatusEntry{{PublicKey: strings.Repeat("b", 64), PeerName: "GatewayB", Network: "192.168.2.0/24", GatewayIP: "10.240.0.1", Interface: "gx-0123456789ab", Authorized: true, Installed: true, State: "installed", Detail: "路由已安装", UpdatedAt: "2026-12-19T00:00:00Z"}}}
	lifecycle := &fakeLifecycle{status: LifecycleStatus{Reachable: true}}
	account := &fakeAccount{
		activated: true,
		responses: map[string]string{
			"check":           `{"name":"TestNode","username":"self-abc","publicKey":"` + strings.Repeat("c", 64) + `","activatedAt":"2026-01-01T00:00:00Z"}`,
			"peers":           `{"` + strings.Repeat("f", 64) + `":"SameAccountPeer"}`,
			"friend-list":     `{"friends":[{"friendId":"friend1","accountId":"account1","username":"FriendUser","source":"key_request","createdAt":"2026-01-01T00:00:00Z"}]}`,
			"friend-devices":  `{"devices":[{"publicKey":"` + strings.Repeat("9", 64) + `","name":"FriendLaptop","lastSeenAt":"2026-01-01T00:00:00Z"}]}`,
			"friend-requests": `{"incoming":[],"outgoing":[]}`,
			"share-list":      `{"shares":[{"shareId":"share1","codePrefix":"GS1-123456","createdAt":"2026-01-01T00:00:00Z","expiresAt":"2026-01-08T00:00:00Z","singleUse":false,"usedCount":0,"revoked":false,"expired":false}]}`,
			"share-create":    `{"shareId":"share2","code":"` + "GS1-" + strings.Repeat("a", 32) + `","expiresAt":"2026-01-08T00:00:00Z","singleUse":true}`,
			"trust-pending":   `{"pending":[]}`,
			"trust-outgoing":  `{"outgoing":[]}`,
		},
	}
	server, dir := newTestServer(t, core, lifecycle, account)
	handler := server.Handler()
	cookie, csrf := loginSession(t, handler)

	// Devices combines core connection + account/friend offline devices and flags.
	rec := requestJSON(handler, http.MethodGet, "/api/devices", nil, cookie, "")
	if rec.Code != http.StatusOK {
		t.Fatalf("devices: %d %s", rec.Code, rec.Body.String())
	}
	devicesBody := rec.Body.String()
	if !strings.Contains(devicesBody, "SameAccountPeer") || !strings.Contains(devicesBody, "FriendLaptop") || strings.Contains(devicesBody, testCorePassKey) {
		t.Fatalf("devices response missing merged data or leaked secrets: %s", devicesBody)
	}

	// Permissions route validates and forwards fields.
	key := strings.Repeat("d", 64)
	if rec := requestJSON(handler, http.MethodGet, "/api/devices/permissions?publicKey=bad", nil, cookie, ""); rec.Code != http.StatusBadRequest {
		t.Fatalf("bad permission key = %d", rec.Code)
	}
	permGet := requestJSON(handler, http.MethodGet, "/api/devices/permissions?publicKey="+key, nil, cookie, "")
	if permGet.Code != http.StatusOK || !strings.Contains(permGet.Body.String(), "10.0.0.0/8") {
		t.Fatalf("permissions get: %d %s", permGet.Code, permGet.Body.String())
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/devices/permissions", map[string]any{"publicKey": key, "capability": "tun.join", "protocol": "tcp"}, cookie, csrf); rec.Code != http.StatusBadRequest {
		t.Fatalf("tun permission with filters = %d", rec.Code)
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/devices/permissions", map[string]any{"publicKey": key, "capability": "forward.access", "network": "10.0.0.0/8", "protocol": "tcp", "portStart": 8080, "portEnd": 8080}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("set forward rule = %d %s", rec.Code, rec.Body.String())
	}
	if core.lastPermission.Capability != "forward.access" || core.lastPermission.PortStart != 8080 || core.lastPermission.Remove {
		t.Fatalf("permission request not forwarded correctly: %+v", core.lastPermission)
	}
	if !strings.Contains(permGet.Body.String(), "192.168.2.0/24") || !strings.Contains(permGet.Body.String(), "accountPeer") {
		t.Fatalf("permissions get missing advertised routes: %s", permGet.Body.String())
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/devices/permissions", map[string]any{"publicKey": key, "capability": "lan.route", "network": "192.168.2.0/24", "remove": false}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("set lan route permission = %d %s", rec.Code, rec.Body.String())
	}
	if core.lastPermission.Capability != "lan.route" || core.lastPermission.Network != "192.168.2.0/24" || core.lastPermission.Remove {
		t.Fatalf("lan route permission not forwarded correctly: %+v", core.lastPermission)
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/devices/permissions", map[string]any{"publicKey": key, "capability": "lan.route", "network": ""}, cookie, csrf); rec.Code != http.StatusBadRequest {
		t.Fatalf("lan route permission without network should be 400: %d", rec.Code)
	}
	// Gateway shared-LAN and automatic route settings/status API.
	routesGet := requestJSON(handler, http.MethodGet, "/api/routes", nil, cookie, "")
	if routesGet.Code != http.StatusOK || !strings.Contains(routesGet.Body.String(), "sharedLans") || !strings.Contains(routesGet.Body.String(), "GatewayB") {
		t.Fatalf("routes get: %d %s", routesGet.Code, routesGet.Body.String())
	}
	routesSet := requestJSON(handler, http.MethodPost, "/api/routes/settings", map[string]any{"sharedLans": []string{"192.168.2.0/24"}, "autoRoute": true}, cookie, csrf)
	if routesSet.Code != http.StatusOK {
		t.Fatalf("routes settings: %d %s", routesSet.Code, routesSet.Body.String())
	}
	if len(core.lastRouteSettings.SharedLANs) != 1 || core.lastRouteSettings.SharedLANs[0] != "192.168.2.0/24" || !core.lastRouteSettings.AutoRoute {
		t.Fatalf("route settings not forwarded: %+v", core.lastRouteSettings)
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/routes/settings", map[string]any{"sharedLans": []string{"192.168.2.0/24"}}, cookie, csrf); rec.Code != http.StatusBadRequest {
		t.Fatalf("routes settings without autoRoute should be 400: %d", rec.Code)
	}

	// Services and settings routes.
	services := requestJSON(handler, http.MethodGet, "/api/services", nil, cookie, "")
	if services.Code != http.StatusOK || !strings.Contains(services.Body.String(), "svc1") || !strings.Contains(services.Body.String(), "10.0.0.0/8") {
		t.Fatalf("services: %d %s", services.Code, services.Body.String())
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/services/publish", map[string]any{"ip": "127.0.0.1", "proto": "tcp", "ports": "8080, 8081|8080", "notice": "demo"}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("publish: %d %s", rec.Code, rec.Body.String())
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/services/publish", map[string]any{"ip": "not-an-ip", "proto": "tcp", "ports": "80"}, cookie, csrf); rec.Code != http.StatusBadRequest {
		t.Fatalf("invalid publish should be 400: %d", rec.Code)
	}
	settings := requestJSON(handler, http.MethodGet, "/api/settings", nil, cookie, "")
	if settings.Code != http.StatusOK {
		t.Fatalf("settings: %d", settings.Code)
	}
	settingsText := settings.Body.String()
	if !strings.Contains(settingsText, "我的灯塔") || strings.Contains(settingsText, testCorePassKey) || strings.Contains(settingsText, testPassword) {
		t.Fatalf("settings missing lighthouse or leaked secret: %s", settingsText)
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/settings/account-url", map[string]any{"url": "http://remote.example.com"}, cookie, csrf); rec.Code != http.StatusBadRequest {
		t.Fatalf("insecure remote HTTP account URL should be rejected: %d", rec.Code)
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/settings/account-url", map[string]any{"url": "https://portal.example.com"}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("valid account URL: %d %s", rec.Code, rec.Body.String())
	}
	savedURL, err := os.ReadFile(filepath.Join(dir, "config", "account-service-url"))
	if err != nil || strings.TrimSpace(string(savedURL)) != "https://portal.example.com" {
		t.Fatalf("account-service-url file not written: %q %v", savedURL, err)
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/settings/auto-connect", map[string]any{"enabled": false}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("auto-connect: %d", rec.Code)
	}
	if AccountAutoConnectEnabled(dir) {
		t.Fatal("auto-connect flag should now be disabled")
	}
	if rec := requestJSON(handler, http.MethodPost, "/api/settings/tun", map[string]any{"enabled": true}, cookie, csrf); rec.Code != http.StatusOK {
		t.Fatalf("tun: %d %s", rec.Code, rec.Body.String())
	}

	// Account / friends / shares / trust via CLI fake.
	status := requestJSON(handler, http.MethodGet, "/api/account/status", nil, cookie, "")
	if status.Code != http.StatusOK || !strings.Contains(status.Body.String(), "self-abc") {
		t.Fatalf("account status: %d %s", status.Code, status.Body.String())
	}
	friends := requestJSON(handler, http.MethodGet, "/api/friends", nil, cookie, "")
	if friends.Code != http.StatusOK || !strings.Contains(friends.Body.String(), "FriendUser") {
		t.Fatalf("friends: %d %s", friends.Code, friends.Body.String())
	}
	shareCreate := requestJSON(handler, http.MethodPost, "/api/shares/create", map[string]any{"expiresInSeconds": 86400, "singleUse": true}, cookie, csrf)
	if shareCreate.Code != http.StatusOK {
		t.Fatalf("share create: %d %s", shareCreate.Code, shareCreate.Body.String())
	}
	shareBody := decodeMap(t, shareCreate)
	code, _ := shareBody["code"].(string)
	if !strings.HasPrefix(code, "GS1-") {
		t.Fatalf("share create plaintext code missing: %v", shareBody)
	}
	// Activity and logs must not contain the plaintext share code or core passkey.
	logDir := filepath.Join(dir, "logs")
	if err := os.MkdirAll(logDir, 0o700); err != nil {
		t.Fatal(err)
	}
	logContent := "startup " + testCorePassKey + " activation GX1-" + strings.Repeat("f", 64) + " share " + code + "\n"
	if err := os.WriteFile(filepath.Join(logDir, "core.log"), []byte(logContent), 0o600); err != nil {
		t.Fatal(err)
	}
	logs := requestJSON(handler, http.MethodGet, "/api/logs?source=core", nil, cookie, "")
	if logs.Code != http.StatusOK {
		t.Fatalf("logs: %d", logs.Code)
	}
	logsText := logs.Body.String()
	for _, secret := range []string{testCorePassKey, code, "GX1-" + strings.Repeat("f", 64)} {
		if strings.Contains(logsText, secret) {
			t.Fatalf("logs leaked secret %q: %s", secret, logsText)
		}
	}
	activity := requestJSON(handler, http.MethodGet, "/api/activity", nil, cookie, "")
	if activity.Code != http.StatusOK || strings.Contains(activity.Body.String(), code) || strings.Contains(activity.Body.String(), testPassword) {
		t.Fatalf("activity leaked secret or failed: %d %s", activity.Code, activity.Body.String())
	}

	// Activation key is passed via stdin and never echoed or logged.
	activateKey := "GX1-" + strings.Repeat("1", 64)
	account.responses["activate"] = `{"name":"TestNode","username":"self-abc","publicKey":"` + strings.Repeat("c", 64) + `","activatedAt":"2026-01-01T00:00:00Z"}`
	rec = requestJSON(handler, http.MethodPost, "/api/account/activate", map[string]any{"key": activateKey}, cookie, csrf)
	if rec.Code != http.StatusOK {
		t.Fatalf("activate: %d %s", rec.Code, rec.Body.String())
	}
	if strings.Contains(rec.Body.String(), activateKey) {
		t.Fatal("activate response echoed activation key")
	}
	inputs := account.inputs["activate"]
	if len(inputs) == 0 || strings.TrimSpace(string(inputs[len(inputs)-1])) != activateKey {
		t.Fatalf("activation key was not passed via stdin exactly: %q", inputs)
	}
	account.errors = map[string]error{"activate": errors.New("server rejected key " + activateKey)}
	rec = requestJSON(handler, http.MethodPost, "/api/account/activate", map[string]any{"key": activateKey}, cookie, csrf)
	if rec.Code != http.StatusBadRequest || strings.Contains(rec.Body.String(), activateKey) {
		t.Fatalf("activation error should be redacted: %d %s", rec.Code, rec.Body.String())
	}
}
