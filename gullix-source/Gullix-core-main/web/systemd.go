package web

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/user"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
)

const CoreServiceName = "gullix-core.service"

var (
	// ErrSystemdUnavailable means the user-level systemd manager/DBus could not
	// be reached (XDG_RUNTIME_DIR/DBus missing, systemctl unavailable, etc).
	ErrSystemdUnavailable = errors.New("无法连接用户级 systemd（DBus 或 XDG_RUNTIME_DIR 不可用）")
	// ErrUnitMissing means the user-level gullix-core.service unit does not exist.
	ErrUnitMissing = errors.New("未找到用户级 gullix-core.service")
	// ErrUnsupported means the feature is only available on Linux.
	ErrUnsupported = errors.New("核心开机自启仅支持 Linux")
)

// CommandResult is the captured result of one external command invocation.
type CommandResult struct {
	Stdout   string
	Stderr   string
	ExitCode int
}

// CommandExecutor allows unit tests to inject a fake systemctl/loginctl runner.
type CommandExecutor interface {
	Run(ctx context.Context, env []string, name string, args ...string) (CommandResult, error)
}

type osCommandExecutor struct{}

func (osCommandExecutor) Run(ctx context.Context, env []string, name string, args ...string) (CommandResult, error) {
	cmd := exec.CommandContext(ctx, name, args...)
	cmd.Env = env
	stdout := &limitedBuffer{limit: 256 << 10}
	stderr := &limitedBuffer{limit: 64 << 10}
	cmd.Stdout, cmd.Stderr = stdout, stderr
	err := cmd.Run()
	if err == nil {
		return CommandResult{Stdout: stdout.String(), Stderr: stderr.String()}, nil
	}
	if ctx.Err() != nil {
		return CommandResult{}, ctx.Err()
	}
	var exitErr *exec.ExitError
	if errors.As(err, &exitErr) {
		return CommandResult{Stdout: stdout.String(), Stderr: stderr.String(), ExitCode: exitErr.ExitCode()}, nil
	}
	return CommandResult{}, fmt.Errorf("无法执行命令 %s", name)
}

// UnitState describes a systemd user unit at one point in time.
type UnitState struct {
	UnitName      string
	Exists        bool
	LoadState     string
	UnitFileState string
	ActiveState   string
	SubState      string
	FragmentPath  string
	MainPID       int
}

// BootService abstracts user-level systemd operations and linger checks.
type BootService interface {
	Supported() bool
	UnitState(context.Context) (UnitState, error)
	EnableUnit(context.Context) error
	DisableUnit(context.Context) error
	StartUnit(context.Context) error
	StopUnit(context.Context) error
	RestartUnit(context.Context) error
	LingerStatus(context.Context) (enabled bool, user string, err error)
}

// CoreAutostartStatus is the browser-safe core autostart status.
type CoreAutostartStatus struct {
	Supported      bool   `json:"supported"`
	Platform       string `json:"platform"`
	UnitName       string `json:"unitName"`
	UnitExists     bool   `json:"unitExists"`
	LoadState      string `json:"loadState"`
	UnitFileState  string `json:"unitFileState"`
	Enabled        bool   `json:"enabled"`
	Active         bool   `json:"active"`
	ActiveState    string `json:"activeState"`
	SubState       string `json:"subState"`
	SystemdManaged bool   `json:"systemdManaged"`
	MainPID        int    `json:"mainPid,omitempty"`
	CoreReachable  bool   `json:"coreReachable"`
	ManagedByWeb   bool   `json:"managedByWeb"`
	LingerEnabled  bool   `json:"lingerEnabled"`
	LingerKnown    bool   `json:"lingerKnown"`
	LingerUser     string `json:"lingerUser"`
	LingerWarning  string `json:"lingerWarning,omitempty"`
	Warning        string `json:"warning,omitempty"`
	Error          string `json:"error,omitempty"`
}

func currentUsername() string {
	if u, err := user.Current(); err == nil && strings.TrimSpace(u.Username) != "" {
		return u.Username
	}
	if value := strings.TrimSpace(os.Getenv("USER")); value != "" {
		return value
	}
	return ""
}

// SystemdManager manages the user-level gullix-core.service and detects linger.
type SystemdManager struct {
	supported bool
	runner    CommandExecutor
	username  string
	lingerDir string
	platform  string
}

