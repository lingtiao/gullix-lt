package tun

import (
	"errors"
	"strings"
	"sync"
	"testing"
)

func okRuleStates() []TunDirectRuleState {
	states := make([]TunDirectRuleState, 0, 3)
	for _, spec := range TunDirectRuleSpecs() {
		states = append(states, TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
			State:         "ok",
			Detail:        "ok",
			Exists:        true,
			Enabled:       true,
			Matches:       true,
		})
	}
	return states
}

func missingRuleStates() []TunDirectRuleState {
	states := make([]TunDirectRuleState, 0, 3)
	for _, spec := range TunDirectRuleSpecs() {
		states = append(states, TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
			State:         "missing",
			Detail:        "missing",
		})
	}
	return states
}

func supportedDiag(rules []TunDirectRuleState) TunDirectDiagnostics {
	return TunDirectDiagnostics{Platform: "windows", Supported: true, Rules: rules}
}

type fakeTunDirectBackend struct {
	mu           sync.Mutex
	ensureCalls  int
	removeCalls  int
	disableCalls [][]string
	ensureErr    error
	removeErr    error
	diagnoseErr  error
	disableErr   error
	diag         TunDirectDiagnostics
}

func cloneDiagnostics(diag TunDirectDiagnostics) TunDirectDiagnostics {
	out := diag
	out.Rules = append([]TunDirectRuleState(nil), diag.Rules...)
	out.BlockConflicts = append([]TunDirectBlockConflict(nil), diag.BlockConflicts...)
	out.LoopbackListeners = append([]TunDirectListener(nil), diag.LoopbackListeners...)
	out.ExposedListeners = append([]TunDirectListener(nil), diag.ExposedListeners...)
	return out
}

func (f *fakeTunDirectBackend) EnsureRules() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ensureCalls++
	if f.ensureErr != nil {
		return f.ensureErr
	}
	f.diag.Rules = okRuleStates()
	return nil
}

func (f *fakeTunDirectBackend) RemoveRules() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.removeCalls++
	if f.removeErr != nil {
		return f.removeErr
	}
	f.diag.Rules = missingRuleStates()
	return nil
}

func (f *fakeTunDirectBackend) Diagnose() (TunDirectDiagnostics, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.diagnoseErr != nil {
		return TunDirectDiagnostics{}, f.diagnoseErr
	}
	return cloneDiagnostics(f.diag), nil
}

func (f *fakeTunDirectBackend) DisableBlockRules(names []string) ([]string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.disableCalls = append(f.disableCalls, append([]string(nil), names...))
	if f.disableErr != nil {
		return nil, f.disableErr
	}
	wanted := make(map[string]bool, len(names))
	for _, name := range names {
		wanted[name] = true
	}
	kept := make([]TunDirectBlockConflict, 0, len(f.diag.BlockConflicts))
	for _, conflict := range f.diag.BlockConflicts {
		if !wanted[conflict.Name] {
			kept = append(kept, conflict)
		}
	}
	f.diag.BlockConflicts = kept
	return append([]string(nil), names...), nil
}

func (f *fakeTunDirectBackend) setDiag(diag TunDirectDiagnostics) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.diag = cloneDiagnostics(diag)
}

func (f *fakeTunDirectBackend) setRules(rules []TunDirectRuleState) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.diag.Rules = append([]TunDirectRuleState(nil), rules...)
}

func (f *fakeTunDirectBackend) setEnsureErr(err error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ensureErr = err
}

func (f *fakeTunDirectBackend) counts() (ensure, remove int) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.ensureCalls, f.removeCalls
}

func (f *fakeTunDirectBackend) disableCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.disableCalls)
}

func (f *fakeTunDirectBackend) lastDisableCall() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.disableCalls) == 0 {
		return nil
	}
	return append([]string(nil), f.disableCalls[len(f.disableCalls)-1]...)
}

func TestTunDirectSpecs(t *testing.T) {
	specs := TunDirectRuleSpecs()
	if len(specs) != 3 {
		t.Fatalf("expected 3 specs, got %d", len(specs))
	}
	wantNames := []string{TunDirectRuleNameTCP, TunDirectRuleNameUDP, TunDirectRuleNameICMPv4}
	wantDisplays := []string{TunDirectRuleDisplayTCP, TunDirectRuleDisplayUDP, TunDirectRuleDisplayICMPv4}
	wantProtocols := []string{"TCP", "UDP", "ICMPv4"}
	for i, spec := range specs {
		if spec.Name != wantNames[i] || spec.DisplayName != wantDisplays[i] || spec.Protocol != wantProtocols[i] {
			t.Fatalf("spec[%d] mismatch: %+v", i, spec)
		}
		if spec.RemoteAddress != TunDirectOverlayCIDR || TunDirectOverlayCIDR != "10.240.0.0/16" {
			t.Fatalf("spec[%d] remote address = %q", i, spec.RemoteAddress)
		}
		if spec.LocalPort != "Any" || spec.Profile != "Any" || spec.Direction != "Inbound" || spec.Action != "Allow" {
			t.Fatalf("spec[%d] properties unexpected: %+v", i, spec)
		}
		if spec.Program != "Any" || spec.EdgeTraversalPolicy != "Block" || !spec.Enabled {
			t.Fatalf("spec[%d] program/edge/enabled unexpected: %+v", i, spec)
		}
	}
	if TunDirectRuleDescription != "Managed by Gullix: allow inbound traffic from Gullix TUN overlay peers (10.240.0.0/16) only. Removed when TUN closes." {
		t.Fatalf("unexpected description: %q", TunDirectRuleDescription)
	}
}

