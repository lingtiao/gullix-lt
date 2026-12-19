package web

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"
)

type lifecycleCore struct {
	*fakeCore
	mu         sync.Mutex
	reachable  bool
	closeCalls int
}

func newLifecycleCore(reachable bool) *lifecycleCore {
	return &lifecycleCore{fakeCore: &fakeCore{}, reachable: reachable}
}

func (c *lifecycleCore) setReachable(value bool) {
	c.mu.Lock()
	c.reachable = value
	c.mu.Unlock()
}

func (c *lifecycleCore) reachableValue() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.reachable
}

func (c *lifecycleCore) Ping(context.Context) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.reachable {
		return nil
	}
	return errors.New("core offline")
}

func (c *lifecycleCore) CloseCore(context.Context) error {
	c.mu.Lock()
	c.closeCalls++
	c.reachable = false
	c.mu.Unlock()
	return nil
}

func (c *lifecycleCore) closeCount() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.closeCalls
}

func newLifecycleManager(t *testing.T, boot *fakeBootService, core *lifecycleCore) *CoreManager {
	t.Helper()
	dir := t.TempDir()
	writeTestCoreIni(t, dir)
	m := NewCoreManager(dir, filepath.Join(dir, "no-such-gullix-core-binary"), "", true, core, boot)
	m.startTimeout = 1200 * time.Millisecond
	m.stopTimeout = 900 * time.Millisecond
	m.restartDelay = 5 * time.Millisecond
	return m
}

func TestCoreManagerSystemdStartAndAttach(t *testing.T) {
	boot := newFakeBootService()
	core := newLifecycleCore(false)
	boot.onStart = func() { core.setReachable(true) }
	m := newLifecycleManager(t, boot, core)
	msg, err := m.Start(context.Background())
	if err != nil {
		t.Fatalf("Start via systemd failed: %v", err)
	}
	if !strings.Contains(msg, "systemd") {
		t.Fatalf("unexpected start message: %q", msg)
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "start" {
		t.Fatalf("expected one systemd start, got %q", got)
	}
	if err := core.Ping(context.Background()); err != nil {
		t.Fatalf("systemd start should make core reachable: %v", err)
	}
	if core.closeCount() != 0 || m.currentChild() != nil {
		t.Fatal("systemd-managed start must not spawn a Web child or call CloseCore")
	}
	msg, err = m.Start(context.Background())
	if err != nil || !strings.Contains(msg, "已附加现有核心") {
		t.Fatalf("second Start should attach: %q %v", msg, err)
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "start" {
		t.Fatalf("second Start must not start unit again: %q", got)
	}
}

func TestCoreManagerConcurrentStartNoDuplicate(t *testing.T) {
	boot := newFakeBootService()
	core := newLifecycleCore(false)
	boot.onStart = func() {
		time.Sleep(40 * time.Millisecond)
		core.setReachable(true)
	}
	m := newLifecycleManager(t, boot, core)
	var wg sync.WaitGroup
	errs := make(chan error, 2)
	for i := 0; i < 2; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, err := m.Start(context.Background())
			errs <- err
		}()
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Fatalf("concurrent Start failed: %v", err)
		}
	}
	starts := 0
	for _, call := range boot.callsCopy() {
		if call == "start" {
			starts++
		}
	}
	if starts != 1 {
		t.Fatalf("concurrent Start must invoke systemd start exactly once, got %v", boot.callsCopy())
	}
	if core.closeCount() != 0 || m.currentChild() != nil {
		t.Fatal("concurrent Start must not create duplicates")
	}
}

func TestCoreManagerWaitsForActivatingSystemdUnit(t *testing.T) {
	boot := newFakeBootService()
	boot.unit.ActiveState = "activating"
	boot.unit.SubState = "start"
	boot.unit.UnitFileState = "enabled"
	core := newLifecycleCore(false)
	go func() {
		time.Sleep(300 * time.Millisecond)
		core.setReachable(true)
	}()
	m := newLifecycleManager(t, boot, core)
	m.startTimeout = 2 * time.Second
	msg, err := m.Start(context.Background())
	if err != nil {
		t.Fatalf("Start should wait for activating unit: %v", err)
	}
	if !strings.Contains(msg, "已由 systemd 启动") {
		t.Fatalf("unexpected wait message: %q", msg)
	}
	if calls := boot.callsCopy(); len(calls) != 0 {
		t.Fatalf("must not call systemctl start when unit is already activating: %v", calls)
	}
	if m.currentChild() != nil {
		t.Fatal("must not spawn a child core while systemd is activating")
	}

	// If the unit never becomes reachable, Start fails clearly without spawning.
	bootFail := newFakeBootService()
	bootFail.unit.ActiveState = "active"
	coreFail := newLifecycleCore(false)
	mFail := newLifecycleManager(t, bootFail, coreFail)
	mFail.startTimeout = 70 * time.Millisecond
	_, err = mFail.Start(context.Background())
	if err == nil || !strings.Contains(err.Error(), "正在运行或启动中") || !strings.Contains(err.Error(), "未启动第二个核心") {
		t.Fatalf("unexpected error for unruly active unit: %v", err)
	}
	if len(bootFail.callsCopy()) != 0 || mFail.currentChild() != nil {
		t.Fatal("must not start/spawn a duplicate for an active unit")
	}
}