// NewSystemdManager returns the production Linux user-level systemd manager.
func NewSystemdManager() *SystemdManager {
	return &SystemdManager{
		supported: runtime.GOOS == "linux",
		runner:    osCommandExecutor{},
		username:  currentUsername(),
		lingerDir: "/var/lib/systemd/linger",
		platform:  runtime.GOOS,
	}
}

// newSystemdManagerForTest allows tests to inject a platform flag and command runner.
func newSystemdManagerForTest(supported bool, runner CommandExecutor, username, lingerDir, platform string) *SystemdManager {
	return &SystemdManager{supported: supported, runner: runner, username: username, lingerDir: lingerDir, platform: platform}
}

func (m *SystemdManager) Supported() bool {
	if m == nil {
		return false
	}
	return m.supported
}

func (m *SystemdManager) commandEnv() []string {
	env := append([]string(nil), os.Environ()...)
	hasRuntime, hasBus := false, false
	for _, entry := range env {
		if strings.HasPrefix(entry, "XDG_RUNTIME_DIR=") {
			hasRuntime = true
		}
		if strings.HasPrefix(entry, "DBUS_SESSION_BUS_ADDRESS=") {
			hasBus = true
		}
	}
	uid := os.Getuid()
	runtimeDir := fmt.Sprintf("/run/user/%d", uid)
	if !hasRuntime {
		if info, err := os.Stat(runtimeDir); err == nil && info.IsDir() {
			env = append(env, "XDG_RUNTIME_DIR="+runtimeDir)
		}
	}
	if !hasBus {
		busSocket := filepath.Join(runtimeDir, "bus")
		if info, err := os.Stat(busSocket); err == nil && info.Mode()&os.ModeSocket != 0 {
			env = append(env, "DBUS_SESSION_BUS_ADDRESS=unix:path="+busSocket)
		}
	}
	env = append(env, "SYSTEMD_PAGER=cat")
	return env
}

func mapSystemdFailure(res CommandResult, action string) error {
	text := strings.ToLower(res.Stdout + "\n" + res.Stderr)
	switch {
	case strings.Contains(text, "failed to connect to bus"), strings.Contains(text, "dbus"), strings.Contains(text, "xdg_runtime_dir"):
		return fmt.Errorf("%w；请在用户登录会话中运行，或启用 linger 后重试", ErrSystemdUnavailable)
	case strings.Contains(text, "permission denied"), strings.Contains(text, "access denied"), strings.Contains(text, "interactive authentication"), strings.Contains(text, "polkit"), strings.Contains(text, "not authorized"):
		return errors.New("权限不足，无法操作用户级 systemd 服务")
	case strings.Contains(text, "could not be found"), strings.Contains(text, "not found"), strings.Contains(text, "does not exist"), strings.Contains(text, "not loaded"):
		return fmt.Errorf("%w；请先运行 install.sh --service 创建用户服务", ErrUnitMissing)
	case strings.Contains(text, "not booted with systemd"), strings.Contains(text, "system has not been booted"):
		return fmt.Errorf("%w；当前系统未使用 systemd 启动", ErrSystemdUnavailable)
	default:
		return fmt.Errorf("systemctl %s 失败（exit=%d），请查看 systemctl --user status %s", action, res.ExitCode, CoreServiceName)
	}
}

func (m *SystemdManager) runCommand(ctx context.Context, name string, args ...string) (CommandResult, error) {
	if !m.Supported() {
		return CommandResult{}, ErrUnsupported
	}
	if m.runner == nil {
		return CommandResult{}, errors.New("systemd 命令执行器不可用")
	}
	return m.runner.Run(ctx, m.commandEnv(), name, args...)
}

func (m *SystemdManager) systemctl(ctx context.Context, args ...string) (CommandResult, error) {
	full := append([]string{"--user", "--no-pager"}, args...)
	res, err := m.runCommand(ctx, "systemctl", full...)
	if err != nil {
		if errors.Is(err, ErrUnsupported) {
			return res, err
		}
		if errors.Is(err, context.DeadlineExceeded) || errors.Is(err, context.Canceled) {
			return res, errors.New("systemd 命令执行超时或已取消")
		}
		return res, fmt.Errorf("%w；无法执行 systemctl --user（系统未安装 systemd 或命令不可用）", ErrSystemdUnavailable)
	}
	if res.ExitCode != 0 {
		return res, mapSystemdFailure(res, args[0])
	}
	return res, nil
}