func TestBuildTunDirectEnsureScript(t *testing.T) {
	script := BuildTunDirectEnsureScript()
	mustContain := []string{
		"-PolicyStore PersistentStore",
		"-RemoteAddress 10.240.0.0/16",
		"-EdgeTraversalPolicy Block",
		"-Direction Inbound",
		"-Action Allow",
		"-Enabled True",
		"-Profile Any",
		"-LocalPort Any",
		"-LocalAddress Any",
		"-Program Any",
		TunDirectRuleDescription,
		TunDirectRuleNameTCP,
		TunDirectRuleNameUDP,
		TunDirectRuleNameICMPv4,
		TunDirectRuleDisplayTCP,
		TunDirectRuleDisplayUDP,
		TunDirectRuleDisplayICMPv4,
		"Remove-NetFirewallRule -PolicyStore PersistentStore -Name $name",
		"Get-NetFirewallRule -PolicyStore PersistentStore -Name $name",
		"New-NetFirewallRule -PolicyStore PersistentStore -Name $name",
		"'unchanged'",
		"'repaired'",
		"'created'",
	}
	for _, fragment := range mustContain {
		if !strings.Contains(script, fragment) {
			t.Errorf("ensure script missing %q", fragment)
		}
	}
	for _, forbidden := range []string{"-RemoteAddress Any", "RemoteAddress Any", "Gullix-Other", "Remove-NetFirewallRule -Name ", "New-NetFirewallRule -Name "} {
		if strings.Contains(script, forbidden) {
			t.Errorf("ensure script contains forbidden %q", forbidden)
		}
	}
}

func TestBuildTunDirectRemoveAndDiagnoseScripts(t *testing.T) {
	remove := BuildTunDirectRemoveScript()
	for _, fragment := range []string{
		"-PolicyStore PersistentStore",
		"Get-NetFirewallRule -PolicyStore PersistentStore -Name $name",
		"Remove-NetFirewallRule -PolicyStore PersistentStore -Name $name",
		TunDirectRuleNameTCP, TunDirectRuleNameUDP, TunDirectRuleNameICMPv4,
	} {
		if !strings.Contains(remove, fragment) {
			t.Errorf("remove script missing %q", fragment)
		}
	}
	if strings.Contains(remove, "Gullix-Other") || strings.Contains(remove, "Any") {
		t.Errorf("remove script must only mention owned rule names")
	}

	diagnose := BuildTunDirectDiagnoseScript()
	for _, fragment := range []string{
		"-PolicyStore PersistentStore",
		"Get-NetFirewallRule -PolicyStore PersistentStore -Direction Inbound -Action Block",
		"Get-NetFirewallPortFilter",
		"Get-NetFirewallAddressFilter",
		"Get-NetFirewallApplicationFilter",
		"Get-NetTCPConnection -State Listen",
		"Get-NetUDPEndpoint",
		"Get-Process",
		"'RULE'", "'BLOCK'", "'LISTEN'",
		TunDirectRuleNameTCP, TunDirectRuleNameUDP, TunDirectRuleNameICMPv4,
	} {
		if !strings.Contains(diagnose, fragment) {
			t.Errorf("diagnose script missing %q", fragment)
		}
	}
}

func TestBuildTunDirectDisableBlockScriptEscapesNames(t *testing.T) {
	names := []string{"Block-A", "Evil'Rule"}
	script := BuildTunDirectDisableBlockScript(names)
	if !strings.Contains(script, "Set-NetFirewallRule -PolicyStore PersistentStore -Name 'Block-A' -Enabled False") {
		t.Errorf("disable script missing plain rule call")
	}
	if !strings.Contains(script, "Set-NetFirewallRule -PolicyStore PersistentStore -Name 'Evil''Rule' -Enabled False") {
		t.Errorf("disable script must single-quote-escape names: %s", script)
	}
	if !strings.Contains(script, "Write-Output (@('DISABLED', 'Block-A') -join $sep)") {
		t.Errorf("disable script missing DISABLED output")
	}
	if !strings.Contains(script, "Get-NetFirewallRule -PolicyStore PersistentStore -Name 'Evil''Rule'") {
		t.Errorf("disable script must validate existence first")
	}
	if strings.Contains(script, "Remove-NetFirewallRule") {
		t.Errorf("disable script must never delete user rules")
	}
	if got := BuildTunDirectDisableBlockScript(nil); strings.Contains(got, "Set-NetFirewallRule") {
		t.Errorf("empty name list must not emit Set-NetFirewallRule")
	}
}

