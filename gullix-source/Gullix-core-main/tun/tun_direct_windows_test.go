//go:build windows

package tun

import (
	"encoding/base64"
	"os/exec"
	"strings"
	"testing"
	"unicode/utf16"
)

var _ TunDirectBackend = windowsTunDirectBackend{}

func TestWindowsTunDirectBackendDefaults(t *testing.T) {
	backend := newPlatformTunDirectBackend()
	if backend == nil {
		t.Fatal("newPlatformTunDirectBackend returned nil")
	}
	if _, ok := backend.(windowsTunDirectBackend); !ok {
		t.Fatalf("unexpected backend type %T", backend)
	}
	if path := tunDirectPowerShellPath(); path == "" || strings.Contains(strings.ToLower(path), "cmd.exe") {
		t.Fatalf("unexpected PowerShell path: %q", path)
	}
}

func TestWindowsTunDirectEncodePowerShellCommand(t *testing.T) {
	script := BuildTunDirectEnsureScript()
	encoded := encodeTunDirectPowerShellCommand(script)
	raw, err := base64.StdEncoding.DecodeString(encoded)
	if err != nil {
		t.Fatalf("encoded command is not base64: %v", err)
	}
	if len(raw)%2 != 0 {
		t.Fatalf("UTF-16LE payload must have even length, got %d", len(raw))
	}
	units := make([]uint16, 0, len(raw)/2)
	for i := 0; i < len(raw); i += 2 {
		units = append(units, uint16(raw[i])|uint16(raw[i+1])<<8)
	}
	decoded := string(utf16.Decode(units))
	if decoded != script {
		t.Fatal("UTF-16LE round trip did not preserve the script")
	}
	if strings.Contains(encoded, script) {
		t.Fatal("encoded command must not embed the raw script")
	}
}

func TestWindowsTunDirectScriptsForWindows(t *testing.T) {
	ensure := BuildTunDirectEnsureScript()
	for _, want := range []string{
		"-PolicyStore PersistentStore", "-RemoteAddress 10.240.0.0/16", "-EdgeTraversalPolicy Block",
		TunDirectRuleNameTCP, TunDirectRuleNameUDP, TunDirectRuleNameICMPv4,
	} {
		if !strings.Contains(ensure, want) {
			t.Errorf("ensure script missing %q", want)
		}
	}
	remove := BuildTunDirectRemoveScript()
	for _, want := range []string{"-PolicyStore PersistentStore", TunDirectRuleNameTCP, TunDirectRuleNameUDP, TunDirectRuleNameICMPv4} {
		if !strings.Contains(remove, want) {
			t.Errorf("remove script missing %q", want)
		}
	}
	diagnose := BuildTunDirectDiagnoseScript()
	for _, want := range []string{"Get-NetTCPConnection -State Listen", "Get-NetUDPEndpoint", "Get-NetFirewallRule -PolicyStore PersistentStore"} {
		if !strings.Contains(diagnose, want) {
			t.Errorf("diagnose script missing %q", want)
		}
	}
}

func TestWindowsTunDirectOutcomeLinesAndTail(t *testing.T) {
	output := "RULE\tGullix-TUN-Direct-TCP\tcreated\r\nRULE\tGullix-TUN-Direct-UDP\trepaired\r\nnoise\r\n"
	outcomes := tunDirectOutcomeLines(output, "RULE")
	if outcomes[TunDirectRuleNameTCP] != "created" || outcomes[TunDirectRuleNameUDP] != "repaired" {
		t.Fatalf("unexpected outcomes: %+v", outcomes)
	}
	if tail := tunDirectOutputTail("  hello  "); tail != "hello" {
		t.Fatalf("tail should be trimmed, got %q", tail)
	}
	long := strings.Repeat("x", tunDirectOutputTailRunes+50)
	tail := tunDirectOutputTail(long)
	if len([]rune(tail)) != tunDirectOutputTailRunes+1 || !strings.HasPrefix(tail, "…") {
		t.Fatalf("long output tail must be bounded, got %d runes", len([]rune(tail)))
	}
}

func TestWindowsTunDirectDisableRejectsUnsafeNames(t *testing.T) {
	backend := windowsTunDirectBackend{}
	if names, err := backend.DisableBlockRules(nil); err != nil || len(names) != 0 {
		t.Fatalf("empty names should be a no-op: %v %v", names, err)
	}
	for _, name := range []string{"", "   ", "bad\nname", "bad\tname", "bad\rname", "bad\x00name"} {
		if _, err := backend.DisableBlockRules([]string{name}); err == nil {
			t.Errorf("unsafe rule name %q must be rejected", name)
		}
	}
}

func TestWindowsTunDirectPowerShellRunner(t *testing.T) {
	if _, err := exec.LookPath(tunDirectPowerShellPath()); err != nil {
		t.Skipf("PowerShell not available: %v", err)
	}
	output, err := runTunDirectPowerShell("Write-Output 'gullix-ok'")
	if err != nil {
		t.Fatalf("harmless PowerShell script failed: %v", err)
	}
	if !strings.Contains(output, "gullix-ok") {
		t.Fatalf("unexpected PowerShell output: %q", output)
	}
}