func parseUnitShow(output string) UnitState {
	state := UnitState{UnitName: CoreServiceName}
	for _, raw := range strings.Split(output, "\n") {
		line := strings.TrimSpace(raw)
		key, value, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		value = strings.TrimSpace(value)
		switch key {
		case "LoadState":
			state.LoadState = value
		case "UnitFileState":
			state.UnitFileState = value
		case "ActiveState":
			state.ActiveState = value
		case "SubState":
			state.SubState = value
		case "FragmentPath":
			state.FragmentPath = value
		case "MainPID":
			if pid, err := strconv.Atoi(value); err == nil && pid > 0 {
				state.MainPID = pid
			}
		}
	}
	state.Exists = state.LoadState != "" && state.LoadState != "not-found"
	if !state.Exists {
		if state.UnitFileState == "" {
			state.UnitFileState = "not-found"
		}
		if state.ActiveState == "" {
			state.ActiveState = "inactive"
		}
	}
	if state.ActiveState == "" {
		state.ActiveState = "inactive"
	}
	return state
}

func (m *SystemdManager) UnitState(ctx context.Context) (UnitState, error) {
	state := UnitState{UnitName: CoreServiceName}
	if !m.Supported() {
		return state, ErrUnsupported
	}
	res, err := m.systemctl(ctx, "show", CoreServiceName,
		"-p", "LoadState", "-p", "UnitFileState", "-p", "ActiveState",
		"-p", "SubState", "-p", "FragmentPath", "-p", "MainPID")
	if err != nil {
		if errors.Is(err, ErrUnitMissing) {
			return UnitState{UnitName: CoreServiceName, LoadState: "not-found", UnitFileState: "not-found", ActiveState: "inactive"}, nil
		}
		return state, err
	}
	return parseUnitShow(res.Stdout), nil
}

func (m *SystemdManager) unitAction(ctx context.Context, action string) error {
	if !m.Supported() {
		return ErrUnsupported
	}
	if _, err := m.systemctl(ctx, action, CoreServiceName); err != nil {
		return err
	}
	return nil
}

func (m *SystemdManager) EnableUnit(ctx context.Context) error  { return m.unitAction(ctx, "enable") }
func (m *SystemdManager) DisableUnit(ctx context.Context) error { return m.unitAction(ctx, "disable") }
func (m *SystemdManager) StartUnit(ctx context.Context) error   { return m.unitAction(ctx, "start") }
func (m *SystemdManager) StopUnit(ctx context.Context) error    { return m.unitAction(ctx, "stop") }
func (m *SystemdManager) RestartUnit(ctx context.Context) error { return m.unitAction(ctx, "restart") }

func parseLingerOutput(output string) (value bool, ok bool) {
	for _, raw := range strings.Split(output, "\n") {
		line := strings.TrimSpace(raw)
		if line == "" {
			continue
		}
		if strings.EqualFold(line, "yes") {
			return true, true
		}
		if strings.EqualFold(line, "no") {
			return false, true
		}
		if key, value, found := strings.Cut(line, "="); found && strings.EqualFold(strings.TrimSpace(key), "Linger") {
			value = strings.TrimSpace(value)
			if strings.EqualFold(value, "yes") {
				return true, true
			}
			if strings.EqualFold(value, "no") {
				return false, true
			}
		}
	}
	return false, false
}

// LingerStatus checks loginctl show-user <user> -p Linger and falls back to the
// /var/lib/systemd/linger/<user> marker file.
func (m *SystemdManager) LingerStatus(ctx context.Context) (bool, string, error) {
	if !m.Supported() {
		return false, "", ErrUnsupported
	}
	username := m.username
	if username == "" {
		username = currentUsername()
	}
	if username == "" {
		return false, "", errors.New("无法确定当前用户名，无法检查 linger 状态")
	}
	res, err := m.runCommand(ctx, "loginctl", "--no-pager", "show-user", username, "-p", "Linger")
	if err == nil && res.ExitCode == 0 {
		if enabled, ok := parseLingerOutput(res.Stdout); ok {
			return enabled, username, nil
		}
	}
	lingerDir := m.lingerDir
	if lingerDir == "" {
		lingerDir = "/var/lib/systemd/linger"
	}
	marker := filepath.Join(lingerDir, username)
	if _, statErr := os.Stat(marker); statErr == nil {
		return true, username, nil
	} else if errors.Is(statErr, os.ErrNotExist) {
		return false, username, nil
	}
	return false, username, errors.New("无法确认 linger 状态，请执行 loginctl show-user " + username + " -p Linger 检查")
}