func TestParseTunDirectDiagnoseOutput(t *testing.T) {
	output := strings.Join([]string{
		"RULE\tGullix-TUN-Direct-TCP\tTrue\tTrue\tInbound\tAllow\tAny\tTCP\tAny\t10.240.0.0/16\tAny\tAny\tBlock",
		"RULE\tGullix-TUN-Direct-UDP\tTrue\tFalse\tInbound\tAllow\tPublic,Private\tUDP\t135,139\t10.240.0.0/16,10.240.1.0/24\t\t\t",
		"",
		"BLOCK\tBlock-A\tBlock A\tTrue\tAny\tTCP\t8080\tAny\tAny,Public",
		"LISTEN\tTCP\t127.0.0.1\t5432\t1234\tpostgres",
		"LISTEN\tUDP\t0.0.0.0\t5353\t4321\t",
		"WARNING: unrelated output",
		"RULE\tGullix-TUN-Direct-ICMPv4\tFalse",
	}, "\r\n")
	rules, blocks, listeners := ParseTunDirectDiagnoseOutput(output)
	if len(rules) != 3 {
		t.Fatalf("expected 3 rule records, got %d: %+v", len(rules), rules)
	}
	if !rules[0].Exists || !rules[0].Enabled || rules[0].Direction != "Inbound" || rules[0].Action != "Allow" {
		t.Fatalf("rule[0] parse mismatch: %+v", rules[0])
	}
	if rules[0].Profile != "Any" || rules[0].Protocol != "TCP" || rules[0].LocalPort != "Any" ||
		rules[0].RemoteAddress != "10.240.0.0/16" || rules[0].LocalAddress != "Any" ||
		rules[0].Program != "Any" || rules[0].EdgeTraversalPolicy != "Block" {
		t.Fatalf("rule[0] fields mismatch: %+v", rules[0])
	}
	if !rules[1].Exists || rules[1].Enabled || rules[1].Profile != "Public,Private" ||
		rules[1].LocalPort != "135,139" || rules[1].RemoteAddress != "10.240.0.0/16,10.240.1.0/24" ||
		rules[1].LocalAddress != "" || rules[1].Program != "" || rules[1].EdgeTraversalPolicy != "" {
		t.Fatalf("rule[1] blank/comma parse mismatch: %+v", rules[1])
	}
	if rules[2].Name != TunDirectRuleNameICMPv4 || rules[2].Exists || rules[2].Enabled {
		t.Fatalf("rule[2] short record parse mismatch: %+v", rules[2])
	}
	if len(blocks) != 1 {
		t.Fatalf("expected 1 block record, got %d", len(blocks))
	}
	block := blocks[0]
	if block.Name != "Block-A" || block.DisplayName != "Block A" || !block.Enabled || block.Program != "Any" ||
		block.Protocol != "TCP" || block.LocalPort != "8080" || block.RemoteAddress != "Any" || block.Profile != "Any,Public" {
		t.Fatalf("block parse mismatch: %+v", block)
	}
	if len(listeners) != 2 {
		t.Fatalf("expected 2 listener records, got %d", len(listeners))
	}
	if listeners[0].Protocol != "TCP" || listeners[0].Address != "127.0.0.1" || listeners[0].Port != 5432 ||
		listeners[0].PID != 1234 || listeners[0].ProcessName != "postgres" {
		t.Fatalf("listener[0] mismatch: %+v", listeners[0])
	}
	if listeners[1].Protocol != "UDP" || listeners[1].Address != "0.0.0.0" || listeners[1].Port != 5353 ||
		listeners[1].PID != 4321 || listeners[1].ProcessName != "" {
		t.Fatalf("listener[1] mismatch: %+v", listeners[1])
	}
}

func ruleRecordForSpec(spec TunDirectRuleSpec) TunDirectRuleRecord {
	return TunDirectRuleRecord{
		Name:                spec.Name,
		Exists:              true,
		Enabled:             true,
		Direction:           "Inbound",
		Action:              "Allow",
		Profile:             "Any",
		Protocol:            spec.Protocol,
		LocalPort:           "Any",
		RemoteAddress:       "10.240.0.0/16",
		LocalAddress:        "Any",
		Program:             "Any",
		EdgeTraversalPolicy: "Block",
	}
}

func recordsFromSpecs() []TunDirectRuleRecord {
	specs := TunDirectRuleSpecs()
	records := make([]TunDirectRuleRecord, 0, len(specs))
	for _, spec := range specs {
		records = append(records, ruleRecordForSpec(spec))
	}
	return records
}

func TestEvaluateTunDirectRulesOK(t *testing.T) {
	states := EvaluateTunDirectRules(recordsFromSpecs())
	if len(states) != 3 {
		t.Fatalf("expected 3 states, got %d", len(states))
	}
	for _, state := range states {
		if state.State != "ok" || !state.Exists || !state.Enabled || !state.Matches {
			t.Fatalf("expected ok state, got %+v", state)
		}
		if state.Detail == "" || state.RemoteAddress != TunDirectOverlayCIDR || state.LocalPort != "Any" {
			t.Fatalf("ok state fields mismatch: %+v", state)
		}
	}
}

func TestEvaluateTunDirectRulesStatesAndMismatches(t *testing.T) {
	states := EvaluateTunDirectRules(nil)
	for _, state := range states {
		if state.State != "missing" || state.Exists {
			t.Fatalf("expected missing state, got %+v", state)
		}
		if state.Detail == "" {
			t.Fatalf("missing state must carry a detail")
		}
	}

	// Disabled rule.
	records := recordsFromSpecs()
	records[0].Enabled = false
	states = EvaluateTunDirectRules(records)
	if states[0].State != "disabled" || !states[0].Exists || states[0].Enabled || states[0].Matches {
		t.Fatalf("expected disabled state, got %+v", states[0])
	}
	if states[0].Detail == "" {
		t.Fatalf("disabled state must carry a detail")
	}

	// One spec omitted entirely.
	records = recordsFromSpecs()
	records = append(records[:1], records[2:]...)
	states = EvaluateTunDirectRules(records)
	if states[0].State != "ok" || states[1].State != "missing" || states[2].State != "ok" {
		t.Fatalf("expected UDP missing, got %+v", states)
	}

	type mutation struct {
		name   string
		mutate func(rec *TunDirectRuleRecord)
		want   string
	}
	cases := []mutation{
		{"remote Any", func(rec *TunDirectRuleRecord) { rec.RemoteAddress = "Any" }, "mismatch"},
		{"remote LocalSubnet", func(rec *TunDirectRuleRecord) { rec.RemoteAddress = "LocalSubnet" }, "mismatch"},
		{"remote multi token", func(rec *TunDirectRuleRecord) { rec.RemoteAddress = "10.240.0.0/16,10.240.1.0/24" }, "mismatch"},
		{"remote single ip", func(rec *TunDirectRuleRecord) { rec.RemoteAddress = "10.240.1.5" }, "mismatch"},
		{"remote dotted mask", func(rec *TunDirectRuleRecord) { rec.RemoteAddress = "10.240.0.0/255.255.0.0" }, "ok"},
		{"remote range", func(rec *TunDirectRuleRecord) { rec.RemoteAddress = "10.240.0.0-10.240.255.255" }, "ok"},
		{"wrong protocol", func(rec *TunDirectRuleRecord) { rec.Protocol = "UDP" }, "mismatch"},
		{"lowercase protocol", func(rec *TunDirectRuleRecord) { rec.Protocol = "tcp" }, "ok"},
		{"wrong local port", func(rec *TunDirectRuleRecord) { rec.LocalPort = "443" }, "mismatch"},
		{"wrong direction", func(rec *TunDirectRuleRecord) { rec.Direction = "Outbound" }, "mismatch"},
		{"wrong action", func(rec *TunDirectRuleRecord) { rec.Action = "Block" }, "mismatch"},
		{"profile Private", func(rec *TunDirectRuleRecord) { rec.Profile = "Private" }, "mismatch"},
		{"profile mix", func(rec *TunDirectRuleRecord) { rec.Profile = "Any,Private" }, "mismatch"},
		{"program set", func(rec *TunDirectRuleRecord) { rec.Program = "C:\\app.exe" }, "mismatch"},
		{"edge allow", func(rec *TunDirectRuleRecord) { rec.EdgeTraversalPolicy = "Allow" }, "mismatch"},
		{"edge empty tolerated", func(rec *TunDirectRuleRecord) { rec.EdgeTraversalPolicy = "" }, "ok"},
		{"local address ignored", func(rec *TunDirectRuleRecord) { rec.LocalAddress = "127.0.0.1" }, "ok"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			records := recordsFromSpecs()
			tc.mutate(&records[0])
			result := EvaluateTunDirectRules(records)
			if result[0].State != tc.want {
				t.Fatalf("state=%q want %q (%+v)", result[0].State, tc.want, result[0])
			}
			if tc.want == "mismatch" && result[0].Matches {
				t.Fatalf("mismatch must not report Matches=true: %+v", result[0])
			}
			if result[0].Detail == "" {
				t.Fatalf("detail must not be empty")
			}
		})
	}
}

