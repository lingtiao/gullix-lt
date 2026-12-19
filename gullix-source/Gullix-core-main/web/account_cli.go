package web

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"

	"core/account"
)

const accountServiceURLFile = "account-service-url"
const autoConnectFlagFile = "auto-connect-same-account"

var activationKeyPattern = regexp.MustCompile(`GX1-[0-9a-fA-F]{64}`)
var shareCodePattern = regexp.MustCompile(`GS1-[0-9a-fA-F]{32}`)

// AccountRunner abstracts the gullix-init account CLI for HTTP tests.
type AccountRunner interface {
	Activated() bool
	RunRaw(ctx context.Context, action string, input []byte, timeout time.Duration) (json.RawMessage, error)
}

type InitCLI struct {
	binary  string
	dataDir string
	mu      sync.Mutex
}

func NewInitCLI(binary, dataDir string) *InitCLI {
	return &InitCLI{binary: binary, dataDir: dataDir}
}

func (c *InitCLI) Activated() bool {
	info, err := os.Stat(filepath.Join(c.dataDir, "config", "account.json"))
	return err == nil && info.Mode().IsRegular()
}

func (c *InitCLI) RunRaw(ctx context.Context, action string, input []byte, timeout time.Duration) (json.RawMessage, error) {
	if c.binary == "" {
		return nil, errors.New("未找到 gullix-init；请使用完整节点包或通过 --init-bin 指定路径")
	}
	if info, err := os.Stat(c.binary); err != nil || info.IsDir() {
		return nil, errors.New("gullix-init 可执行文件不可用")
	}
	// Serialize all account CLI operations so account.json and device proofs
	// are never updated concurrently.
	c.mu.Lock()
	defer c.mu.Unlock()
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	runCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	cmd := exec.CommandContext(runCtx, c.binary, "--dir", c.dataDir, "--account", action)
	cmd.Dir = c.dataDir
	cmd.Env = childEnvironment(c.dataDir)
	if len(input) > 0 {
		cmd.Stdin = bytes.NewReader(input)
	}
	stdout := &limitedBuffer{limit: 2 << 20}
	stderr := &limitedBuffer{limit: 64 << 10}
	cmd.Stdout, cmd.Stderr = stdout, stderr
	err := cmd.Run()
	if err != nil {
		if errors.Is(runCtx.Err(), context.DeadlineExceeded) {
			return nil, errors.New("账号服务操作超时，请检查网络后重试")
		}
		if errors.Is(runCtx.Err(), context.Canceled) {
			return nil, errors.New("请求已取消")
		}
		msg := strings.TrimSpace(stderr.String())
		if msg == "" {
			msg = strings.TrimSpace(stdout.String())
		}
		msg = sanitizeSensitiveText(msg)
		if msg == "" {
			msg = "账号操作失败"
		}
		if len(msg) > 500 {
			msg = msg[:500]
		}
		return nil, errors.New(msg)
	}
	out := bytes.TrimSpace(stdout.Bytes())
	if len(out) == 0 {
		return json.RawMessage("null"), nil
	}
	return json.RawMessage(append([]byte(nil), out...)), nil
}

type limitedBuffer struct {
	buf   bytes.Buffer
	limit int
}

func (b *limitedBuffer) Write(p []byte) (int, error) {
	remaining := b.limit - b.buf.Len()
	if remaining > 0 {
		if len(p) > remaining {
			_, _ = b.buf.Write(p[:remaining])
		} else {
			_, _ = b.buf.Write(p)
		}
	}
	return len(p), nil
}

func (b *limitedBuffer) Bytes() []byte  { return b.buf.Bytes() }
func (b *limitedBuffer) String() string { return b.buf.String() }

func sanitizeSensitiveText(text string) string {
	text = activationKeyPattern.ReplaceAllString(text, "[REDACTED_KEY]")
	text = shareCodePattern.ReplaceAllString(text, "[REDACTED_SHARE_CODE]")
	return text
}

func redactSecrets(text string, secrets ...string) string {
	text = sanitizeSensitiveText(text)
	for _, secret := range secrets {
		if secret != "" {
			text = strings.ReplaceAll(text, secret, "[REDACTED]")
		}
	}
	return text
}

func ValidateActivationKey(key string) (string, error) {
	value := strings.TrimSpace(key)
	if len(value) != 68 || !strings.HasPrefix(value, "GX1-") {
		return "", errors.New("激活 Key 格式无效，应为 GX1- 开头的 68 位小写十六进制字符串")
	}
	for _, ch := range value[4:] {
		if (ch < '0' || ch > '9') && (ch < 'a' || ch > 'f') {
			return "", errors.New("激活 Key 格式无效，应为 GX1- 开头的 68 位小写十六进制字符串")
		}
	}
	return value, nil
}

func ValidateShareCode(code string) (string, error) {
	value := strings.TrimSpace(code)
	if len(value) != 36 || !strings.HasPrefix(value, "GS1-") {
		return "", errors.New("分享码格式无效，应为 GS1- 开头的 36 位小写十六进制字符串")
	}
	for _, ch := range value[4:] {
		if (ch < '0' || ch > '9') && (ch < 'a' || ch > 'f') {
			return "", errors.New("分享码格式无效，应为 GS1- 开头的 36 位小写十六进制字符串")
		}
	}
	return value, nil
}