func TestCoreManagerStopUsesSystemd(t *testing.T) {
	boot := newFakeBootService()
	boot.unit.ActiveState = "active"
	boot.unit.SubState = "running"
	boot.unit.MainPID = 4321
	core := newLifecycleCore(true)
	boot.onStop = func() { core.setReachable(false) }
	m := newLifecycleManager(t, boot, core)
	msg, err := m.Stop(context.Background())
	if err != nil {
		t.Fatalf("Stop via systemd failed: %v", err)
	}
	if !strings.Contains(msg, "systemd") || !strings.Contains(msg, "Web 管理界面保持运行") {
		t.Fatalf("unexpected stop message: %q", msg)
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "stop" {
		t.Fatalf("expected systemd stop, got %q", got)
	}
	if core.closeCount() != 0 {
		t.Fatal("systemd-managed stop must not call CloseCore")
	}

	// A systemd stop failure propagates readable text and does not fall back to CloseCore.
	bootErr := newFakeBootService()
	bootErr.unit.ActiveState = "active"
	coreErr := newLifecycleCore(true)
	bootErr.stopErr = errors.New("权限不足，无法操作用户级 systemd 服务")
	mErr := newLifecycleManager(t, bootErr, coreErr)
	_, err = mErr.Stop(context.Background())
	if err == nil || !strings.Contains(err.Error(), "权限不足") {
		t.Fatalf("expected readable stop failure: %v", err)
	}
	if coreErr.closeCount() != 0 {
		t.Fatal("failed systemd stop must not call CloseCore")
	}
}

func TestCoreManagerRestartSystemdAndStandalone(t *testing.T) {
	boot := newFakeBootService()
	boot.unit.ActiveState = "active"
	core := newLifecycleCore(true)
	boot.onRestart = func() { core.setReachable(true) }
	m := newLifecycleManager(t, boot, core)
	msg, err := m.Restart(context.Background())
	if err != nil {
		t.Fatalf("systemd restart failed: %v", err)
	}
	if !strings.Contains(msg, "systemd") {
		t.Fatalf("unexpected restart message: %q", msg)
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "restart" {
		t.Fatalf("expected systemctl restart, got %q", got)
	}
	if core.closeCount() != 0 || m.currentChild() != nil {
		t.Fatal("systemd-managed restart must not call CloseCore or spawn a child")
	}

	// Inactive unit with a standalone core: stop standalone via CloseCore, then
	// start through systemd so only one core owns the control port.
	boot2 := newFakeBootService()
	core2 := newLifecycleCore(true)
	boot2.onStart = func() { core2.setReachable(true) }
	m2 := newLifecycleManager(t, boot2, core2)
	msg, err = m2.Restart(context.Background())
	if err != nil {
		t.Fatalf("standalone-to-systemd restart failed: %v", err)
	}
	if !strings.Contains(msg, "systemd") {
		t.Fatalf("unexpected restart message: %q", msg)
	}
	if got := strings.Join(boot2.callsCopy(), ","); got != "start" {
		t.Fatalf("expected systemctl start after stopping standalone core, got %q", got)
	}
	if core2.closeCount() != 1 || m2.currentChild() != nil {
		t.Fatalf("expected CloseCore once for standalone core, got %d", core2.closeCount())
	}
}

func TestCoreManagerFallbackAndErrorPaths(t *testing.T) {
	// A unit configured for another data directory must not be started; the
	// fallback reaches the independent binary validation instead.
	unitFile := filepath.Join(t.TempDir(), "gullix-core.service")
	if err := os.WriteFile(unitFile, []byte("ExecStart=/opt/gullix-core --data-dir \"/tmp/other-gullix-data\" --no-pause\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	boot := newFakeBootService()
	boot.unit.Exists = true
	boot.unit.FragmentPath = unitFile
	core := newLifecycleCore(false)
	m := newLifecycleManager(t, boot, core)
	_, err := m.Start(context.Background())
	if err == nil || !strings.Contains(err.Error(), "核心可执行文件不可用") {
		t.Fatalf("mismatched unit should fall back to independent start validation: %v", err)
	}
	if len(boot.callsCopy()) != 0 {
		t.Fatalf("mismatched unit must not be started: %v", boot.callsCopy())
	}

	// User systemd unavailable falls back to the existing independent-core path.
	bootUnavailable := newFakeBootService()
	bootUnavailable.unitErr = ErrSystemdUnavailable
	coreUnavailable := newLifecycleCore(false)
	mUnavailable := newLifecycleManager(t, bootUnavailable, coreUnavailable)
	_, err = mUnavailable.Start(context.Background())
	if err == nil || !strings.Contains(err.Error(), "核心可执行文件不可用") {
		t.Fatalf("bus-unavailable fallback should reach independent binary validation: %v", err)
	}
	if len(bootUnavailable.callsCopy()) != 0 {
		t.Fatalf("bus unavailable must not invoke systemctl actions: %v", bootUnavailable.callsCopy())
	}

	// --no-core-autostart prevents any start path.
	bootNoAuto := newFakeBootService()
	coreNoAuto := newLifecycleCore(false)
	mNoAuto := newLifecycleManager(t, bootNoAuto, coreNoAuto)
	mNoAuto.autoStart = false
	_, err = mNoAuto.Start(context.Background())
	if err == nil || !strings.Contains(err.Error(), "禁止 Web 启动核心") {
		t.Fatalf("no-core-autostart should reject Start: %v", err)
	}
	if len(bootNoAuto.callsCopy()) != 0 {
		t.Fatal("no-core-autostart must not call systemctl start")
	}

	// Error from systemctl start propagates without spawning an independent core.
	bootStartErr := newFakeBootService()
	bootStartErr.startErr = errors.New("权限不足，无法操作用户级 systemd 服务")
	coreStartErr := newLifecycleCore(false)
	mStartErr := newLifecycleManager(t, bootStartErr, coreStartErr)
	_, err = mStartErr.Start(context.Background())
	if err == nil || !strings.Contains(err.Error(), "权限不足") || !strings.Contains(err.Error(), "systemd") {
		t.Fatalf("systemd start error must be readable and propagated: %v", err)
	}
	if mStartErr.currentChild() != nil {
		t.Fatal("failed systemd start must not spawn a child core")
	}

	// Stop falls back to CloseCore when user systemd is unavailable.
	bootStopFallback := newFakeBootService()
	bootStopFallback.unitErr = ErrSystemdUnavailable
	coreStopFallback := newLifecycleCore(true)
	mStopFallback := newLifecycleManager(t, bootStopFallback, coreStopFallback)
	msg, err := mStopFallback.Stop(context.Background())
	if err != nil {
		t.Fatalf("standalone stop fallback failed: %v", err)
	}
	if !strings.Contains(msg, "Web 管理界面保持运行") || coreStopFallback.closeCount() != 1 {
		t.Fatalf("expected CloseCore fallback: msg=%q closes=%d", msg, coreStopFallback.closeCount())
	}
	if len(bootStopFallback.callsCopy()) != 0 {
		t.Fatalf("unavailable systemd must not receive stop command: %v", bootStopFallback.callsCopy())
	}
}

func fakeCoreExecutable(t *testing.T) string {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("POSIX shell script fake core is only available on Unix-like systems")
	}
	path := filepath.Join(t.TempDir(), "gullix-core")
	if err := os.WriteFile(path, []byte("#!/bin/sh\nsleep 30\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestCoreManagerBootstrapDisabledDoesNotStartOrSpawn(t *testing.T) {
	boot := newFakeBootService() // UnitFileState disabled, inactive
	core := newLifecycleCore(false)
	dir := t.TempDir()
	writeTestCoreIni(t, dir)
	m := NewCoreManager(dir, fakeCoreExecutable(t), "", true, core, boot)
	m.startTimeout = 80 * time.Millisecond
	m.stopTimeout = 500 * time.Millisecond

	m.Bootstrap(context.Background())

	if calls := boot.callsCopy(); len(calls) != 0 {
		t.Fatalf("disabled core autostart must not start via systemd during Bootstrap: %v", calls)
	}
	if m.currentChild() != nil {
		t.Fatal("disabled core autostart must not spawn an independent core during Bootstrap")
	}
	if core.closeCount() != 0 {
		t.Fatalf("Bootstrap must not stop or close an existing core: closes=%d", core.closeCount())
	}
}

func TestCoreManagerBootstrapEnabledOnlyWaitsAndAttaches(t *testing.T) {
	// Enabled but inactive: systemd owns boot start; Web must not start it.
	boot := newFakeBootService()
	boot.unit.UnitFileState = "enabled"
	core := newLifecycleCore(false)
	boot.onStart = func() { core.setReachable(true) }
	dir := t.TempDir()
	writeTestCoreIni(t, dir)
	m := NewCoreManager(dir, fakeCoreExecutable(t), "", true, core, boot)
	m.startTimeout = 120 * time.Millisecond
	m.Bootstrap(context.Background())
	if calls := boot.callsCopy(); len(calls) != 0 {
		t.Fatalf("enabled unit Bootstrap must not call systemctl start: %v", calls)
	}
	if m.currentChild() != nil {
		t.Fatal("enabled unit Bootstrap must not spawn an independent core")
	}

	// Enabled and activating: Web waits for the existing unit and attaches.
	bootActivating := newFakeBootService()
	bootActivating.unit.UnitFileState = "enabled"
	bootActivating.unit.ActiveState = "activating"
	bootActivating.unit.SubState = "start"
	coreActivating := newLifecycleCore(false)
	go func() {
		time.Sleep(120 * time.Millisecond)
		coreActivating.setReachable(true)
	}()
	dir2 := t.TempDir()
	writeTestCoreIni(t, dir2)
	m2 := NewCoreManager(dir2, fakeCoreExecutable(t), "", true, coreActivating, bootActivating)
	m2.startTimeout = 2 * time.Second
	m2.Bootstrap(context.Background())
	if calls := bootActivating.callsCopy(); len(calls) != 0 {
		t.Fatalf("activating enabled unit must not receive start/restart: %v", calls)
	}
	if m2.currentChild() != nil {
		t.Fatal("activating enabled unit must not spawn a second core")
	}
	if !coreActivating.reachableValue() {
		t.Fatal("Bootstrap should attach to the enabled unit once its control interface becomes ready")
	}
}

func TestCoreManualStartAPIWithDisabledUnitStartsOnce(t *testing.T) {
	boot := newFakeBootService() // disabled, inactive
	core := newLifecycleCore(false)
	boot.onStart = func() { core.setReachable(true) }
	dir := t.TempDir()
	writeTestCoreIni(t, dir)
	m := NewCoreManager(dir, filepath.Join(dir, "no-such-gullix-core-binary"), "", true, core, boot)
	m.startTimeout = 2 * time.Second
	m.stopTimeout = 900 * time.Millisecond

	server, err := NewServer(Config{
		DataDir: dir, Listen: "127.0.0.1:8787", Password: testPassword,
		PasswordFile:  filepath.Join(dir, "config", "web-admin-password"),
		AutoStartCore: true, BootService: boot,
	}, core, m, &fakeAccount{})
	if err != nil {
		t.Fatal(err)
	}
	handler := server.Handler()
	cookie, csrf := loginSession(t, handler)

	rec := requestJSON(handler, "POST", "/api/core/start", nil, cookie, csrf)
	if rec.Code != 200 {
		t.Fatalf("manual POST start with disabled unit failed: %d %s", rec.Code, rec.Body.String())
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "start" {
		t.Fatalf("manual POST start should call systemctl start once without enable, got %q", got)
	}
	if m.currentChild() != nil {
		t.Fatal("manual systemd start must not spawn an independent core")
	}
	state, err := boot.UnitState(context.Background())
	if err != nil || state.UnitFileState != "disabled" {
		t.Fatalf("manual start must not enable core autostart: state=%+v err=%v", state, err)
	}

	// A second manual start while the core is reachable only attaches.
	rec = requestJSON(handler, "POST", "/api/core/start", nil, cookie, csrf)
	if rec.Code != 200 {
		t.Fatalf("second manual POST start failed: %d %s", rec.Code, rec.Body.String())
	}
	if got := strings.Join(boot.callsCopy(), ","); got != "start" {
		t.Fatalf("second manual start must attach without another systemctl start: %q", got)
	}
}
