package engine

import (
	"context"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	pb "core/core_grpc"
	JettyNat "core/jetty_nat"
	"core/tun"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

type rpcFakeTunDirectBackend struct {
	mu           sync.Mutex
	diag         tun.TunDirectDiagnostics
	ensureCalls  int
	removeCalls  int
	disableCalls [][]string
	ensureErr    error
	removeErr    error
}

func rpcOkTunDirectRules() []tun.TunDirectRuleState {
	rules := make([]tun.TunDirectRuleState, 0, 3)
	for _, spec := range tun.TunDirectRuleSpecs() {
		rules = append(rules, tun.TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
			State:         "ok",
			Detail:        "规则已启用且仅允许 10.240.0.0/16 入站",
			Exists:        true,
			Enabled:       true,
			Matches:       true,
		})
	}
	return rules
}

func rpcMissingTunDirectRules() []tun.TunDirectRuleState {
	rules := make([]tun.TunDirectRuleState, 0, 3)
	for _, spec := range tun.TunDirectRuleSpecs() {
		rules = append(rules, tun.TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
			State:         "missing",
			Detail:        "未找到规则",
		})
	}
	return rules
}

func (f *rpcFakeTunDirectBackend) EnsureRules() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ensureCalls++
	if f.ensureErr != nil {
		return f.ensureErr
	}
	f.diag.Rules = rpcOkTunDirectRules()
	return nil
}

func (f *rpcFakeTunDirectBackend) RemoveRules() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.removeCalls++
	if f.removeErr != nil {
		return f.removeErr
	}
	f.diag.Rules = rpcMissingTunDirectRules()
	return nil
}

func (f *rpcFakeTunDirectBackend) Diagnose() (tun.TunDirectDiagnostics, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	out := f.diag
	out.Rules = append([]tun.TunDirectRuleState(nil), f.diag.Rules...)
	out.BlockConflicts = append([]tun.TunDirectBlockConflict(nil), f.diag.BlockConflicts...)
	out.LoopbackListeners = append([]tun.TunDirectListener(nil), f.diag.LoopbackListeners...)
	out.ExposedListeners = append([]tun.TunDirectListener(nil), f.diag.ExposedListeners...)
	return out, nil
}

func (f *rpcFakeTunDirectBackend) DisableBlockRules(names []string) ([]string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.disableCalls = append(f.disableCalls, append([]string(nil), names...))
	wanted := make(map[string]bool, len(names))
	for _, name := range names {
		wanted[name] = true
	}
	kept := make([]tun.TunDirectBlockConflict, 0, len(f.diag.BlockConflicts))
	for _, conflict := range f.diag.BlockConflicts {
		if !wanted[conflict.Name] {
			kept = append(kept, conflict)
		}
	}
	f.diag.BlockConflicts = kept
	return append([]string(nil), names...), nil
}

func (f *rpcFakeTunDirectBackend) counts() (ensure, remove, disable int) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.ensureCalls, f.removeCalls, len(f.disableCalls)
}

func (f *rpcFakeTunDirectBackend) lastDisableCall() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.disableCalls) == 0 {
		return nil
	}
	return append([]string(nil), f.disableCalls[len(f.disableCalls)-1]...)
}

func installRPCFakeBackend(t *testing.T, backend *rpcFakeTunDirectBackend) {
	t.Helper()
	restore := tun.SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)
}

func stubTunDirectManager(tunOn bool) *JettyNat.NatInfoManager {
	cfg := &JettyNat.AppConfig{}
	cfg.Tun.On = tunOn
	return &JettyNat.NatInfoManager{Config: cfg}
}

func stubTunDirectPeers(t *testing.T, peers []JettyNat.TunPeerStatus) {
	t.Helper()
	original := tunDirectManagerPeers
	tunDirectManagerPeers = func(m *JettyNat.NatInfoManager) []JettyNat.TunPeerStatus {
		if m == nil {
			return nil
		}
		return peers
	}
	t.Cleanup(func() { tunDirectManagerPeers = original })
}

func rpcOkDiag() tun.TunDirectDiagnostics {
	return tun.TunDirectDiagnostics{
		Platform:  "windows",
		Supported: true,
		Rules:     rpcOkTunDirectRules(),
	}
}