// ValidateAccountServiceURL accepts empty (reset) or an HTTPS URL, or HTTP only
// for loopback development addresses, matching account.NewClient.
func ValidateAccountServiceURL(raw string) (string, error) {
	text := strings.TrimSpace(raw)
	if text == "" {
		return "", nil
	}
	if len(text) > 2048 {
		return "", errors.New("账号服务地址过长")
	}
	for _, r := range text {
		if r <= 0x20 || r == 0x7f {
			return "", errors.New("账号服务地址不能包含空白或控制字符")
		}
	}
	text = strings.TrimRight(text, "/")
	if _, err := account.NewClient(text); err != nil {
		return "", errors.New("账号服务地址无效：" + err.Error())
	}
	return text, nil
}

func accountServiceURLPath(dataDir string) string {
	return filepath.Join(dataDir, "config", accountServiceURLFile)
}

func ReadAccountServiceURL(dataDir string) string {
	info, err := os.Stat(accountServiceURLPath(dataDir))
	if err != nil || !info.Mode().IsRegular() || info.Size() > 2049 {
		return ""
	}
	data, err := os.ReadFile(accountServiceURLPath(dataDir))
	if err != nil {
		return ""
	}
	normalized, err := ValidateAccountServiceURL(string(data))
	if err != nil {
		return ""
	}
	return normalized
}

func writePrivateFile(path string, data []byte) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	temp, err := os.CreateTemp(dir, ".gullix-web-*")
	if err != nil {
		return err
	}
	name := temp.Name()
	defer os.Remove(name)
	if err := temp.Chmod(0o600); err != nil {
		_ = temp.Close()
		return err
	}
	if _, err := temp.Write(data); err != nil {
		_ = temp.Close()
		return err
	}
	if err := temp.Sync(); err != nil {
		_ = temp.Close()
		return err
	}
	if err := temp.Close(); err != nil {
		return err
	}
	return os.Rename(name, path)
}

func WriteAccountServiceURL(dataDir, raw string) error {
	normalized, err := ValidateAccountServiceURL(raw)
	if err != nil {
		return err
	}
	path := accountServiceURLPath(dataDir)
	envPath := filepath.Join(dataDir, "config", "gullix-core.env")
	if normalized == "" {
		if err := os.Remove(path); err != nil && !errors.Is(err, os.ErrNotExist) {
			return errors.New("清除账号服务地址文件失败")
		}
		if err := os.Remove(envPath); err != nil && !errors.Is(err, os.ErrNotExist) {
			return errors.New("清除核心环境文件失败")
		}
		return nil
	}
	if err := writePrivateFile(path, []byte(normalized+"\n")); err != nil {
		return errors.New("保存账号服务地址失败")
	}
	if err := writePrivateFile(envPath, []byte("GULLIX_PORTAL_URL="+normalized+"\n")); err != nil {
		return errors.New("保存核心环境文件失败")
	}
	return nil
}

func EffectiveAccountServiceURL(dataDir string) string {
	if custom := ReadAccountServiceURL(dataDir); custom != "" {
		return custom
	}
	if inherited := strings.TrimSpace(os.Getenv("GULLIX_PORTAL_URL")); inherited != "" {
		return inherited
	}
	return account.PortalURL
}

func AccountAutoConnectEnabled(dataDir string) bool {
	path := filepath.Join(dataDir, "config", autoConnectFlagFile)
	data, err := os.ReadFile(path)
	if err != nil {
		return true
	}
	switch strings.ToLower(strings.TrimSpace(string(data))) {
	case "0", "false", "off", "no", "disabled":
		return false
	default:
		return true
	}
}

func SetAccountAutoConnect(dataDir string, enabled bool) error {
	value := "on\n"
	if !enabled {
		value = "off\n"
	}
	path := filepath.Join(dataDir, "config", autoConnectFlagFile)
	if err := writePrivateFile(path, []byte(value)); err != nil {
		return errors.New("保存同账号自动连接设置失败")
	}
	return nil
}

// childEnvironment prepares the environment for gullix-init and a spawned
// core. It strips the web admin password and injects GULLIX_PORTAL_URL from
// config/account-service-url when configured.
func childEnvironment(dataDir string) []string {
	drop := map[string]bool{
		"GULLIX_WEB_PASSWORD":      true,
		"GULLIX_WEB_PASSWORD_FILE": true,
	}
	var env []string
	for _, entry := range os.Environ() {
		name, _, ok := strings.Cut(entry, "=")
		if !ok {
			continue
		}
		upper := strings.ToUpper(name)
		if drop[upper] {
			continue
		}
		if upper == "GULLIX_PORTAL_URL" {
			continue
		}
		env = append(env, entry)
	}
	portal := strings.TrimSpace(os.Getenv("GULLIX_PORTAL_URL"))
	if custom := ReadAccountServiceURL(dataDir); custom != "" {
		portal = custom
	}
	if portal != "" {
		env = append(env, "GULLIX_PORTAL_URL="+portal)
	}
	return env
}

func encodeActionPayload(payload any) ([]byte, error) {
	if payload == nil {
		return nil, nil
	}
	data, err := json.Marshal(payload)
	if err != nil {
		return nil, errors.New("请求参数无法序列化")
	}
	return data, nil
}

var _ io.Writer = (*limitedBuffer)(nil)