func blockRecord(name, proto, port, remote, profile string) TunDirectBlockRecord {
	return TunDirectBlockRecord{
		Name:          name,
		DisplayName:   name + " display",
		Enabled:       true,
		Program:       "Any",
		Protocol:      proto,
		LocalPort:     port,
		RemoteAddress: remote,
		Profile:       profile,
	}
}

func TestSelectTunDirectBlockConflicts(t *testing.T) {
	records := []TunDirectBlockRecord{
		blockRecord("z-any", "TCP", "Any", "Any", "Any"),
		blockRecord("a-overlay", "UDP", "8080", "10.240.0.0/16", "Public"),
		blockRecord("b-overlap-cidr", "Any", "Any", "10.240.0.0/24", "Any,Public"),
		blockRecord("c-broad-cidr", "ICMPv4", "445", "10.0.0.0/8", "Public"),
		blockRecord("d-subnet", "TCP", "135,139", "LocalSubnet", "Any"),
		blockRecord("e-range", "TCP", "Any", "10.240.0.0-10.240.255.255", "Public"),
		blockRecord("f-range-partial", "TCP", "1000-2000", "10.239.255.0-10.240.0.5", "Any"),
		blockRecord("g-single-ip", "udp", "Any", "10.240.7.9", "Any"),
		blockRecord("h-comma-remote", "TCP", "Any", "192.168.1.0/24,10.240.0.0/16", "Public"),
		blockRecord("i-192", "TCP", "Any", "192.168.1.0/24", "Any"),
		blockRecord("j-10-other", "TCP", "Any", "10.0.0.0/24", "Any"),
		blockRecord("k-241", "TCP", "Any", "10.241.0.0/16", "Any"),
		blockRecord("l-172", "TCP", "Any", "172.16.0.0/12", "Any"),
		blockRecord("m-ip-other", "TCP", "Any", "192.168.1.5", "Any"),
		blockRecord("n-range-other", "TCP", "Any", "10.241.0.0-10.241.0.9", "Any"),
		blockRecord("o-icmpv6", "ICMPv6", "Any", "Any", "Any"),
		blockRecord("p-private", "TCP", "Any", "Any", "Private"),
		blockRecord("q-domain", "TCP", "Any", "Any", "Domain"),
		blockRecord("r-private-domain", "TCP", "Any", "Any", "Private,Domain"),
	}
	disabled := blockRecord("s-disabled", "TCP", "Any", "Any", "Any")
	disabled.Enabled = false
	records = append(records, disabled)

	conflicts := SelectTunDirectBlockConflicts(records)
	want := []string{
		"a-overlay", "b-overlap-cidr", "c-broad-cidr", "d-subnet", "e-range",
		"f-range-partial", "g-single-ip", "h-comma-remote", "z-any",
	}
	if len(conflicts) != len(want) {
		names := make([]string, 0, len(conflicts))
		for _, c := range conflicts {
			names = append(names, c.Name)
		}
		t.Fatalf("conflict names = %v, want %v", names, want)
	}
	for i, name := range want {
		if conflicts[i].Name != name {
			t.Fatalf("conflict[%d] = %q, want %q (must be sorted by Name)", i, conflicts[i].Name, name)
		}
		if conflicts[i].Detail == "" || !strings.Contains(conflicts[i].Detail, "阻止规则优先于允许规则") {
			t.Fatalf("conflict %q detail must be a Chinese explanation: %q", name, conflicts[i].Detail)
		}
		if !conflicts[i].Enabled {
			t.Fatalf("conflict %q must be enabled", name)
		}
	}
	if !strings.Contains(conflicts[len(conflicts)-1].Detail, "Any") {
		t.Fatalf("Any-source conflict detail should mention Any: %q", conflicts[len(conflicts)-1].Detail)
	}
	// Deterministic regardless of input order.
	reversed := make([]TunDirectBlockRecord, len(records))
	for i := range records {
		reversed[len(records)-1-i] = records[i]
	}
	again := SelectTunDirectBlockConflicts(reversed)
	for i := range again {
		if again[i].Name != conflicts[i].Name {
			t.Fatalf("conflict selection is not deterministic at %d", i)
		}
	}
}

