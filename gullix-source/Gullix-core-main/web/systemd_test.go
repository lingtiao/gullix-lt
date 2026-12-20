package web

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
)

type fakeBootService struct {
	mu            sync.Mutex
	supported     bool
	unit          UnitState
	unitErr       error
	enableErr     error
	disableErr    error
	startErr      error
	stopErr       error
	restartErr    error
	lingerEnabled bool
	lingerUser    string
	lingerErr     error
	calls         []string
	lingerCalls   int
	onStart       func()
	onStop        func()
	onRestart     func()
}

func newFakeBootService() *fakeBootService {
	return &fakeBootService{
		supported: true,
		unit: UnitState{
			UnitName: CoreServiceName, Exists: true, LoadState: "loaded",
			UnitFileState: "disabled", ActiveState: "inactive", SubState: "dead",
		},
		lingerUser: "tester",
	}
}

func (f *fakeBootService) Supported() bool {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.supported
}

func (f *fakeBootService) UnitState(context.Context) (UnitState, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.unit, f.unitErr
}

func (f *fakeBootService) EnableUnit(context.Context) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, "enable")
	if f.enableErr != nil {
		return f.enableErr
	}
	f.unit.UnitFileState = "enabled"
	return nil
}

func (f *fakeBootService) DisableUnit(context.Context) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, "disable")
	if f.disableErr != nil {
		return f.disableErr
	}
	f.unit.UnitFileState = "disabled"
	return nil
}

func (f *fakeBootService) StartUnit(context.Context) error {
	f.mu.Lock()
	f.calls = append(f.calls, "start")
	err := f.startErr
	cb := f.onStart
	f.mu.Unlock()
	if err != nil {
		return err
	}
	f.mu.Lock()
	f.unit.ActiveState = "active"
	f.unit.SubState = "running"
	f.mu.Unlock()
	if cb != nil {
		cb()
	}
	return nil
}

func (f *fakeBootService) StopUnit(context.Context) error {
	f.mu.Lock()
	f.calls = append(f.calls, "stop")
	err := f.stopErr
	cb := f.onStop
	f.mu.Unlock()
	if err != nil {
		return err
	}
	f.mu.Lock()
	f.unit.ActiveState = "inactive"
	f.unit.SubState = "dead"
	f.unit.MainPID = 0
	f.mu.Unlock()
	if cb != nil {
		cb()
	}
	return nil
}

func (f *fakeBootService) RestartUnit(context.Context) error {
	f.mu.Lock()
	f.calls = append(f.calls, "restart")
	err := f.restartErr
	cb := f.onRestart
	f.mu.Unlock()
	if err != nil {
		return err
	}
	f.mu.Lock()
	f.unit.ActiveState = "active"
	f.unit.SubState = "running"
	f.mu.Unlock()
	if cb != nil {
		cb()
	}
	return nil
}

func (f *fakeBootService) LingerStatus(context.Context) (bool, string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.lingerCalls++
	return f.lingerEnabled, f.lingerUser, f.lingerErr
}

func (f *fakeBootService) callsCopy() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]string(nil), f.calls...)
}

type fakeCommandExecutor struct {
	mu      sync.Mutex
	calls   []string
	results map[string]CommandResult
	errs    map[string]error
}

func (f *fakeCommandExecutor) Run(_ context.Context, _ []string, name string, args ...string) (CommandResult, error) {
	key := name + " " + strings.Join(args, " ")
	f.mu.Lock()
	f.calls = append(f.calls, key)
	res, hasRes := f.results[key]
	err := f.errs[key]
	f.mu.Unlock()
	if err != nil {
		return CommandResult{}, err
	}
	if !hasRes {
		return CommandResult{ExitCode: 0}, nil
	}
	return res, nil
}

func (f *fakeCommandExecutor) callsCopy() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]string(nil), f.calls...)
}

func systemctlKey(args string) string {
	return "systemctl --user --no-pager " + args
}

