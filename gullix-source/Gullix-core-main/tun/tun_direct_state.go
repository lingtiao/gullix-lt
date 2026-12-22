package tun

import (
	"errors"
	"fmt"
	"runtime"
	"strings"
	"sync"
	"time"

	"core/logger"
)

var (
	// ErrTunDirectUnsupported marks platforms without automated TUN direct firewall management.
	ErrTunDirectUnsupported = errors.New("当前平台不支持自动配置 TUN 直连防火墙规则")
	// ErrTunDirectInvalid marks repair requests that failed validation.
	ErrTunDirectInvalid = errors.New("TUN 直连修复请求无效")
)

const (
	tunDirectShutdownWaitTimeout  = 3 * time.Second
	tunDirectShutdownCleanTimeout = 3 * time.Second
)

// TunDirectBackend abstracts OS firewall rule management and diagnostics so
// the lifecycle state machine is testable on every platform.
type TunDirectBackend interface {
	EnsureRules() error
	RemoveRules() error
	Diagnose() (TunDirectDiagnostics, error)
	DisableBlockRules(names []string) ([]string, error)
}

// tunDirectTimeoutRemover is an optional backend capability used by shutdown
// cleanup to bound the removal call.
type tunDirectTimeoutRemover interface {
	RemoveRulesWithin(timeout time.Duration) error
}

// tunDirectUnsupportedMarker marks the no-op backend used on non-Windows.
type tunDirectUnsupportedMarker interface {
	TunDirectUnsupportedPlatform() bool
}

var (
	// tunDirectGate serializes backend rule mutations (ensure/remove/disable)
	// and process-shutdown cleanup.
	tunDirectGate = make(chan struct{}, 1)

	tunDirectMu             sync.Mutex
	currentTunDirectBackend TunDirectBackend = newPlatformTunDirectBackend()
	activeTunDirectPeers                     = map[string]struct{}{}
	everEnsured             bool
	lastTunDirectEnsureErr  error
	lastTunDirectReleaseErr error
)

type tunDirectRuntimeState struct {
	activePeers int
	ensureErr   error
	releaseErr  error
}

func tunDirectRuntime() tunDirectRuntimeState {
	tunDirectMu.Lock()
	defer tunDirectMu.Unlock()
	return tunDirectRuntimeState{
		activePeers: len(activeTunDirectPeers),
		ensureErr:   lastTunDirectEnsureErr,
		releaseErr:  lastTunDirectReleaseErr,
	}
}

func tunDirectBackendSnapshot() TunDirectBackend {
	tunDirectMu.Lock()
	defer tunDirectMu.Unlock()
	return currentTunDirectBackend
}

func acquireTunDirectGate(timeout time.Duration) bool {
	select {
	case tunDirectGate <- struct{}{}:
		return true
	default:
	}
	if timeout <= 0 {
		return false
	}
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	select {
	case tunDirectGate <- struct{}{}:
		return true
	case <-timer.C:
		return false
	}
}

func releaseTunDirectGate() {
	<-tunDirectGate
}

// SetTunDirectBackendForTest installs a fake backend and resets the lifecycle
// state. The returned restore function reinstates the previous backend and
// state snapshot.
func SetTunDirectBackendForTest(backend TunDirectBackend) (restore func()) {
	tunDirectGate <- struct{}{}
	tunDirectMu.Lock()
	previousBackend := currentTunDirectBackend
	previousPeers := make(map[string]struct{}, len(activeTunDirectPeers))
	for peer := range activeTunDirectPeers {
		previousPeers[peer] = struct{}{}
	}
	previousEverEnsured := everEnsured
	previousEnsureErr := lastTunDirectEnsureErr
	previousReleaseErr := lastTunDirectReleaseErr
	activeTunDirectPeers = map[string]struct{}{}
	everEnsured = false
	lastTunDirectEnsureErr = nil
	lastTunDirectReleaseErr = nil
	if backend != nil {
		currentTunDirectBackend = backend
	}
	tunDirectMu.Unlock()
	releaseTunDirectGate()

	restored := false
	return func() {
		tunDirectGate <- struct{}{}
		defer releaseTunDirectGate()
		tunDirectMu.Lock()
		defer tunDirectMu.Unlock()
		if restored {
			return
		}
		restored = true
		currentTunDirectBackend = previousBackend
		activeTunDirectPeers = previousPeers
		everEnsured = previousEverEnsured
		lastTunDirectEnsureErr = previousEnsureErr
		lastTunDirectReleaseErr = previousReleaseErr
	}
}

