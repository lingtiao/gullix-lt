//go:build !windows

package tun

import (
	"fmt"
	"runtime"
)

type unsupportedTunDirectBackend struct{}

func newPlatformTunDirectBackend() TunDirectBackend {
	return unsupportedTunDirectBackend{}
}

// TunDirectUnsupportedPlatform marks this backend as a no-op stub.
func (unsupportedTunDirectBackend) TunDirectUnsupportedPlatform() bool {
	return true
}

func (unsupportedTunDirectBackend) EnsureRules() error {
	return nil
}

func (unsupportedTunDirectBackend) RemoveRules() error {
	return nil
}

func (unsupportedTunDirectBackend) Diagnose() (TunDirectDiagnostics, error) {
	platform := runtime.GOOS
	detail := unsupportedTunDirectRuleDetail(platform)
	diag := TunDirectDiagnostics{
		Platform:   platform,
		Supported:  false,
		RuleState:  "unsupported",
		RuleDetail: detail,
	}
	for _, spec := range TunDirectRuleSpecs() {
		diag.Rules = append(diag.Rules, TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
			State:         "missing",
			Detail:        detail,
		})
	}
	return diag, nil
}

func (unsupportedTunDirectBackend) DisableBlockRules(names []string) ([]string, error) {
	return nil, fmt.Errorf("%w: %s", ErrTunDirectUnsupported, unsupportedTunDirectRuleDetail(runtime.GOOS))
}