func assertTunDirectNotice(t *testing.T, notice string) {
	t.Helper()
	if strings.TrimSpace(notice) == "" {
		t.Fatal("Notice must never be empty")
	}
	for _, fragment := range []string{"本机", "不代表对端", "未开启 TUN", "显式服务级授权", "0.0.0.0", "TUN 地址", "防火墙", "127.0.0.1"} {
		if !strings.Contains(notice, fragment) {
			t.Errorf("Notice missing %q: %s", fragment, notice)
		}
	}
}

func TestGetTunDirectStatusMapsDiagnosticsAndPeers(t *testing.T) {
	fake := &rpcFakeTunDirectBackend{diag: tun.TunDirectDiagnostics{
		Platform:  "windows",
		Supported: true,
		Rules:     rpcOkTunDirectRules(),
		BlockConflicts: []tun.TunDirectBlockConflict{
			{Name: "Block-A", DisplayName: "Block A", Program: "Any", Protocol: "TCP", LocalPort: "Any", RemoteAddress: "Any", Profile: "Any", Enabled: true, Detail: "阻止规则优先于允许规则；来源 Any 的程控阻止会拦截 TUN 对端"},
			{Name: "Block-B", DisplayName: "Block B", Program: "C:\\app.exe", Protocol: "UDP", LocalPort: "8080", RemoteAddress: "10.240.0.0/16", Profile: "Public", Enabled: true, Detail: "阻止规则优先于允许规则；来源 10.240.0.0/16 与 TUN 网段重叠"},
		},
		LoopbackListeners: []tun.TunDirectListener{
			{Protocol: "TCP", Address: "127.0.0.1", ProcessName: "web", Port: 5432, ProcessID: 111, LoopbackOnly: true},
		},
		ExposedListeners: []tun.TunDirectListener{
			{Protocol: "TCP", Address: "0.0.0.0", ProcessName: "server", Port: 8080, ProcessID: 222, LoopbackOnly: false},
		},
	}}
	installRPCFakeBackend(t, fake)
	peers := []JettyNat.TunPeerStatus{
		{PublicKey: "key-zz", PeerName: "alice", Interface: "gx-iface", LocalIP: "10.240.1.1", RemoteIP: "10.240.1.2", CIDR: "10.240.1.0/24", Active: true},
		{PublicKey: "key-aa", PeerName: "bob", Interface: "gx-iface-2", LocalIP: "10.240.2.1", RemoteIP: "10.240.2.2", CIDR: "10.240.2.0/24", Active: true},
	}
	stubTunDirectPeers(t, peers)
	server := &CoreGrpcServer{coreMgr: stubTunDirectManager(true)}

	before := time.Now().Add(-time.Minute)
	resp, err := server.GetTunDirectStatus(context.Background(), &pb.NullRequest{})
	if err != nil {
		t.Fatalf("GetTunDirectStatus: %v", err)
	}
	if resp.GetPlatform() != "windows" || !resp.GetSupported() || !resp.GetTunEnabled() {
		t.Fatalf("header fields mismatch: %+v", resp)
	}
	if resp.GetRuleState() != "active" {
		t.Fatalf("RuleState=%q, want active", resp.GetRuleState())
	}
	if resp.GetState() != "warning" {
		t.Fatalf("State=%q, want warning because block conflicts exist", resp.GetState())
	}
	if resp.GetRuleDetail() == "" {
		t.Fatal("RuleDetail must be non-empty")
	}
	if resp.GetRemoteVerified() {
		t.Fatal("RemoteVerified must be false")
	}
	checked, err := time.Parse(time.RFC3339, resp.GetCheckedAt())
	if err != nil {
		t.Fatalf("CheckedAt must be RFC3339: %q %v", resp.GetCheckedAt(), err)
	}
	if checked.Before(before) || checked.After(time.Now().Add(time.Minute)) {
		t.Fatalf("CheckedAt out of range: %v", checked)
	}
	assertTunDirectNotice(t, resp.GetNotice())
	summary := resp.GetSummary()
	for _, fragment := range []string{"2 个活跃 TUN 对端", "3/3", "2 条阻止规则冲突", "需注意"} {
		if !strings.Contains(summary, fragment) {
			t.Errorf("Summary %q missing %q", summary, fragment)
		}
	}

	if len(resp.GetPeers()) != 2 {
		t.Fatalf("expected 2 peers, got %d", len(resp.GetPeers()))
	}
	peer := resp.GetPeers()[0]
	if peer.GetPeerName() != "alice" || peer.GetInterface() != "gx-iface" || peer.GetLocalIP() != "10.240.1.1" ||
		peer.GetRemoteIP() != "10.240.1.2" || peer.GetCIDR() != "10.240.1.0/24" || !peer.GetActive() {
		t.Fatalf("peer mapping mismatch: %+v", peer)
	}
	if second := resp.GetPeers()[1]; second.GetPeerName() != "bob" || second.GetCIDR() != "10.240.2.0/24" {
		t.Fatalf("second peer mapping mismatch: %+v", second)
	}

	if len(resp.GetRules()) != 3 {
		t.Fatalf("expected 3 rules, got %d", len(resp.GetRules()))
	}
	rule := resp.GetRules()[0]
	if rule.GetName() != tun.TunDirectRuleNameTCP || rule.GetDisplayName() != tun.TunDirectRuleDisplayTCP ||
		rule.GetProtocol() != "TCP" || rule.GetLocalPort() != "Any" || rule.GetRemoteAddress() != tun.TunDirectOverlayCIDR ||
		rule.GetState() != "ok" || rule.GetDetail() == "" || !rule.GetExists() || !rule.GetEnabled() || !rule.GetMatches() {
		t.Fatalf("rule mapping mismatch: %+v", rule)
	}

	if len(resp.GetBlockConflicts()) != 2 {
		t.Fatalf("expected 2 conflicts, got %d", len(resp.GetBlockConflicts()))
	}
	conflict := resp.GetBlockConflicts()[1]
	if conflict.GetName() != "Block-B" || conflict.GetDisplayName() != "Block B" || conflict.GetProgram() != "C:\\app.exe" ||
		conflict.GetProtocol() != "UDP" || conflict.GetLocalPort() != "8080" || conflict.GetRemoteAddress() != "10.240.0.0/16" ||
		conflict.GetProfile() != "Public" || !conflict.GetEnabled() || conflict.GetDetail() == "" {
		t.Fatalf("conflict mapping mismatch: %+v", conflict)
	}

	if len(resp.GetLoopbackListeners()) != 1 {
		t.Fatalf("expected 1 loopback listener, got %d", len(resp.GetLoopbackListeners()))
	}
	lo := resp.GetLoopbackListeners()[0]
	if lo.GetProtocol() != "TCP" || lo.GetAddress() != "127.0.0.1" || lo.GetProcessName() != "web" ||
		lo.GetPort() != 5432 || lo.GetProcessID() != 111 || !lo.GetLoopbackOnly() {
		t.Fatalf("loopback listener mapping mismatch: %+v", lo)
	}
	if len(resp.GetExposedListeners()) != 1 {
		t.Fatalf("expected 1 exposed listener, got %d", len(resp.GetExposedListeners()))
	}
	ex := resp.GetExposedListeners()[0]
	if ex.GetAddress() != "0.0.0.0" || ex.GetPort() != 8080 || ex.GetProcessID() != 222 || ex.GetLoopbackOnly() || ex.GetProcessName() != "server" {
		t.Fatalf("exposed listener mapping mismatch: %+v", ex)
	}
}