// ResetTunDirectStateForTest clears the in-memory lifecycle state without
// touching the installed backend.
func ResetTunDirectStateForTest() {
	tunDirectGate <- struct{}{}
	defer releaseTunDirectGate()
	tunDirectMu.Lock()
	defer tunDirectMu.Unlock()
	activeTunDirectPeers = map[string]struct{}{}
	everEnsured = false
	lastTunDirectEnsureErr = nil
	lastTunDirectReleaseErr = nil
}

// EnsureTunDirectRulesFor marks a peer as needing the inbound allow rules and
// applies them when this is the first active peer (or after a previous
// failure). Calls are serialized and idempotent per peer id.
func EnsureTunDirectRulesFor(peerID string) error {
	tunDirectGate <- struct{}{}
	defer releaseTunDirectGate()

	tunDirectMu.Lock()
	_, exists := activeTunDirectPeers[peerID]
	if exists && lastTunDirectEnsureErr == nil {
		tunDirectMu.Unlock()
		return nil
	}
	wasEmpty := len(activeTunDirectPeers) == 0
	activeTunDirectPeers[peerID] = struct{}{}
	if !exists && !wasEmpty && lastTunDirectEnsureErr == nil {
		tunDirectMu.Unlock()
		return nil
	}
	backend := currentTunDirectBackend
	everEnsured = true
	tunDirectMu.Unlock()

	err := backend.EnsureRules()

	tunDirectMu.Lock()
	if err != nil {
		lastTunDirectEnsureErr = err
	} else {
		lastTunDirectEnsureErr = nil
		lastTunDirectReleaseErr = nil
	}
	tunDirectMu.Unlock()
	return err
}

// ReleaseTunDirectRulesFor removes a peer from the active set. The OS rules
// are removed only when the last active peer goes away.
func ReleaseTunDirectRulesFor(peerID string) {
	tunDirectGate <- struct{}{}
	defer releaseTunDirectGate()

	tunDirectMu.Lock()
	if _, ok := activeTunDirectPeers[peerID]; !ok {
		tunDirectMu.Unlock()
		return
	}
	delete(activeTunDirectPeers, peerID)
	if len(activeTunDirectPeers) > 0 {
		tunDirectMu.Unlock()
		return
	}
	backend := currentTunDirectBackend
	tunDirectMu.Unlock()

	err := backend.RemoveRules()

	tunDirectMu.Lock()
	if err != nil {
		lastTunDirectReleaseErr = err
	} else {
		lastTunDirectReleaseErr = nil
		lastTunDirectEnsureErr = nil
		everEnsured = false
	}
	tunDirectMu.Unlock()
}

// ActiveTunDirectPeers reports how many TUN peer ids currently hold the rules.
func ActiveTunDirectPeers() int {
	tunDirectMu.Lock()
	defer tunDirectMu.Unlock()
	return len(activeTunDirectPeers)
}

func removeTunDirectRulesBounded(backend TunDirectBackend, timeout time.Duration) error {
	if bounded, ok := backend.(tunDirectTimeoutRemover); ok {
		return bounded.RemoveRulesWithin(timeout)
	}
	return backend.RemoveRules()
}