func TestClassifyTunDirectListenerRecords(t *testing.T) {
	records := []TunDirectListenerRecord{
		{Protocol: "TCP", Address: "127.0.0.1", Port: 8080, PID: 100, ProcessName: "app"},
		{Protocol: "TCP", Address: "::1", Port: 8080, PID: 100, ProcessName: "app"},
		{Protocol: "TCP", Address: "0.0.0.0", Port: 9090, PID: 200, ProcessName: "srv"},
		{Protocol: "UDP", Address: "127.0.0.1", Port: 7000, PID: 300, ProcessName: "mixed"},
		{Protocol: "UDP", Address: "10.240.1.5", Port: 7000, PID: 300, ProcessName: "mixed"},
		{Protocol: "TCP", Address: "127.0.0.1", Port: 1111, PID: 1, ProcessName: "gullix-core"},
		{Protocol: "TCP", Address: "0.0.0.0", Port: 1112, PID: 2, ProcessName: "Gullix-Core.exe"},
		{Protocol: "TCP", Address: "127.0.0.1", Port: 1113, PID: 3, ProcessName: "gullix_desktop"},
		{Protocol: "TCP", Address: "127.0.0.1", Port: 5432, PID: 400, ProcessName: "postgres"},
		{Protocol: "TCP", Address: "127.0.0.2", Port: 5432, PID: 400, ProcessName: "postgres"},
	}
	loopback, exposed := ClassifyTunDirectListenerRecords(records)
	if len(loopback) != 2 || len(exposed) != 2 {
		t.Fatalf("loopback=%d exposed=%d, want 2/2: %+v %+v", len(loopback), len(exposed), loopback, exposed)
	}
	if loopback[0].Port != 5432 || loopback[1].Port != 8080 {
		t.Fatalf("loopback not sorted by port: %+v", loopback)
	}
	if loopback[1].ProcessID != 100 || loopback[1].Protocol != "TCP" || loopback[1].ProcessName != "app" {
		t.Fatalf("loopback group mismatch: %+v", loopback[1])
	}
	if !loopback[1].LoopbackOnly || !strings.Contains(loopback[1].Address, "127.0.0.1") || !strings.Contains(loopback[1].Address, "::1") {
		t.Fatalf("loopback group addresses mismatch: %+v", loopback[1])
	}
	if loopback[0].ProcessName != "postgres" || !loopback[0].LoopbackOnly || !strings.Contains(loopback[0].Address, "127.0.0.2") {
		t.Fatalf("loopback postgres entry mismatch: %+v", loopback[0])
	}
	if exposed[0].Port != 7000 || exposed[0].LoopbackOnly || exposed[0].Protocol != "UDP" {
		t.Fatalf("mixed entry must be exposed: %+v", exposed[0])
	}
	if exposed[1].Port != 9090 || exposed[1].LoopbackOnly || exposed[1].Address != "0.0.0.0" || exposed[1].ProcessName != "srv" {
		t.Fatalf("wildcard entry mismatch: %+v", exposed[1])
	}
	for _, listener := range exposed {
		if listener.ProcessName == "gullix-core" || strings.Contains(strings.ToLower(listener.ProcessName), "gullix") {
			t.Fatalf("own control listener must be skipped: %+v", listener)
		}
	}
}

func TestClassifyTunDirectListenerRecordsCap(t *testing.T) {
	records := make([]TunDirectListenerRecord, 0, 160)
	for i := 0; i < 80; i++ {
		records = append(records, TunDirectListenerRecord{
			Protocol: "TCP", Address: "127.0.0.1", Port: uint32(20000 + i), PID: uint32(1000 + i), ProcessName: "looper",
		})
		records = append(records, TunDirectListenerRecord{
			Protocol: "TCP", Address: "0.0.0.0", Port: uint32(30000 + i), PID: uint32(2000 + i), ProcessName: "exposed",
		})
	}
	loopback, exposed := ClassifyTunDirectListenerRecords(records)
	if len(loopback) != 64 || len(exposed) != 64 {
		t.Fatalf("caps must be 64, got loopback=%d exposed=%d", len(loopback), len(exposed))
	}
	if loopback[0].Port != 20000 || loopback[63].Port != 20063 {
		t.Fatalf("loopback cap must keep lowest sorted ports: first=%d last=%d", loopback[0].Port, loopback[63].Port)
	}
	if exposed[0].Port != 30000 || exposed[63].Port != 30063 {
		t.Fatalf("exposed cap must keep lowest sorted ports: first=%d last=%d", exposed[0].Port, exposed[63].Port)
	}
}