func TestSystemdManagerCommandsAndErrors(t *testing.T) {
	showArgs := "show gullix-core.service -p LoadState -p UnitFileState -p ActiveState -p SubState -p FragmentPath -p MainPID"
	showKey := systemctlKey(showArgs)
	runner := &fakeCommandExecutor{results: map[string]CommandResult{}, errs: map[string]error{}}
	runner.results[showKey] = CommandResult{Stdout: "LoadState=loaded\nUnitFileState=enabled\nActiveState=active\nSubState=running\nFragmentPath=/home/tester/.config/systemd/user/gullix-core.service\nMainPID=4321\n"}
	manager := newSystemdManagerForTest(true, runner, "tester", filepath.Join(t.TempDir(), "linger"), "linux")
	state, err := manager.UnitState(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if !state.Exists || state.LoadState != "loaded" || state.UnitFileState != "enabled" || state.ActiveState != "active" || state.SubState != "running" || state.MainPID != 4321 || state.FragmentPath == "" {
		t.Fatalf("unexpected unit state: %+v", state)
	}
	if !strings.Contains(runner.callsCopy()[0], "--user --no-pager show gullix-core.service") {
		t.Fatalf("unexpected show invocation: %v", runner.callsCopy())
	}
	for _, action := range []struct {
		name string
		call func(context.Context) error
	}{{"enable", manager.EnableUnit}, {"disable", manager.DisableUnit}, {"start", manager.StartUnit}, {"stop", manager.StopUnit}, {"restart", manager.RestartUnit}} {
		if err := action.call(context.Background()); err != nil {
			t.Fatalf("%s failed: %v", action.name, err)
		}
		found := false
		for _, call := range runner.callsCopy() {
			if call == systemctlKey(action.name+" gullix-core.service") {
				found = true
			}
		}
		if !found {
			t.Fatalf("missing systemctl call for %s: %v", action.name, runner.callsCopy())
		}
	}

	// Unit not found from show returns a non-existing state without error.
	runner.results[showKey] = CommandResult{Stdout: "LoadState=not-found\nUnitFileState=not-found\nActiveState=inactive\n"}
	state, err = manager.UnitState(context.Background())
	if err != nil || state.Exists {
		t.Fatalf("not-found unit state: %+v err=%v", state, err)
	}
	runner.results[showKey] = CommandResult{ExitCode: 1, Stderr: "Unit gullix-core.service could not be found.\n"}
	state, err = manager.UnitState(context.Background())
	if err != nil || state.Exists {
		t.Fatalf("missing unit should map to Exists=false: %+v err=%v", state, err)
	}

	// Bus/DBus failure is a typed, readable error.
	runner.results[showKey] = CommandResult{ExitCode: 1, Stderr: "Failed to connect to bus: No such file or directory\n"}
	if _, err := manager.UnitState(context.Background()); !errors.Is(err, ErrSystemdUnavailable) || !strings.Contains(err.Error(), "用户级 systemd") {
		t.Fatalf("bus failure mapping: %v", err)
	}
	runner.results[systemctlKey("start gullix-core.service")] = CommandResult{ExitCode: 1, Stderr: "Failed to connect to bus: No such file or directory\n"}
	if err := manager.StartUnit(context.Background()); !errors.Is(err, ErrSystemdUnavailable) {
		t.Fatalf("start bus failure: %v", err)
	}
	runner.results[systemctlKey("enable gullix-core.service")] = CommandResult{ExitCode: 1, Stderr: "Access denied\n"}
	if err := manager.EnableUnit(context.Background()); err == nil || !strings.Contains(err.Error(), "权限不足") {
		t.Fatalf("permission failure mapping: %v", err)
	}
	runner.results[systemctlKey("stop gullix-core.service")] = CommandResult{ExitCode: 1, Stderr: "Unit gullix-core.service not found\n"}
	if err := manager.StopUnit(context.Background()); !errors.Is(err, ErrUnitMissing) {
		t.Fatalf("missing unit action mapping: %v", err)
	}
}

func TestSystemdManagerLingerAndUnsupported(t *testing.T) {
	lingerDir := t.TempDir()
	runner := &fakeCommandExecutor{results: map[string]CommandResult{}, errs: map[string]error{}}
	manager := newSystemdManagerForTest(true, runner, "tester", lingerDir, "linux")
	key := "loginctl --no-pager show-user tester -p Linger"
	runner.results[key] = CommandResult{Stdout: "Linger=yes\n"}
	enabled, user, err := manager.LingerStatus(context.Background())
	if err != nil || !enabled || user != "tester" {
		t.Fatalf("linger yes: %v %q %v", enabled, user, err)
	}
	runner.results[key] = CommandResult{Stdout: "no\n"}
	enabled, _, err = manager.LingerStatus(context.Background())
	if err != nil || enabled {
		t.Fatalf("linger no: %v %v", enabled, err)
	}
	// loginctl failure falls back to /var/lib/systemd/linger/<user>.
	runner.errs[key] = errors.New("loginctl unavailable")
	enabled, _, err = manager.LingerStatus(context.Background())
	if err != nil || enabled {
		t.Fatalf("linger file missing should be false: %v %v", enabled, err)
	}
	if err := os.WriteFile(filepath.Join(lingerDir, "tester"), []byte{}, 0o600); err != nil {
		t.Fatal(err)
	}
	enabled, _, err = manager.LingerStatus(context.Background())
	if err != nil || !enabled {
		t.Fatalf("linger marker file should enable: %v %v", enabled, err)
	}

	// Non-Linux path returns a clear unsupported error and never runs commands.
	disabledRunner := &fakeCommandExecutor{}
	disabled := newSystemdManagerForTest(false, disabledRunner, "tester", lingerDir, "windows")
	if disabled.Supported() {
		t.Fatal("disabled manager must report unsupported")
	}
	if _, err := disabled.UnitState(context.Background()); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("unsupported UnitState: %v", err)
	}
	if err := disabled.EnableUnit(context.Background()); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("unsupported EnableUnit: %v", err)
	}
	if _, _, err := disabled.LingerStatus(context.Background()); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("unsupported LingerStatus: %v", err)
	}
	if len(disabledRunner.callsCopy()) != 0 {
		t.Fatalf("unsupported manager ran commands: %v", disabledRunner.callsCopy())
	}
}