func TestGetTunDirectStatusNilManagerSafe(t *testing.T) {
	fake := &rpcFakeTunDirectBackend{diag: rpcOkDiag()}
	installRPCFakeBackend(t, fake)

	server := &CoreGrpcServer{}
	resp, err := server.GetTunDirectStatus(context.Background(), nil)
	if err != nil {
		t.Fatalf("nil manager status failed: %v", err)
	}
	if resp == nil || resp.GetTunEnabled() || len(resp.GetPeers()) != 0 {
		t.Fatalf("nil manager response mismatch: %+v", resp)
	}
	if !resp.GetSupported() || resp.GetRuleState() != "stale" || resp.GetState() != "warning" {
		t.Fatalf("nil manager diagnostics mismatch: %+v", resp)
	}
	if resp.GetSummary() == "" || resp.GetCheckedAt() == "" || resp.GetRemoteVerified() {
		t.Fatalf("nil manager summary/checkedAt/remoteVerified mismatch: %+v", resp)
	}
	assertTunDirectNotice(t, resp.GetNotice())

	// A real but empty stub manager behaves the same.
	server = &CoreGrpcServer{coreMgr: stubTunDirectManager(false)}
	resp, err = server.GetTunDirectStatus(context.Background(), &pb.NullRequest{})
	if err != nil || resp == nil || resp.GetTunEnabled() || len(resp.GetPeers()) != 0 {
		t.Fatalf("stub manager status mismatch: %+v %v", resp, err)
	}
}