func TestComposeTunDirectStatus(t *testing.T) {
	okRules := okRuleStates()
	missingRules := missingRuleStates()
	conflicts := []TunDirectBlockConflict{{Name: "a"}, {Name: "b"}}

	cases := []struct {
		name          string
		diag          TunDirectDiagnostics
		peers         int
		tunEnabled    bool
		wantState     string
		wantRuleState string
		substrings    []string
	}{
		{
			name:          "unsupported",
			diag:          TunDirectDiagnostics{Platform: "linux", Supported: false, Rules: missingRules},
			wantState:     "unsupported",
			wantRuleState: "unsupported",
			substrings:    []string{"不支持", "0 个活跃", "0 条阻止规则冲突"},
		},
		{
			name:          "error",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, RuleState: "error", RuleDetail: "boom", Rules: okRules},
			peers:         1,
			tunEnabled:    true,
			wantState:     "error",
			wantRuleState: "error",
			substrings:    []string{"检测失败", "1 个活跃"},
		},
		{
			name:          "active ok",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, RuleState: "active", Rules: okRules},
			peers:         2,
			tunEnabled:    true,
			wantState:     "ok",
			wantRuleState: "active",
			substrings:    []string{"2 个活跃 TUN 对端", "3/3", "0 条阻止规则冲突", "已开启"},
		},
		{
			name:          "active with conflicts",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, RuleState: "active", Rules: okRules, BlockConflicts: conflicts},
			peers:         2,
			tunEnabled:    true,
			wantState:     "warning",
			wantRuleState: "active",
			substrings:    []string{"2 条阻止规则冲突"},
		},
		{
			name:          "degraded",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, RuleState: "degraded", Rules: missingRules},
			peers:         1,
			tunEnabled:    true,
			wantState:     "warning",
			wantRuleState: "degraded",
			substrings:    []string{"需注意", "0/3"},
		},
		{
			name:          "stale",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, RuleState: "stale", Rules: okRules},
			peers:         0,
			wantState:     "warning",
			wantRuleState: "stale",
			substrings:    []string{"0 个活跃", "3/3"},
		},
		{
			name:          "inactive",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, RuleState: "inactive", Rules: missingRules},
			wantState:     "inactive",
			wantRuleState: "inactive",
			substrings:    []string{"未启用", "已关闭"},
		},
		{
			name:          "derive active from rules",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, Rules: okRules},
			peers:         1,
			tunEnabled:    true,
			wantState:     "ok",
			wantRuleState: "active",
			substrings:    []string{"1 个活跃"},
		},
		{
			name:          "derive stale from rules",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, Rules: okRules},
			wantState:     "warning",
			wantRuleState: "stale",
			substrings:    []string{"需注意"},
		},
		{
			name:          "derive inactive",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, Rules: missingRules},
			wantState:     "inactive",
			wantRuleState: "inactive",
			substrings:    []string{"0/3"},
		},
		{
			name:          "derive degraded",
			diag:          TunDirectDiagnostics{Platform: "windows", Supported: true, Rules: missingRules},
			peers:         2,
			tunEnabled:    true,
			wantState:     "warning",
			wantRuleState: "degraded",
			substrings:    []string{"2 个活跃"},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := ComposeTunDirectStatus(tc.diag, tc.peers, tc.tunEnabled)
			if got.State != tc.wantState || got.RuleState != tc.wantRuleState {
				t.Fatalf("state=%q ruleState=%q, want %q/%q", got.State, got.RuleState, tc.wantState, tc.wantRuleState)
			}
			if got.Summary == "" || got.RuleDetail == "" {
				t.Fatalf("summary and rule detail must be non-empty: %+v", got)
			}
			for _, substring := range tc.substrings {
				if !strings.Contains(got.Summary, substring) {
					t.Errorf("summary %q missing %q", got.Summary, substring)
				}
			}
			if tc.wantRuleState == "stale" && !strings.Contains(got.RuleDetail, "残留") {
				t.Errorf("stale rule detail %q should mention 残留", got.RuleDetail)
			}
		})
	}
}

func TestTunDirectLifecycleRefcount(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: supportedDiag(missingRuleStates())}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if err := EnsureTunDirectRulesFor("iface:a"); err != nil {
		t.Fatalf("ensure iface:a: %v", err)
	}
	if err := EnsureTunDirectRulesFor("iface:a"); err != nil {
		t.Fatalf("duplicate ensure iface:a: %v", err)
	}
	if ensure, _ := backend.counts(); ensure != 1 {
		t.Fatalf("duplicate ensure must be idempotent, ensure calls=%d", ensure)
	}
	if err := EnsureTunDirectRulesFor("iface:b"); err != nil {
		t.Fatalf("ensure iface:b: %v", err)
	}
	if ensure, _ := backend.counts(); ensure != 1 {
		t.Fatalf("second peer must not re-run ensure, calls=%d", ensure)
	}
	if got := ActiveTunDirectPeers(); got != 2 {
		t.Fatalf("active peers=%d, want 2", got)
	}
	if diag := TunDirectDiagnose(false); diag.RuleState != "active" {
		t.Fatalf("internal peer refcount must drive active state, got %q", diag.RuleState)
	}

	ReleaseTunDirectRulesFor("iface:a")
	if _, remove := backend.counts(); remove != 0 {
		t.Fatalf("rules removed while a peer is still active")
	}
	ReleaseTunDirectRulesFor("iface:a") // unknown id: idempotent, no remove
	if _, remove := backend.counts(); remove != 0 {
		t.Fatalf("unknown release must be a no-op")
	}
	if got := ActiveTunDirectPeers(); got != 1 {
		t.Fatalf("active peers=%d, want 1", got)
	}
	ReleaseTunDirectRulesFor("iface:b")
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("remove must run once when the last peer leaves, calls=%d", remove)
	}
	if got := ActiveTunDirectPeers(); got != 0 {
		t.Fatalf("active peers=%d, want 0", got)
	}
	ReleaseTunDirectRulesFor("iface:never")
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("releasing an unknown peer must not remove rules again")
	}
}

func TestTunDirectEnsureFailureRecordedAndCleared(t *testing.T) {
	backend := &fakeTunDirectBackend{
		diag:      supportedDiag(missingRuleStates()),
		ensureErr: errors.New("access denied"),
	}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if err := EnsureTunDirectRulesFor("iface:x"); err == nil || !strings.Contains(err.Error(), "access denied") {
		t.Fatalf("expected ensure error to surface, got %v", err)
	}
	diag := TunDirectDiagnose(true)
	if diag.RuleState != "error" || !strings.Contains(diag.RuleDetail, "access denied") {
		t.Fatalf("diagnostics must report ensure error, got %+v", diag)
	}

	backend.setEnsureErr(nil)
	if err := EnsureTunDirectRulesFor("iface:x"); err != nil {
		t.Fatalf("retry after failure should succeed: %v", err)
	}
	if ensure, _ := backend.counts(); ensure != 2 {
		t.Fatalf("duplicate ensure after failure must retry, calls=%d", ensure)
	}
	diag = TunDirectDiagnose(true)
	if diag.RuleState != "active" {
		t.Fatalf("error must be cleared after success, got %+v", diag)
	}
	ReleaseTunDirectRulesFor("iface:x")
}