func TestCoreAutostartHTTPAPI(t *testing.T) {
	setup := func(t *testing.T, boot *fakeBootService) (http.Handler, *http.Cookie, string) {
		t.Helper()
		lifecycle := &fakeLifecycle{status: LifecycleStatus{Reachable: false}}
		server, _ := newTestServerWithBoot(t, defaultFakeCore(), lifecycle, &fakeAccount{}, boot)
		h := server.Handler()
		cookie, csrf := loginSession(t, h)
		return h, cookie, csrf
	}

	boot := newFakeBootService()
	h, cookie, csrf := setup(t, boot)
	rec := requestJSON(h, "GET", "/api/settings/core-autostart", nil, cookie, "")
	if rec.Code != 200 {
		t.Fatalf("GET core-autostart: %d %s", rec.Code, rec.Body.String())
	}
	body := decodeMap(t, rec)
	st, _ := body["coreAutostart"].(map[string]any)
	if st["supported"] != true || st["unitExists"] != true || st["enabled"] != false || st["active"] != false || st["systemdManaged"] != false || st["coreReachable"] != false || st["lingerKnown"] != true || st["lingerEnabled"] != false {
		t.Fatalf("unexpected initial autostart status: %v", st)
	}
	if w, _ := st["warning"].(string); w != "" {
		t.Fatalf("disabled unit should not warn about linger: %q", w)
	}

	// CSRF is required like every other authenticated POST.
	if rec := requestJSON(h, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie, ""); rec.Code != 403 {
		t.Fatalf("missing CSRF on core-autostart: %d", rec.Code)
	}
	rec = requestJSON(h, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie, csrf)
	if rec.Code != 200 {
		t.Fatalf("enable autostart: %d %s", rec.Code, rec.Body.String())
	}
	body = decodeMap(t, rec)
	st, _ = body["coreAutostart"].(map[string]any)
	if st["enabled"] != true || st["active"] != true || st["systemdManaged"] != true || st["lingerEnabled"] != false {
		t.Fatalf("unexpected enabled status: %v", st)
	}
	warning, _ := st["warning"].(string)
	if !strings.Contains(warning, "loginctl enable-linger tester") {
		t.Fatalf("missing linger warning: %q", warning)
	}
	message, _ := body["message"].(string)
	if !strings.Contains(message, "已启用核心开机自启") || !strings.Contains(message, "loginctl enable-linger tester") {
		t.Fatalf("missing enable message/warning: %q", message)
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "enable,start" {
		t.Fatalf("enable calls: %s", got)
	}

	rec = requestJSON(h, "GET", "/api/settings", nil, cookie, "")
	if rec.Code != 200 {
		t.Fatalf("GET settings: %d", rec.Code)
	}
	body = decodeMap(t, rec)
	st, _ = body["coreAutostart"].(map[string]any)
	if st["enabled"] != true {
		t.Fatalf("settings coreAutostart missing enabled: %v", st)
	}
	if !strings.Contains(rec.Body.String(), "loginctl enable-linger tester") {
		t.Fatalf("settings response missing linger warning: %s", rec.Body.String())
	}

	rec = requestJSON(h, "POST", "/api/settings/core-autostart", map[string]any{"enabled": false}, cookie, csrf)
	if rec.Code != 200 {
		t.Fatalf("disable autostart: %d %s", rec.Code, rec.Body.String())
	}
	body = decodeMap(t, rec)
	st, _ = body["coreAutostart"].(map[string]any)
	if st["enabled"] != false {
		t.Fatalf("unexpected disabled status: %v", st)
	}
	message, _ = body["message"].(string)
	if !strings.Contains(message, "未被停止") {
		t.Fatalf("disable must explain core is not stopped: %q", message)
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "enable,start,disable" {
		t.Fatalf("disable calls should not stop core: %s", got)
	}
	if w, _ := st["warning"].(string); w != "" {
		t.Fatalf("disabled unit should not keep linger warning: %q", w)
	}

	// Linger enabled removes the warning.
	bootLinger := newFakeBootService()
	bootLinger.lingerEnabled = true
	h2, cookie2, csrf2 := setup(t, bootLinger)
	rec = requestJSON(h2, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie2, csrf2)
	if rec.Code != 200 {
		t.Fatalf("enable with linger: %d %s", rec.Code, rec.Body.String())
	}
	body = decodeMap(t, rec)
	st, _ = body["coreAutostart"].(map[string]any)
	if st["lingerEnabled"] != true {
		t.Fatalf("linger should be true: %v", st)
	}
	if w, _ := st["warning"].(string); w != "" {
		t.Fatalf("linger enabled should not warn: %q", w)
	}

	// Unknown linger state gives a warning instead of pretending autostart works.
	bootLingerUnknown := newFakeBootService()
	bootLingerUnknown.lingerErr = errors.New("无法确认 linger 状态")
	h3, cookie3, csrf3 := setup(t, bootLingerUnknown)
	rec = requestJSON(h3, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie3, csrf3)
	if rec.Code != 200 {
		t.Fatalf("enable with unknown linger: %d %s", rec.Code, rec.Body.String())
	}
	body = decodeMap(t, rec)
	st, _ = body["coreAutostart"].(map[string]any)
	if st["lingerKnown"] != false {
		t.Fatalf("lingerKnown should be false: %v", st)
	}
	if w, _ := st["warning"].(string); !strings.Contains(w, "无法确认 linger 状态") {
		t.Fatalf("unknown linger warning: %q", w)
	}

	// Missing unit and missing/busy/unsupported errors.
	miss := newFakeBootService()
	miss.unit.Exists = false
	h4, cookie4, csrf4 := setup(t, miss)
	rec = requestJSON(h4, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie4, csrf4)
	if rec.Code != 409 || !strings.Contains(rec.Body.String(), "未找到用户级 gullix-core.service") || len(miss.callsCopy()) != 0 {
		t.Fatalf("missing unit enable: %d %s calls=%v", rec.Code, rec.Body.String(), miss.callsCopy())
	}
	if rec := requestJSON(h4, "GET", "/api/settings/core-autostart", nil, cookie4, ""); rec.Code != 200 || !strings.Contains(rec.Body.String(), "未找到用户级 gullix-core.service") {
		t.Fatalf("missing unit status: %d %s", rec.Code, rec.Body.String())
	}

	unsupported := newFakeBootService()
	unsupported.supported = false
	h5, cookie5, csrf5 := setup(t, unsupported)
	rec = requestJSON(h5, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie5, csrf5)
	if rec.Code != 400 || !strings.Contains(rec.Body.String(), "仅支持 Linux") || len(unsupported.callsCopy()) != 0 {
		t.Fatalf("unsupported POST: %d %s", rec.Code, rec.Body.String())
	}
	rec = requestJSON(h5, "GET", "/api/settings/core-autostart", nil, cookie5, "")
	if rec.Code != 200 {
		t.Fatalf("unsupported GET: %d", rec.Code)
	}
	body = decodeMap(t, rec)
	st, _ = body["coreAutostart"].(map[string]any)
	if st["supported"] != false {
		t.Fatalf("unsupported status: %v", st)
	}
	if msg, _ := st["error"].(string); !strings.Contains(msg, "仅支持 Linux") {
		t.Fatalf("unsupported status error: %q", msg)
	}

	busy := newFakeBootService()
	busy.unitErr = fmt.Errorf("%w；请在用户登录会话中运行", ErrSystemdUnavailable)
	h6, cookie6, csrf6 := setup(t, busy)
	rec = requestJSON(h6, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie6, csrf6)
	if rec.Code != 503 || !strings.Contains(rec.Body.String(), "用户级 systemd") || len(busy.callsCopy()) != 0 {
		t.Fatalf("busy systemd enable: %d %s", rec.Code, rec.Body.String())
	}
	if rec := requestJSON(h6, "GET", "/api/settings/core-autostart", nil, cookie6, ""); rec.Code != 200 || !strings.Contains(rec.Body.String(), "用户级 systemd") {
		t.Fatalf("busy systemd status: %d %s", rec.Code, rec.Body.String())
	}

	permission := newFakeBootService()
	permission.enableErr = errors.New("权限不足，无法操作用户级 systemd 服务")
	h7, cookie7, csrf7 := setup(t, permission)
	rec = requestJSON(h7, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie7, csrf7)
	if rec.Code != 403 || !strings.Contains(rec.Body.String(), "权限不足") {
		t.Fatalf("permission enable: %d %s", rec.Code, rec.Body.String())
	}
	if got := strings.Join(permission.callsCopy(), ","); got != "enable" {
		t.Fatalf("permission failure should not continue to start: %s", got)
	}

	startFail := newFakeBootService()
	startFail.startErr = errors.New("unit start failed")
	h8, cookie8, csrf8 := setup(t, startFail)
	rec = requestJSON(h8, "POST", "/api/settings/core-autostart", map[string]any{"enabled": true}, cookie8, csrf8)
	if rec.Code == 200 || !strings.Contains(rec.Body.String(), "已启用核心开机自启，但启动 gullix-core.service 失败") {
		t.Fatalf("start failure response: %d %s", rec.Code, rec.Body.String())
	}
	if got := strings.Join(startFail.callsCopy(), ","); got != "enable,start" {
		t.Fatalf("start failure calls: %s", got)
	}

	// A user unit for a different data directory is reported clearly and is not
	// used for lifecycle operations (lifecycle tests cover the fallback).
	mismatch := newFakeBootService()
	unitFile := filepath.Join(t.TempDir(), "gullix-core.service")
	if err := os.WriteFile(unitFile, []byte("[Service]\nExecStart=/opt/gullix-core --data-dir \"/tmp/some-other-data-dir\" --no-pause\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	mismatch.unit.FragmentPath = unitFile
	h9, cookie9, _ := setup(t, mismatch)
	rec = requestJSON(h9, "GET", "/api/settings/core-autostart", nil, cookie9, "")
	if rec.Code != 200 || !strings.Contains(rec.Body.String(), "数据目录不一致") {
		t.Fatalf("mismatched unit warning: %d %s", rec.Code, rec.Body.String())
	}
}

func TestUnitDataDirParserAndMatching(t *testing.T) {
	dataDir := filepath.Join(t.TempDir(), "gullix data%100$")
	escaped := strings.ReplaceAll(strings.ReplaceAll(strings.ReplaceAll(dataDir, "\\", "\\\\"), "%", "%%"), "$", "$$")
	unitFile := filepath.Join(t.TempDir(), "gullix-core.service")
	line := "ExecStart=\"/opt/my bin/gullix-core\" --data-dir \"" + escaped + "\" --no-pause\n"
	if err := os.WriteFile(unitFile, []byte("[Service]\n"+line), 0o644); err != nil {
		t.Fatal(err)
	}
	state := UnitState{UnitName: CoreServiceName, Exists: true, FragmentPath: unitFile}
	if !unitMatchesDataDir(state, dataDir) {
		t.Fatalf("quoted path with spaces/escaped chars should match: dataDir=%q", dataDir)
	}
	if unitMatchesDataDir(state, filepath.Join(t.TempDir(), "other")) {
		t.Fatal("different data directory must not match")
	}
	if !unitMatchesDataDir(UnitState{}, dataDir) {
		t.Fatal("empty FragmentPath should be treated as matching for injected unit states")
	}
	equalsFile := filepath.Join(t.TempDir(), "core.service")
	if err := os.WriteFile(equalsFile, []byte("ExecStart=/usr/bin/gullix-core --data-dir=/var/lib/gullix --no-pause\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if !unitMatchesDataDir(UnitState{FragmentPath: equalsFile}, "/var/lib/gullix") {
		t.Fatal("--data-dir=value form should match")
	}
}

func TestAccountServiceURLWritesCoreEnvFile(t *testing.T) {
	dir := t.TempDir()
	if err := WriteAccountServiceURL(dir, "https://portal.example.com/"); err != nil {
		t.Fatal(err)
	}
	urlData, err := os.ReadFile(filepath.Join(dir, "config", "account-service-url"))
	if err != nil || strings.TrimSpace(string(urlData)) != "https://portal.example.com" {
		t.Fatalf("account-service-url: %q %v", urlData, err)
	}
	envData, err := os.ReadFile(filepath.Join(dir, "config", "gullix-core.env"))
	if err != nil || strings.TrimSpace(string(envData)) != "GULLIX_PORTAL_URL=https://portal.example.com" {
		t.Fatalf("gullix-core.env: %q %v", envData, err)
	}
	if err := WriteAccountServiceURL(dir, ""); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"account-service-url", "gullix-core.env"} {
		if _, err := os.Stat(filepath.Join(dir, "config", name)); !os.IsNotExist(err) {
			t.Fatalf("%s should be removed after clearing URL", name)
		}
	}
}
