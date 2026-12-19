package account

import (
	"bytes"
	"context"
	"core/auth"
	"core/devicename"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"

	"gopkg.in/ini.v1"
)

// PortalURL can be set at build time. Only loopback development accepts HTTP.
var PortalURL = "https://2t2t.top"

type Status struct {
	Name        string `json:"name"`
	Username    string `json:"username"`
	PublicKey   string `json:"publicKey"`
	ActivatedAt string `json:"activatedAt"`
}

// UnbindResult is returned by POST /api/device/unbind.
type UnbindResult struct {
	Success bool   `json:"success"`
	Status  string `json:"status"`
}
type credential struct {
	Status
	Token string `json:"token"`
}
type challenge struct {
	ID        string `json:"challengeId"`
	Challenge string `json:"challenge"`
}

type Client struct {
	base string
	http *http.Client
}

func NewClient(base string) (*Client, error) {
	u, err := url.Parse(base)
	if err != nil || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" || (u.Path != "" && u.Path != "/") {
		return nil, errors.New("官网地址无效")
	}
	if u.Scheme != "https" && !(u.Scheme == "http" && (u.Hostname() == "127.0.0.1" || u.Hostname() == "localhost" || u.Hostname() == "::1")) {
		return nil, errors.New("官网认证必须使用 HTTPS")
	}
	return &Client{base: strings.TrimRight(base, "/"), http: &http.Client{Timeout: 15 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return errors.New("认证请求不允许重定向") }}}, nil
}

func DefaultClient() (*Client, error) {
	base := PortalURL
	if override := os.Getenv("GULLIX_PORTAL_URL"); override != "" {
		base = override
	}
	return NewClient(base)
}

func (c *Client) post(ctx context.Context, path string, input, output any) error {
	return c.postWithLimit(ctx, path, input, output, 64<<10)
}

type portalError struct {
	status  int
	message string
}

func (e *portalError) Error() string { return e.message }

type deviceCredentialError string

func (e deviceCredentialError) Error() string { return string(e) }

// DeviceAuthorizationRejected distinguishes revoked or invalid credentials from connectivity errors.
func DeviceAuthorizationRejected(err error) bool {
	var credential deviceCredentialError
	var portal *portalError
	return errors.As(err, &credential) || errors.As(err, &portal) && portal.status == http.StatusUnauthorized
}

func (c *Client) postWithLimit(ctx context.Context, path string, input, output any, limit int64) error {
	body, err := json.Marshal(input)
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.base+path, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.http.Do(req)
	if err != nil {
		return errors.New("无法连接官网认证服务，请检查网络后重试")
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, limit+1))
	if err != nil || int64(len(data)) > limit {
		return errors.New("官网认证响应无效")
	}
	if resp.StatusCode != http.StatusOK {
		var e struct {
			Error string `json:"error"`
		}
		_ = json.Unmarshal(data, &e)
		if e.Error == "" {
			e.Error = fmt.Sprintf("官网认证失败（HTTP %d）", resp.StatusCode)
		}
		return &portalError{status: resp.StatusCode, message: e.Error}
	}
	if err = json.Unmarshal(data, output); err != nil {
		return errors.New("官网认证响应格式无效")
	}
	return nil
}

func identity(dir string) (pub, priv, name string, err error) {
	cfg, e := ini.Load(filepath.Join(dir, "config", "core.ini"))
	if e != nil {
		err = errors.New("请先创建或选择本机身份")
		return
	}
	pub = cfg.Section("KeyConfig").Key("PublicKey").String()
	priv = cfg.Section("KeyConfig").Key("PrivateKey").String()
	name = cfg.Section("CommonConfig").Key("name").String()
	if len(pub) != 64 || len(priv) != 128 {
		err = errors.New("本机身份格式无效")
	}
	return
}

func (c *Client) Activate(ctx context.Context, dir, key string) (*Status, error) {
	if len(key) != 68 || !strings.HasPrefix(key, "GX1-") {
		return nil, errors.New("激活 Key 格式无效，应为 GX1- 开头的 68 位字符串")
	}
	pub, priv, name, err := identity(dir)
	if err != nil {
		return nil, err
	}
	var ch challenge
	if err = c.post(ctx, "/api/device/challenge", map[string]string{"key": key, "publicKey": pub}, &ch); err != nil {
		return nil, err
	}
	signature, err := auth.SignChallenge(priv, []byte(ch.Challenge))
	if err != nil {
		return nil, err
	}
	var result credential
	if err = c.post(ctx, "/api/device/activate", map[string]string{"key": key, "publicKey": pub, "name": name, "challengeId": ch.ID, "signature": signature}, &result); err != nil {
		return nil, err
	}
	if result.PublicKey != pub || len(result.Token) != 64 || result.Username == "" {
		return nil, errors.New("设备绑定响应无效")
	}
	path := filepath.Join(dir, "config", "account.json")
	data, err := json.Marshal(result)
	if err != nil {
		return nil, err
	}
	f, err := os.CreateTemp(filepath.Dir(path), ".account-*")
	if err != nil {
		return nil, err
	}
	temp := f.Name()
	defer os.Remove(temp)
	if err = f.Chmod(0600); err == nil {
		_, err = f.Write(data)
	}
	closeErr := f.Close()
	if err != nil {
		return nil, err
	}
	if closeErr != nil {
		return nil, closeErr
	}
	if err = os.Rename(temp, path); err != nil {
		return nil, err
	}
	if result.Name != "" {
		if err = devicename.Save(dir, result.Name); err != nil {
			return nil, fmt.Errorf("绑定成功，但设备名称保存失败: %w", err)
		}
	}
	return &result.Status, nil
}