func TestGetTunDirectStatusUnsupportedPlatform(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("default backend on Windows would query the real firewall")
	}
	tun.ResetTunDirectStateForTest()

	server := &CoreGrpcServer{coreMgr: stubTunDirectManager(false)}
	resp, err := server.GetTunDirectStatus(context.Background(), &pb.NullRequest{})
	if err != nil {
		t.Fatalf("unsupported status must not error: %v", err)
	}
	if resp.GetSupported() || resp.GetState() != "unsupported" || resp.GetRuleState() != "unsupported" {
		t.Fatalf("unsupported status mismatch: %+v", resp)
	}
	if resp.GetPlatform() == "" || !strings.Contains(resp.GetRuleDetail(), tun.TunDirectOverlayCIDR) {
		t.Fatalf("unsupported detail mismatch: %+v", resp)
	}
	assertTunDirectNotice(t, resp.GetNotice())
	if len(resp.GetRules()) != 3 {
		t.Fatalf("unsupported status must still list 3 specs, got %d", len(resp.GetRules()))
	}
}

func TestRepairTunDirectValidation(t *testing.T) {
	fake := &rpcFakeTunDirectBackend{diag: tun.TunDirectDiagnostics{
		Platform:  "windows",
		Supported: true,
		Rules:     rpcOkTunDirectRules(),
		BlockConflicts: []tun.TunDirectBlockConflict{
			{Name: "Block-A", Enabled: true, DisplayName: "Block A", Detail: "阻止规则优先于允许规则"},
		},
	}}
	installRPCFakeBackend(t, fake)
	server := &CoreGrpcServer{coreMgr: stubTunDirectManager(false)}
	ctx := context.Background()

	if _, err := server.RepairTunDirect(ctx, &pb.RepairTunDirectRequest{DisableBlockRuleNames: []string{"Block-A"}}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("missing confirmation must be InvalidArgument, got %v", err)
	} else if !strings.Contains(err.Error(), "需要明确确认") {
		t.Fatalf("confirmation error message mismatch: %v", err)
	}
	if _, _, disable := fake.counts(); disable != 0 {
		t.Fatal("unconfirmed repair must not call disable")
	}

	if _, err := server.RepairTunDirect(ctx, &pb.RepairTunDirectRequest{
		ConfirmDisableBlockConflicts: true,
		DisableBlockRuleNames:        []string{"Not-A-Conflict"},
	}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("unknown block name must be InvalidArgument, got %v", err)
	}
	if _, _, disable := fake.counts(); disable != 0 {
		t.Fatal("unknown block name must not call disable")
	}

	many := make([]string, 33)
	for i := range many {
		many[i] = "Block-A"
	}
	if _, err := server.RepairTunDirect(ctx, &pb.RepairTunDirectRequest{
		ConfirmDisableBlockConflicts: true,
		DisableBlockRuleNames:        many,
	}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("oversized name list must be InvalidArgument, got %v", err)
	}
}