func TestTunDirectReleaseFailureRecorded(t *testing.T) {
	backend := &fakeTunDirectBackend{
		diag:      supportedDiag(okRuleStates()),
		removeErr: errors.New("remove failed"),
	}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if err := EnsureTunDirectRulesFor("iface:x"); err != nil {
		t.Fatalf("ensure: %v", err)
	}
	ReleaseTunDirectRulesFor("iface:x")
	diag := TunDirectDiagnose(false)
	if diag.RuleState != "error" || !strings.Contains(diag.RuleDetail, "remove failed") {
		t.Fatalf("release failure must surface in diagnostics, got %+v", diag)
	}
}

func TestTunDirectDiagnoseStates(t *testing.T) {
	backend := &fakeTunDirectBackend{}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	backend.setDiag(supportedDiag(okRuleStates()))
	if got := TunDirectDiagnose(false); got.RuleState != "stale" || got.RuleDetail == "" {
		t.Fatalf("expected stale with existing rules and no peers, got %+v", got)
	}

	partial := okRuleStates()
	partial[1] = missingRuleStates()[1]
	backend.setRules(partial)
	if got := TunDirectDiagnose(true); got.RuleState != "degraded" {
		t.Fatalf("expected degraded when a rule is missing, got %+v", got)
	}

	backend.setRules(okRuleStates())
	if got := TunDirectDiagnose(true); got.RuleState != "active" {
		t.Fatalf("expected active, got %+v", got)
	}

	backend.setRules(missingRuleStates())
	if got := TunDirectDiagnose(false); got.RuleState != "inactive" {
		t.Fatalf("expected inactive, got %+v", got)
	}
}

func TestTunDirectDiagnoseBackendError(t *testing.T) {
	backend := &fakeTunDirectBackend{diagnoseErr: errors.New("firewall service down")}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	diag := TunDirectDiagnose(true)
	if !diag.Supported || diag.Platform == "" {
		t.Fatalf("diagnose error should still report a supported platform: %+v", diag)
	}
	if diag.RuleState != "error" || !strings.Contains(diag.RuleDetail, "firewall service down") {
		t.Fatalf("diagnose error must set RuleState error and detail: %+v", diag)
	}
	if len(diag.Rules) != 3 {
		t.Fatalf("diagnose error must still list 3 rule specs, got %d", len(diag.Rules))
	}
	for _, rule := range diag.Rules {
		if rule.State != "error" {
			t.Fatalf("rule state must be error, got %+v", rule)
		}
	}
	if len(diag.BlockConflicts) != 0 || len(diag.LoopbackListeners) != 0 || len(diag.ExposedListeners) != 0 {
		t.Fatalf("diagnose error must not populate conflicts/listeners: %+v", diag)
	}
}

func TestRepairTunDirectValidation(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: TunDirectDiagnostics{
		Platform:       "windows",
		Supported:      true,
		Rules:          okRuleStates(),
		BlockConflicts: []TunDirectBlockConflict{{Name: "Block-A", Enabled: true}},
	}}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if _, err := RepairTunDirect([]string{"Block-A"}, false); err == nil ||
		!strings.Contains(err.Error(), "需要明确确认") || !errors.Is(err, ErrTunDirectInvalid) {
		t.Fatalf("missing confirmation must be rejected with 需要明确确认, got %v", err)
	}
	if backend.disableCount() != 0 {
		t.Fatalf("unconfirmed repair must not call disable")
	}

	if _, err := RepairTunDirect([]string{"Block-Unknown"}, true); err == nil || !errors.Is(err, ErrTunDirectInvalid) {
		t.Fatalf("unknown block name must be rejected, got %v", err)
	}
	if backend.disableCount() != 0 {
		t.Fatalf("unknown block name must not call disable")
	}

	many := make([]string, 33)
	for i := range many {
		many[i] = "Block-A"
	}
	if _, err := RepairTunDirect(many, true); err == nil || !errors.Is(err, ErrTunDirectInvalid) {
		t.Fatalf("more than 32 names must be rejected, got %v", err)
	}
	if backend.disableCount() != 0 {
		t.Fatalf("oversized request must not call disable")
	}
}

func TestRepairTunDirectDisablesOnlyValidatedNames(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: TunDirectDiagnostics{
		Platform:  "windows",
		Supported: true,
		Rules:     okRuleStates(),
		BlockConflicts: []TunDirectBlockConflict{
			{Name: "Block-A", Enabled: true},
			{Name: "Block-B", Enabled: true},
		},
	}}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	result, err := RepairTunDirect([]string{"Block-A", "Block-A"}, true)
	if err != nil {
		t.Fatalf("repair failed: %v", err)
	}
	if got := backend.lastDisableCall(); len(got) != 1 || got[0] != "Block-A" {
		t.Fatalf("disable must receive only the validated unique names, got %v", got)
	}
	if len(result.DisabledBlockRules) != 1 || result.DisabledBlockRules[0] != "Block-A" {
		t.Fatalf("disabled block rules mismatch: %v", result.DisabledBlockRules)
	}
	if len(result.Diagnostics.BlockConflicts) != 1 || result.Diagnostics.BlockConflicts[0].Name != "Block-B" {
		t.Fatalf("fresh diagnostics must drop disabled conflict: %+v", result.Diagnostics.BlockConflicts)
	}
	// No active peers and owned rules existed: stale cleanup must run.
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("stale cleanup remove calls=%d, want 1", remove)
	}
	if result.Diagnostics.RuleState != "inactive" {
		t.Fatalf("expected inactive after cleanup, got %q", result.Diagnostics.RuleState)
	}
}