func (c *Client) Check(ctx context.Context, dir string) (*Status, error) {
	proof, err := c.validationProof(ctx, dir)
	if err != nil {
		return nil, err
	}
	var result Status
	if err = c.post(ctx, "/api/device/validate", proof, &result); err != nil {
		return nil, err
	}
	if result.PublicKey != proof["publicKey"] {
		return nil, errors.New("设备认证响应与本机身份不匹配")
	}
	if result.Name != "" {
		if err = devicename.Save(dir, result.Name); err != nil {
			return nil, fmt.Errorf("设备名称保存失败: %w", err)
		}
	}
	return &result, nil
}

// Unbind removes the current device binding on the account service and deletes
// the local account credential so the same device identity can be activated by
// a new activation Key. A server or network failure leaves account.json intact.
func (c *Client) Unbind(ctx context.Context, dir string) (*UnbindResult, error) {
	proof, err := c.validationProof(ctx, dir)
	if err != nil {
		return nil, err
	}
	var result UnbindResult
	if err := c.post(ctx, "/api/device/unbind", proof, &result); err != nil {
		return nil, err
	}
	if !result.Success || result.Status != "unbound" {
		return nil, errors.New("设备解绑响应无效")
	}
	path := filepath.Join(dir, "config", "account.json")
	if err := os.Remove(path); err != nil && !errors.Is(err, os.ErrNotExist) {
		return nil, fmt.Errorf("解绑成功，但删除本地激活凭据失败: %w", err)
	}
	return &result, nil
}

// Peers returns the active public keys and names of the other devices on this account.
func (c *Client) Peers(ctx context.Context, dir string) (map[string]string, error) {
	proof, err := c.validationProof(ctx, dir)
	if err != nil {
		return nil, err
	}
	delete(proof, "name")
	var peers map[string]string
	if err := c.postWithLimit(ctx, "/api/device/account-peers", proof, &peers, 4<<20); err != nil {
		return nil, err
	}
	if peers == nil {
		return nil, errors.New("同账号设备列表响应无效")
	}
	for key, name := range peers {
		decoded, err := hex.DecodeString(key)
		if err != nil || len(decoded) != 32 || key != strings.ToLower(key) ||
			key == proof["publicKey"] || !devicename.Valid(name) {
			return nil, errors.New("同账号设备列表响应无效")
		}
	}
	return peers, nil
}

func (c *Client) validationProof(ctx context.Context, dir string) (map[string]string, error) {
	data, err := os.ReadFile(filepath.Join(dir, "config", "account.json"))
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, deviceCredentialError("此设备尚未激活，请导入官网控制台中的激活 Key")
		}
		return nil, err
	}
	var cred credential
	if json.Unmarshal(data, &cred) != nil || len(cred.Token) != 64 {
		return nil, deviceCredentialError("设备激活凭据无效，请重新导入激活 Key")
	}
	pub, priv, name, err := identity(dir)
	if err != nil {
		return nil, err
	}
	if cred.PublicKey != pub {
		return nil, deviceCredentialError("激活凭据与本机身份不匹配")
	}
	var ch challenge
	if err = c.post(ctx, "/api/device/challenge", map[string]string{"token": cred.Token, "publicKey": pub}, &ch); err != nil {
		return nil, err
	}
	signature, err := auth.SignChallenge(priv, []byte(ch.Challenge))
	if err != nil {
		return nil, err
	}
	return map[string]string{"token": cred.Token, "publicKey": pub, "name": name, "challengeId": ch.ID, "signature": signature}, nil
}

// DeviceRequest sends an authenticated request to a device-level endpoint
// (friends, share codes, trust requests). input may be nil.
func (c *Client) DeviceRequest(ctx context.Context, dir, path string, input map[string]any, output any) error {
	if !strings.HasPrefix(path, "/api/") {
		return errors.New("无效的接口路径")
	}
	proof, err := c.validationProof(ctx, dir)
	if err != nil {
		return err
	}
	body := make(map[string]any, len(input)+len(proof))
	for key, value := range input {
		body[key] = value
	}
	for key, value := range proof {
		body[key] = value
	}
	return c.post(ctx, path, body, output)
}