// ShutdownTunDirectCleanup deterministically removes product-owned firewall
// rules during process/core shutdown. It waits (bounded) for in-flight rule
// operations, calls RemoveRules at most once when this process ever applied
// rules or still has active peers, then clears the active set and the
// ever-ensured flag. Safe to call repeatedly; a no-op on unsupported platforms
// and when TUN was never used.
func ShutdownTunDirectCleanup() {
	backend := tunDirectBackendSnapshot()
	if marker, ok := backend.(tunDirectUnsupportedMarker); ok && marker.TunDirectUnsupportedPlatform() {
		tunDirectMu.Lock()
		activeTunDirectPeers = map[string]struct{}{}
		everEnsured = false
		tunDirectMu.Unlock()
		return
	}

	acquired := acquireTunDirectGate(tunDirectShutdownWaitTimeout)
	if !acquired {
		logger.Sugar.Warnf("TUN 直连清理：等待进行中的防火墙规则操作超时（%s），继续执行清理", tunDirectShutdownWaitTimeout)
	}

	tunDirectMu.Lock()
	shouldClean := everEnsured || len(activeTunDirectPeers) > 0
	backend = currentTunDirectBackend
	activeTunDirectPeers = map[string]struct{}{}
	everEnsured = false
	tunDirectMu.Unlock()

	if !shouldClean {
		if acquired {
			releaseTunDirectGate()
		}
		return
	}

	err := removeTunDirectRulesBounded(backend, tunDirectShutdownCleanTimeout)

	tunDirectMu.Lock()
	if err != nil {
		lastTunDirectReleaseErr = err
	} else {
		lastTunDirectReleaseErr = nil
		lastTunDirectEnsureErr = nil
	}
	tunDirectMu.Unlock()
	if acquired {
		releaseTunDirectGate()
	}

	if err != nil {
		logger.Sugar.Warnf("TUN 直连防火墙规则清理失败: %v", err)
	}
}

func tunDirectErrorDetail(runtimeState tunDirectRuntimeState) string {
	parts := make([]string, 0, 2)
	if runtimeState.ensureErr != nil {
		parts = append(parts, "应用入站允许规则失败: "+runtimeState.ensureErr.Error())
	}
	if runtimeState.releaseErr != nil {
		parts = append(parts, "清理入站允许规则失败: "+runtimeState.releaseErr.Error())
	}
	return strings.Join(parts, "；")
}

func tunDirectErrorDiagnostics(platform string, err error) TunDirectDiagnostics {
	if platform == "" {
		platform = runtime.GOOS
	}
	detail := "检测 TUN 直连规则失败: " + err.Error()
	diag := TunDirectDiagnostics{
		Platform:   platform,
		Supported:  true,
		RuleState:  "error",
		RuleDetail: detail,
	}
	for _, spec := range TunDirectRuleSpecs() {
		diag.Rules = append(diag.Rules, TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
			State:         "error",
			Detail:        detail,
		})
	}
	return diag
}

// TunDirectDiagnose queries the OS backend and merges in-memory lifecycle state
// into a diagnostics snapshot. active reports whether the caller sees active
// TUN peers; the internal peer refcount is OR-ed with it.
func TunDirectDiagnose(active bool) TunDirectDiagnostics {
	backend := tunDirectBackendSnapshot()
	diag, err := backend.Diagnose()
	runtimeState := tunDirectRuntime()

	if err != nil {
		return tunDirectErrorDiagnostics(diag.Platform, err)
	}
	if !diag.Supported {
		if diag.Platform == "" {
			diag.Platform = runtime.GOOS
		}
		diag.RuleState = "unsupported"
		if strings.TrimSpace(diag.RuleDetail) == "" {
			diag.RuleDetail = unsupportedTunDirectRuleDetail(diag.Platform)
		}
		return diag
	}

	if diag.Platform == "" {
		diag.Platform = runtime.GOOS
	}
	hasActivePeers := active || runtimeState.activePeers > 0
	allOK := tunDirectAllRulesOK(diag.Rules)
	anyExists := tunDirectAnyRuleExists(diag.Rules)

	switch {
	case runtimeState.ensureErr != nil || runtimeState.releaseErr != nil:
		diag.RuleState = "error"
		diag.RuleDetail = tunDirectErrorDetail(runtimeState)
	case hasActivePeers && allOK:
		diag.RuleState = "active"
		diag.RuleDetail = fmt.Sprintf("%d 条入站允许规则已全部生效", len(TunDirectRuleSpecs()))
	case hasActivePeers:
		diag.RuleState = "degraded"
		diag.RuleDetail = fmt.Sprintf("仅 %d/%d 条入站允许规则生效", tunDirectOKRuleCount(diag.Rules), len(TunDirectRuleSpecs()))
	case anyExists:
		diag.RuleState = "stale"
		diag.RuleDetail = "TUN 未开启，但检测到残留的 Gullix 入站允许规则"
	default:
		diag.RuleState = "inactive"
		diag.RuleDetail = "TUN 未开启，未检测到 Gullix 入站允许规则"
	}
	return diag
}