func TestRepairTunDirectStaleCleanupAndActiveEnsure(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: supportedDiag(okRuleStates())}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	// Zero active peers with residual owned rules: remove them.
	result, err := RepairTunDirect(nil, false)
	if err != nil {
		t.Fatalf("stale repair failed: %v", err)
	}
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("expected stale cleanup remove, calls=%d", remove)
	}
	if result.Diagnostics.RuleState != "inactive" {
		t.Fatalf("expected inactive after stale cleanup, got %q", result.Diagnostics.RuleState)
	}

	// Active peer: ensure must be applied again.
	backend.setRules(missingRuleStates())
	if err := EnsureTunDirectRulesFor("iface:p"); err != nil {
		t.Fatalf("ensure: %v", err)
	}
	ensureBefore, _ := backend.counts()
	result, err = RepairTunDirect(nil, false)
	if err != nil {
		t.Fatalf("active repair failed: %v", err)
	}
	if ensureAfter, _ := backend.counts(); ensureAfter != ensureBefore+1 {
		t.Fatalf("active repair must re-run ensure, before=%d after=%d", ensureBefore, ensureAfter)
	}
	if result.Diagnostics.RuleState != "active" {
		t.Fatalf("expected active after repair with active peer, got %q", result.Diagnostics.RuleState)
	}
	ReleaseTunDirectRulesFor("iface:p")
}

func TestRepairTunDirectUnsupported(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: TunDirectDiagnostics{Platform: "linux", Supported: false}}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if _, err := RepairTunDirect(nil, false); err == nil || !errors.Is(err, ErrTunDirectUnsupported) {
		t.Fatalf("unsupported platform must return ErrTunDirectUnsupported, got %v", err)
	}
	if ensure, remove := backend.counts(); ensure != 0 || remove != 0 {
		t.Fatalf("unsupported repair must not touch rules")
	}
}

func TestShutdownTunDirectCleanup(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: supportedDiag(missingRuleStates())}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	// Never used: shutdown must not touch the backend.
	ShutdownTunDirectCleanup()
	if ensure, remove := backend.counts(); ensure != 0 || remove != 0 {
		t.Fatalf("shutdown on unused TUN must be a no-op, ensure=%d remove=%d", ensure, remove)
	}

	// Rules ensured and a peer is still active: shutdown must remove once.
	if err := EnsureTunDirectRulesFor("iface:a"); err != nil {
		t.Fatalf("ensure: %v", err)
	}
	ensureBefore, _ := backend.counts()
	ShutdownTunDirectCleanup()
	ensureAfter, removeAfter := backend.counts()
	if ensureAfter != ensureBefore {
		t.Fatalf("shutdown must not call ensure, before=%d after=%d", ensureBefore, ensureAfter)
	}
	if removeAfter != 1 {
		t.Fatalf("shutdown must remove rules once, remove calls=%d", removeAfter)
	}
	if got := ActiveTunDirectPeers(); got != 0 {
		t.Fatalf("shutdown must clear the active set, got %d peers", got)
	}

	// Second call is idempotent.
	ShutdownTunDirectCleanup()
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("second shutdown must not remove again, remove calls=%d", remove)
	}

	// A new Ensure after shutdown works again (everEnsured reset).
	if err := EnsureTunDirectRulesFor("iface:a"); err != nil {
		t.Fatalf("ensure after shutdown: %v", err)
	}
	if ensure, _ := backend.counts(); ensure != ensureBefore+1 {
		t.Fatalf("ensure after shutdown must call backend, calls=%d", ensure)
	}
	if diag := TunDirectDiagnose(false); diag.RuleState == "error" {
		t.Fatalf("shutdown must clear prior errors, got %+v", diag)
	}
	ShutdownTunDirectCleanup()
	if _, remove := backend.counts(); remove != 2 {
		t.Fatalf("shutdown after new ensure must remove again, remove calls=%d", remove)
	}
}

func TestShutdownTunDirectCleanupRecordsError(t *testing.T) {
	backend := &fakeTunDirectBackend{
		diag:      supportedDiag(missingRuleStates()),
		removeErr: errors.New("cleanup denied"),
	}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if err := EnsureTunDirectRulesFor("iface:a"); err != nil {
		t.Fatalf("ensure: %v", err)
	}
	ShutdownTunDirectCleanup() // must not panic
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("shutdown must attempt remove once, calls=%d", remove)
	}
	if got := ActiveTunDirectPeers(); got != 0 {
		t.Fatalf("shutdown must clear the active set even on failure, got %d peers", got)
	}
	diag := TunDirectDiagnose(false)
	if diag.RuleState != "error" || !strings.Contains(diag.RuleDetail, "cleanup denied") {
		t.Fatalf("shutdown remove error must be recorded in diagnostics, got %+v", diag)
	}
	ShutdownTunDirectCleanup()
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("second shutdown must be idempotent, remove calls=%d", remove)
	}
}

func TestShutdownTunDirectCleanupAfterLastReleaseIsNoop(t *testing.T) {
	backend := &fakeTunDirectBackend{diag: supportedDiag(missingRuleStates())}
	restore := SetTunDirectBackendForTest(backend)
	t.Cleanup(restore)

	if err := EnsureTunDirectRulesFor("iface:a"); err != nil {
		t.Fatalf("ensure: %v", err)
	}
	ReleaseTunDirectRulesFor("iface:a")
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("release must remove once, calls=%d", remove)
	}
	ShutdownTunDirectCleanup()
	if _, remove := backend.counts(); remove != 1 {
		t.Fatalf("shutdown after full release must not spawn remove again, calls=%d", remove)
	}
}