func TestRepairTunDirectDisablesConfirmedConflict(t *testing.T) {
	fake := &rpcFakeTunDirectBackend{diag: tun.TunDirectDiagnostics{
		Platform:  "windows",
		Supported: true,
		Rules:     rpcOkTunDirectRules(),
		BlockConflicts: []tun.TunDirectBlockConflict{
			{Name: "Block-A", DisplayName: "Block A", Enabled: true, Detail: "阻止规则优先于允许规则"},
			{Name: "Block-B", DisplayName: "Block B", Enabled: true, Detail: "阻止规则优先于允许规则"},
		},
	}}
	installRPCFakeBackend(t, fake)
	server := &CoreGrpcServer{coreMgr: stubTunDirectManager(true)}
	ctx := context.Background()

	resp, err := server.RepairTunDirect(ctx, &pb.RepairTunDirectRequest{
		ConfirmDisableBlockConflicts: true,
		DisableBlockRuleNames:        []string{"Block-A"},
	})
	if err != nil {
		t.Fatalf("valid repair failed: %v", err)
	}
	if call := fake.lastDisableCall(); len(call) != 1 || call[0] != "Block-A" {
		t.Fatalf("disable must receive only validated names, got %v", call)
	}
	if len(resp.GetDisabledBlockRules()) != 1 || resp.GetDisabledBlockRules()[0] != "Block-A" {
		t.Fatalf("DisabledBlockRules mismatch: %v", resp.GetDisabledBlockRules())
	}
	if !resp.GetSuccess() {
		t.Fatalf("repair with cleanup should succeed: %s", resp.GetMessage())
	}
	if !strings.Contains(resp.GetMessage(), "已禁用 1 条阻止规则") {
		t.Fatalf("message should describe disabled rules: %q", resp.GetMessage())
	}
	statusResp := resp.GetStatus()
	if statusResp == nil {
		t.Fatal("repair must include fresh status")
	}
	if len(statusResp.GetBlockConflicts()) != 1 || statusResp.GetBlockConflicts()[0].GetName() != "Block-B" {
		t.Fatalf("fresh status must drop disabled conflict: %+v", statusResp.GetBlockConflicts())
	}
	if statusResp.GetRuleState() != "inactive" {
		t.Fatalf("no active peers: repair should clean stale rules and report inactive rules, got %q", statusResp.GetRuleState())
	}
	// Block-B remains enabled, so the overall state must warn about conflicts.
	if statusResp.GetState() != "warning" {
		t.Fatalf("remaining block conflict should keep overall State warning, got %q", statusResp.GetState())
	}
	if statusResp.GetCheckedAt() == "" || statusResp.GetNotice() == "" || statusResp.GetSummary() == "" {
		t.Fatalf("repair status missing derived fields: %+v", statusResp)
	}
	assertTunDirectNotice(t, statusResp.GetNotice())
}

func TestRepairTunDirectWithActivePeerAppliesRules(t *testing.T) {
	fake := &rpcFakeTunDirectBackend{diag: tun.TunDirectDiagnostics{
		Platform:  "windows",
		Supported: true,
		Rules:     rpcMissingTunDirectRules(),
	}}
	installRPCFakeBackend(t, fake)
	server := &CoreGrpcServer{coreMgr: stubTunDirectManager(true)}
	ctx := context.Background()

	if err := tun.EnsureTunDirectRulesFor("iface:test"); err != nil {
		t.Fatalf("ensure: %v", err)
	}
	t.Cleanup(func() {
		tun.ReleaseTunDirectRulesFor("iface:test")
		tun.ShutdownTunDirectCleanup()
	})

	resp, err := server.RepairTunDirect(ctx, nil)
	if err != nil {
		t.Fatalf("nil request repair failed: %v", err)
	}
	if !resp.GetSuccess() || resp.GetStatus().GetRuleState() != "active" || resp.GetStatus().GetState() != "ok" {
		t.Fatalf("active peer repair should apply rules: success=%v state=%q ruleState=%q msg=%q",
			resp.GetSuccess(), resp.GetStatus().GetState(), resp.GetStatus().GetRuleState(), resp.GetMessage())
	}
	if !strings.Contains(resp.GetMessage(), "入站允许规则已应用") {
		t.Fatalf("message should describe applied rules: %q", resp.GetMessage())
	}
	if ensure, _, _ := fake.counts(); ensure < 2 {
		t.Fatalf("repair with active peer must call ensure, calls=%d", ensure)
	}
	if len(resp.GetStatus().GetRules()) != 3 || resp.GetStatus().GetRules()[0].GetState() != "ok" {
		t.Fatalf("fresh status must include ok rules: %+v", resp.GetStatus().GetRules())
	}
}

func TestRepairTunDirectUnsupportedPlatform(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("default backend on Windows would touch the real firewall")
	}
	tun.ResetTunDirectStateForTest()

	server := &CoreGrpcServer{coreMgr: stubTunDirectManager(false)}
	_, err := server.RepairTunDirect(context.Background(), &pb.RepairTunDirectRequest{})
	if status.Code(err) != codes.FailedPrecondition {
		t.Fatalf("unsupported repair must be FailedPrecondition, got %v", err)
	}
}