// RepairTunDirect validates a repair request, optionally disables confirmed
// user Block conflicts, applies or cleans up owned rules and returns fresh
// diagnostics. Validation and unsupported-platform failures are Go errors;
// rule application failures are reported through result.Diagnostics.
func RepairTunDirect(disableBlockNames []string, confirmDisable bool) (TunDirectRepairResult, error) {
	var result TunDirectRepairResult

	if len(disableBlockNames) > 32 {
		return result, fmt.Errorf("%w: 一次最多禁用 32 条阻止规则", ErrTunDirectInvalid)
	}
	if len(disableBlockNames) > 0 && !confirmDisable {
		return result, fmt.Errorf("%w: 禁用阻止规则需要明确确认", ErrTunDirectInvalid)
	}

	backend := tunDirectBackendSnapshot()
	preDiag, err := backend.Diagnose()
	if err != nil {
		return result, fmt.Errorf("检测 TUN 直连规则失败: %w", err)
	}
	if !preDiag.Supported {
		return result, fmt.Errorf("%w: %s", ErrTunDirectUnsupported, unsupportedTunDirectRuleDetail(preDiag.Platform))
	}

	validated := make([]string, 0, len(disableBlockNames))
	if len(disableBlockNames) > 0 {
		allowed := make(map[string]bool, len(preDiag.BlockConflicts))
		for _, conflict := range preDiag.BlockConflicts {
			if conflict.Enabled {
				allowed[conflict.Name] = true
			}
		}
		seen := make(map[string]bool, len(disableBlockNames))
		for _, name := range disableBlockNames {
			if !allowed[name] {
				return result, fmt.Errorf("%w: 阻止规则 %q 不在当前检测到的阻止规则冲突列表中", ErrTunDirectInvalid, name)
			}
			if !seen[name] {
				seen[name] = true
				validated = append(validated, name)
			}
		}

		tunDirectGate <- struct{}{}
		disabled, disableErr := backend.DisableBlockRules(validated)
		releaseTunDirectGate()
		if disableErr != nil {
			result.Diagnostics = TunDirectDiagnose(ActiveTunDirectPeers() > 0)
			return result, fmt.Errorf("禁用阻止规则失败: %w", disableErr)
		}
		result.DisabledBlockRules = disabled
	}

	rulesExist := tunDirectAnyRuleExists(preDiag.Rules)

	tunDirectGate <- struct{}{}
	tunDirectMu.Lock()
	activeAtRepair := len(activeTunDirectPeers)
	if activeAtRepair > 0 {
		everEnsured = true
		tunDirectMu.Unlock()
		if ensureErr := backend.EnsureRules(); ensureErr != nil {
			tunDirectMu.Lock()
			lastTunDirectEnsureErr = ensureErr
			tunDirectMu.Unlock()
		} else {
			tunDirectMu.Lock()
			lastTunDirectEnsureErr = nil
			lastTunDirectReleaseErr = nil
			tunDirectMu.Unlock()
		}
	} else {
		tunDirectMu.Unlock()
		if rulesExist {
			if removeErr := backend.RemoveRules(); removeErr != nil {
				tunDirectMu.Lock()
				lastTunDirectReleaseErr = removeErr
				tunDirectMu.Unlock()
			} else {
				tunDirectMu.Lock()
				everEnsured = false
				lastTunDirectReleaseErr = nil
				lastTunDirectEnsureErr = nil
				tunDirectMu.Unlock()
			}
		}
	}
	activePeers := ActiveTunDirectPeers()
	releaseTunDirectGate()

	result.Diagnostics = TunDirectDiagnose(activePeers > 0)
	return result, nil
}
