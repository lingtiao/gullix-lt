//go:build windows

package tun

import (
	"context"
	"encoding/base64"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf16"
)

const (
	tunDirectPowerShellTimeout = 25 * time.Second
	tunDirectOutputTailRunes   = 800
)

type windowsTunDirectBackend struct{}

func newPlatformTunDirectBackend() TunDirectBackend {
	return windowsTunDirectBackend{}
}

func tunDirectPowerShellPath() string {
	if root := os.Getenv("SystemRoot"); root != "" {
		candidate := filepath.Join(root, "System32", "WindowsPowerShell", "v1.0", "powershell.exe")
		if info, err := os.Stat(candidate); err == nil && !info.IsDir() {
			return candidate
		}
	}
	return "powershell.exe"
}

func encodeTunDirectPowerShellCommand(script string) string {
	codeUnits := utf16.Encode([]rune(script))
	raw := make([]byte, 0, len(codeUnits)*2)
	for _, unit := range codeUnits {
		raw = append(raw, byte(unit), byte(unit>>8))
	}
	return base64.StdEncoding.EncodeToString(raw)
}

func tunDirectOutputTail(raw string) string {
	text := strings.TrimSpace(raw)
	if text == "" {
		return ""
	}
	runes := []rune(text)
	if len(runes) <= tunDirectOutputTailRunes {
		return text
	}
	return "…" + string(runes[len(runes)-tunDirectOutputTailRunes:])
}

// runTunDirectPowerShell runs a Windows PowerShell 5.1 script encoded as
// UTF-16LE base64 with the default timeout and bounded error output.
func runTunDirectPowerShell(script string) (string, error) {
	return runTunDirectPowerShellTimeout(script, tunDirectPowerShellTimeout)
}

// runTunDirectPowerShellTimeout runs a PowerShell script with a caller-provided
// bounded timeout.
func runTunDirectPowerShellTimeout(script string, timeout time.Duration) (string, error) {
	if timeout <= 0 {
		timeout = tunDirectPowerShellTimeout
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()

	args := []string{
		"-NoProfile",
		"-NonInteractive",
		"-ExecutionPolicy", "Bypass",
		"-EncodedCommand", encodeTunDirectPowerShellCommand(script),
	}
	cmd := exec.CommandContext(ctx, tunDirectPowerShellPath(), args...)
	output, err := cmd.CombinedOutput()
	text := string(output)
	if err != nil {
		if ctx.Err() != nil {
			return text, fmt.Errorf("PowerShell 执行超时（%s）: %w", timeout, ctx.Err())
		}
		tail := tunDirectOutputTail(text)
		if tail != "" {
			return text, fmt.Errorf("PowerShell 执行失败: %w: %s", err, tail)
		}
		return text, fmt.Errorf("PowerShell 执行失败: %w", err)
	}
	return text, nil
}

func tunDirectOutcomeLines(output, prefix string) map[string]string {
	outcomes := make(map[string]string)
	normalized := strings.ReplaceAll(output, "\r\n", "\n")
	normalized = strings.ReplaceAll(normalized, "\r", "\n")
	for _, line := range strings.Split(normalized, "\n") {
		fields := strings.Split(strings.TrimSpace(line), "\t")
		if len(fields) < 3 || fields[0] != prefix {
			continue
		}
		name := strings.TrimSpace(fields[1])
		if name == "" {
			continue
		}
		outcomes[name] = strings.TrimSpace(fields[2])
	}
	return outcomes
}

func (windowsTunDirectBackend) EnsureRules() error {
	output, err := runTunDirectPowerShell(BuildTunDirectEnsureScript())
	if err != nil {
		return err
	}
	outcomes := tunDirectOutcomeLines(output, "RULE")
	for _, spec := range TunDirectRuleSpecs() {
		switch outcomes[spec.Name] {
		case "unchanged", "repaired", "created":
			continue
		}
		return fmt.Errorf("防火墙规则 %s 未能确认生效: %s", spec.Name, tunDirectOutputTail(output))
	}
	return nil
}

func (windowsTunDirectBackend) RemoveRules() error {
	output, err := runTunDirectPowerShell(BuildTunDirectRemoveScript())
	if err != nil {
		return err
	}
	return validateTunDirectRemoveOutcomes(output)
}

// RemoveRulesWithin removes the product-owned rules with a bounded timeout.
// Shutdown cleanup uses it so process exit is not held up by PowerShell.
func (windowsTunDirectBackend) RemoveRulesWithin(timeout time.Duration) error {
	output, err := runTunDirectPowerShellTimeout(BuildTunDirectRemoveScript(), timeout)
	if err != nil {
		return err
	}
	return validateTunDirectRemoveOutcomes(output)
}

func validateTunDirectRemoveOutcomes(output string) error {
	outcomes := tunDirectOutcomeLines(output, "REMOVE")
	for _, spec := range TunDirectRuleSpecs() {
		switch outcomes[spec.Name] {
		case "removed", "absent":
			continue
		}
		return fmt.Errorf("防火墙规则 %s 未能确认清理: %s", spec.Name, tunDirectOutputTail(output))
	}
	return nil
}

func (windowsTunDirectBackend) Diagnose() (TunDirectDiagnostics, error) {
	output, err := runTunDirectPowerShell(BuildTunDirectDiagnoseScript())
	if err != nil {
		return TunDirectDiagnostics{}, err
	}
	ruleRecords, blockRecords, listenerRecords := ParseTunDirectDiagnoseOutput(output)
	diag := TunDirectDiagnostics{
		Platform:       "windows",
		Supported:      true,
		Rules:          EvaluateTunDirectRules(ruleRecords),
		BlockConflicts: SelectTunDirectBlockConflicts(blockRecords),
	}
	diag.LoopbackListeners, diag.ExposedListeners = ClassifyTunDirectListenerRecords(listenerRecords)
	return diag, nil
}

func (windowsTunDirectBackend) DisableBlockRules(names []string) ([]string, error) {
	if len(names) == 0 {
		return nil, nil
	}
	for _, name := range names {
		if strings.TrimSpace(name) == "" || strings.ContainsAny(name, "\r\n\t\x00") {
			return nil, fmt.Errorf("阻止规则名称无效: %q", name)
		}
	}
	output, err := runTunDirectPowerShell(BuildTunDirectDisableBlockScript(names))
	if err != nil {
		return nil, err
	}
	requested := make(map[string]bool, len(names))
	for _, name := range names {
		requested[name] = true
	}
	disabled := make([]string, 0, len(names))
	seen := make(map[string]bool, len(names))
	normalized := strings.ReplaceAll(output, "\r\n", "\n")
	normalized = strings.ReplaceAll(normalized, "\r", "\n")
	for _, line := range strings.Split(normalized, "\n") {
		fields := strings.Split(strings.TrimSpace(line), "\t")
		if len(fields) < 2 || fields[0] != "DISABLED" {
			continue
		}
		name := fields[1]
		if !requested[name] || seen[name] {
			continue
		}
		seen[name] = true
		disabled = append(disabled, name)
	}
	return disabled, nil
}