func unitIsManaged(state UnitState) bool {
	if !state.Exists {
		return false
	}
	if state.MainPID > 0 {
		return true
	}
	switch state.ActiveState {
	case "active", "activating", "reloading", "deactivating":
		return true
	default:
		return false
	}
}

func unitIsRunningOrStarting(state UnitState) bool {
	if !state.Exists {
		return false
	}
	switch state.ActiveState {
	case "active", "activating", "reloading", "deactivating":
		return true
	default:
		return state.MainPID > 0
	}
}

func appendWarning(current, extra string) string {
	current = strings.TrimSpace(current)
	extra = strings.TrimSpace(extra)
	if current == "" {
		return extra
	}
	if extra == "" {
		return current
	}
	return current + "；" + extra
}

// coreAutostartStatus combines systemd unit state, linger state and current core attachment.
func (s *Server) coreAutostartStatus(parent context.Context) CoreAutostartStatus {
	ctx, cancel := context.WithTimeout(parent, 12*time.Second)
	defer cancel()
	status := CoreAutostartStatus{
		Supported: s.boot != nil && s.boot.Supported(),
		Platform:  runtime.GOOS,
		UnitName:  CoreServiceName,
	}
	if s.lifecycle != nil {
		life := s.lifecycle.Status(ctx)
		status.CoreReachable = life.Reachable
		status.ManagedByWeb = life.ManagedByWeb
	}
	if !status.Supported {
		status.Error = ErrUnsupported.Error()
		return status
	}
	unit, err := s.boot.UnitState(ctx)
	if err != nil {
		status.Error = err.Error()
	} else {
		status.UnitExists = unit.Exists
		status.LoadState = unit.LoadState
		status.UnitFileState = unit.UnitFileState
		status.Enabled = strings.HasPrefix(unit.UnitFileState, "enabled")
		status.Active = unit.ActiveState == "active" || unit.ActiveState == "activating" || unit.ActiveState == "reloading"
		status.ActiveState = unit.ActiveState
		status.SubState = unit.SubState
		status.MainPID = unit.MainPID
		status.SystemdManaged = unitIsManaged(unit)
		if !unit.Exists {
			status.Warning = "未找到用户级 gullix-core.service；请先运行 install.sh --service 创建用户服务"
		} else if s.cfg.DataDir != "" && !unitMatchesDataDir(unit, s.cfg.DataDir) {
			status.Warning = appendWarning(status.Warning, "当前用户级 gullix-core.service 配置的数据目录与 Web 数据目录不一致；Web 生命周期将回退到独立核心，不操作用于其他数据目录的 systemd 服务")
		}
	}
	lingerEnabled, lingerUser, lingerErr := s.boot.LingerStatus(ctx)
	status.LingerUser = lingerUser
	if status.LingerUser == "" {
		status.LingerUser = currentUsername()
	}
	if lingerErr == nil {
		status.LingerKnown = true
		status.LingerEnabled = lingerEnabled
	}
	if status.Enabled {
		if lingerErr != nil {
			status.LingerWarning = fmt.Sprintf("无法确认 linger 状态；如需在未登录时开机自启核心，请执行：loginctl enable-linger %s（或先运行 loginctl show-user %s -p Linger 检查）", status.LingerUser, status.LingerUser)
		} else if !lingerEnabled {
			status.LingerWarning = fmt.Sprintf("当前用户尚未启用 linger，未登录时开机不会自动启动核心。请执行：loginctl enable-linger %s", status.LingerUser)
		}
		if status.LingerWarning != "" {
			status.Warning = appendWarning(status.Warning, status.LingerWarning)
		}
	}
	// Avoid hiding a unit-query failure behind a successful-looking status.
	if err != nil && status.Warning != "" && !status.UnitExists {
		// Keep the actionable error text as Error; do not add a misleading missing-unit warning.
	}
	return status
}

func bootErrorStatus(err error) int {
	switch {
	case err == nil:
		return 200
	case errors.Is(err, ErrUnsupported):
		return 400
	case errors.Is(err, ErrUnitMissing):
		return 409
	case errors.Is(err, ErrSystemdUnavailable):
		return 503
	case strings.Contains(err.Error(), "权限"):
		return 403
	default:
		return 502
	}
}
