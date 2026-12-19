package web

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"

	JettyNat "core/jetty_nat"
)

var safeIDPattern = regexp.MustCompile(`^[A-Za-z0-9_.:-]{1,128}$`)

func normalizePublicKey(raw string) (string, error) {
	value := strings.ToLower(strings.TrimSpace(raw))
	if len(value) != 64 {
		return "", errors.New("设备公钥需为 64 位十六进制")
	}
	for _, ch := range value {
		if (ch < '0' || ch > '9') && (ch < 'a' || ch > 'f') {
			return "", errors.New("设备公钥需为 64 位十六进制")
		}
	}
	return value, nil
}

func validateSafeID(raw, label string) (string, error) {
	value := strings.TrimSpace(raw)
	if !safeIDPattern.MatchString(value) {
		return "", fmt.Errorf("%s无效", label)
	}
	return value, nil
}

func validateName(raw, label string) (string, error) {
	value := strings.TrimSpace(raw)
	if value == "" {
		return "", fmt.Errorf("%s不能为空", label)
	}
	if len([]rune(value)) > 128 || strings.ContainsAny(value, "\r\n\x00") {
		return "", fmt.Errorf("%s无效", label)
	}
	return value, nil
}

func validateNote(raw string) (string, error) {
	value := strings.TrimSpace(raw)
	if len([]rune(value)) > 200 || strings.ContainsAny(value, "\r\n\x00") {
		return "", errors.New("备注不能超过 200 个字符且不能包含控制字符")
	}
	return value, nil
}

func validateLabel(raw string) (string, error) {
	value := strings.TrimSpace(raw)
	if len([]rune(value)) > 120 || strings.ContainsAny(value, "\r\n\x00=") {
		return "", errors.New("备注包含无效字符或过长")
	}
	return value, nil
}

func validateEndpoint(raw string) (string, error) {
	value := strings.TrimSpace(raw)
	host, portText, err := net.SplitHostPort(value)
	if err != nil {
		return "", errors.New("请输入有效的 host:port 地址（IPv6 请用方括号，例如 [::1]:5502）")
	}
	port, convErr := strconv.Atoi(portText)
	if convErr != nil || port < 1 || port > 65535 || host == "" || strings.ContainsAny(host, " \t\r\n/\\@?#") {
		return "", errors.New("请输入有效的 host:port 地址（端口 1–65535）")
	}
	return value, nil
}

func isPublicKeyString(value string) bool {
	if len(value) != 64 {
		return false
	}
	for _, ch := range value {
		if (ch < '0' || ch > '9') && (ch < 'a' || ch > 'f') {
			return false
		}
	}
	return true
}

// Connect method updated in core.go accepts expectedKey and discoveryKey.
func coreErrorStatus(err error) int {
	if err == nil {
		return http.StatusOK
	}
	msg := err.Error()
	for _, needle := range []string{"核心未运行", "无法连接", "未运行、正在启动", "控制证书不可读", "核心响应超时", "请求已取消"} {
		if strings.Contains(msg, needle) {
			return http.StatusServiceUnavailable
		}
	}
	if strings.Contains(msg, "尚未准入") || strings.Contains(msg, "未找到该") || strings.Contains(msg, "不存在") {
		return http.StatusNotFound
	}
	return http.StatusBadRequest
}

func writeCoreError(w http.ResponseWriter, err error) {
	apiError(w, coreErrorStatus(err), err.Error())
}

func lifecycleErrorStatus(err error) int {
	msg := err.Error()
	switch {
	case strings.Contains(msg, "权限不足") || strings.Contains(msg, "权限不够"):
		return http.StatusForbidden
	case strings.Contains(msg, "已被占用") || strings.Contains(msg, "正在启动") || strings.Contains(msg, "未找到用户级 gullix-core.service"):
		return http.StatusConflict
	case strings.Contains(msg, "超时") || strings.Contains(msg, "启动失败") || strings.Contains(msg, "提前退出") || strings.Contains(msg, "systemd"):
		return http.StatusServiceUnavailable
	default:
		return http.StatusBadRequest
	}
}

func (s *Server) requireActivated(w http.ResponseWriter) bool {
	if s.account == nil || !s.account.Activated() {
		apiError(w, http.StatusBadRequest, "此设备尚未激活，请先导入激活 Key")
		return false
	}
	return true
}

func (s *Server) runAccountAction(ctx context.Context, action string, payload any, timeout time.Duration, secrets ...string) (map[string]any, error) {
	if s.account == nil {
		return nil, errors.New("账号服务不可用")
	}
	input, err := encodeActionPayload(payload)
	if err != nil {
		return nil, err
	}
	raw, err := s.account.RunRaw(ctx, action, input, timeout)
	if err != nil {
		return nil, errors.New(redactSecrets(err.Error(), secrets...))
	}
	trimmed := bytes.TrimSpace(raw)
	if len(trimmed) == 0 || string(trimmed) == "null" {
		return map[string]any{}, nil
	}
	var out any
	if err := json.Unmarshal(trimmed, &out); err != nil {
		return nil, errors.New("账号服务响应格式无效")
	}
	if obj, ok := out.(map[string]any); ok {
		return obj, nil
	}
	return map[string]any{"result": out}, nil
}

func parseSafeAccountStatus(raw []byte) (map[string]any, error) {
	var status struct {
		Name        string `json:"name"`
		Username    string `json:"username"`
		PublicKey   string `json:"publicKey"`
		ActivatedAt string `json:"activatedAt"`
	}
	if err := json.Unmarshal(raw, &status); err != nil {
		return nil, errors.New("账号服务响应格式无效")
	}
	return map[string]any{
		"name":        status.Name,
		"username":    status.Username,
		"publicKey":   status.PublicKey,
		"activatedAt": status.ActivatedAt,
	}, nil
}

func (s *Server) invalidateAccountCaches() {
	s.accountCacheMu.Lock()
	s.accountCache = nil
	s.accountCacheMu.Unlock()
	s.graphCacheMu.Lock()
	s.graphCache = nil
	s.graphCacheMu.Unlock()
}

func (s *Server) checkAccount(ctx context.Context, force bool) (bool, map[string]any, error) {
	if s.account == nil || !s.account.Activated() {
		return false, nil, nil
	}
	if !force {
		s.accountCacheMu.Lock()
		if cached := s.accountCache; cached != nil && time.Since(cached.checkedAt) < 20*time.Second {
			status, err := cached.status, cached.err
			s.accountCacheMu.Unlock()
			return true, status, err
		}
		s.accountCacheMu.Unlock()
	}
	raw, err := s.account.RunRaw(ctx, "check", nil, 20*time.Second)
	var status map[string]any
	if err == nil {
		status, err = parseSafeAccountStatus(raw)
		if err != nil {
			err = errors.New("账号服务响应格式无效")
		}
	} else {
		err = errors.New(sanitizeSensitiveText(err.Error()))
	}
	s.accountCacheMu.Lock()
	s.accountCache = &accountStatusCache{status: status, err: err, checkedAt: time.Now()}
	s.accountCacheMu.Unlock()
	return true, status, err
}

func (s *Server) accountGraph(ctx context.Context) accountGraphCache {
	result := accountGraphCache{peers: map[string]string{}, friendDevices: map[string]string{}}
	if s.account == nil || !s.account.Activated() {
		return result
	}
	s.graphCacheMu.Lock()
	if cached := s.graphCache; cached != nil && time.Since(cached.at) < 30*time.Second {
		s.graphCacheMu.Unlock()
		return *cached
	}
	s.graphCacheMu.Unlock()
	result.at = time.Now()
	if raw, err := s.account.RunRaw(ctx, "peers", nil, 12*time.Second); err == nil {
		var peers map[string]string
		if json.Unmarshal(raw, &peers) == nil {
			result.peers = peers
		}
	}
	if raw, err := s.account.RunRaw(ctx, "friend-list", nil, 12*time.Second); err == nil {
		var friends struct {
			Friends []struct {
				FriendID string `json:"friendId"`
			} `json:"friends"`
		}
		if json.Unmarshal(raw, &friends) == nil {
			for i, friend := range friends.Friends {
				if i >= 50 || friend.FriendID == "" {
					continue
				}
				input, err := encodeActionPayload(map[string]any{"friendId": friend.FriendID})
				if err != nil {
					continue
				}
				devicesRaw, err := s.account.RunRaw(ctx, "friend-devices", input, 8*time.Second)
				if err != nil {
					continue
				}
				var devices struct {
					Devices []struct {
						PublicKey string `json:"publicKey"`
						Name      string `json:"name"`
					} `json:"devices"`
				}
				if json.Unmarshal(devicesRaw, &devices) != nil {
					continue
				}
				for _, device := range devices.Devices {
					key := strings.ToLower(strings.TrimSpace(device.PublicKey))
					if isPublicKeyString(key) {
						result.friendDevices[key] = device.Name
					}
				}
			}
		}
	}
	s.graphCacheMu.Lock()
	s.graphCache = &result
	s.graphCacheMu.Unlock()
	return result
}

func (s *Server) backgroundConnect(key string) {
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		_ = s.core.Connect(ctx, key, "", "")
	}()
}

// ---------------- GET handlers ----------------

func (s *Server) handleAPIGet(w http.ResponseWriter, r *http.Request) bool {
	switch r.URL.Path {
	case "/api/overview":
		s.handleOverview(w, r)
	case "/api/devices":
		s.handleDevices(w, r)
	case "/api/devices/permissions":
		s.handleGetPermissions(w, r)
	case "/api/account/status":
		s.handleAccountStatus(w, r)
	case "/api/friends":
		s.handleFriends(w, r)
	case "/api/friends/devices":
		s.handleFriendDevices(w, r)
	case "/api/shares":
		s.handleShares(w, r)
	case "/api/trust":
		s.handleTrust(w, r)
	case "/api/services":
		s.handleServices(w, r)
	case "/api/settings":
		s.handleSettings(w, r)
	case "/api/routes":
		s.handleGetRoutes(w, r)
	case "/api/settings/core-autostart":
		s.handleGetCoreAutostart(w, r)
	case "/api/logs":
		s.handleLogs(w, r)
	case "/api/activity":
		s.handleActivity(w, r)
	default:
		return false
	}
	return true
}

func (s *Server) fillOfflineSettings(response map[string]any) {
	localCfg, err := readCoreConfigSafe(s.cfg.DataDir)
	if err == nil {
		response["tunOn"] = localCfg.TunOn
		response["forwardOn"] = localCfg.ForwardOn
	}
}

func (s *Server) handleOverview(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	status := s.lifecycle.Status(ctx)
	local, _ := ReadPublicIdentity(s.cfg.DataDir)
	response := map[string]any{
		"core":                   status,
		"localIdentity":          local,
		"dataDir":                s.cfg.DataDir,
		"autoConnectSameAccount": AccountAutoConnectEnabled(s.cfg.DataDir),
		"accountServiceURL": map[string]any{
			"custom":    ReadAccountServiceURL(s.cfg.DataDir),
			"effective": EffectiveAccountServiceURL(s.cfg.DataDir),
		},
		"accountActivated": s.account != nil && s.account.Activated(),
	}
	if !status.Reachable {
		s.fillOfflineSettings(response)
		apiOK(w, response)
		return
	}
	fail := func(err error) {
		status.Reachable = false
		status.Message = err.Error()
		response["core"] = status
		response["coreError"] = err.Error()
		s.fillOfflineSettings(response)
		apiOK(w, response)
	}
	version, err := s.core.Version(ctx)
	if err != nil {
		fail(err)
		return
	}
	config, err := s.core.Config(ctx)
	if err != nil {
		fail(err)
		return
	}
	view, err := s.core.View(ctx)
	if err != nil {
		fail(err)
		return
	}
	connections, err := s.core.Connections(ctx)
	if err != nil {
		fail(err)
		return
	}
	onForwards, err := s.core.OnForwards(ctx)
	if err != nil {
		fail(err)
		return
	}
	published, _ := s.core.MyForwards(ctx)
	online := 0
	for _, device := range connections {
		state := strings.ToLower(device.Status)
		if state == "online" || state == "connected" || state == "已连接" {
			online++
		}
	}
	response["version"] = version
	response["config"] = config
	response["tunOn"] = config.TunOn
	response["forwardOn"] = config.ForwardOn
	response["whiteListMode"] = config.WhiteListMode
	response["network"] = view.Network
	response["networkDiagnostic"] = view.NetworkDiagnostic
	response["onlineDevices"] = online
	response["deviceCount"] = len(connections)
	response["forwardCount"] = len(onForwards)
	response["onForwardNum"] = view.OnForwardNum
	response["publishedCount"] = len(published)
	apiOK(w, response)
}

func (s *Server) handleDevices(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	connections, err := s.core.Connections(ctx)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	config, cfgErr := s.core.Config(ctx)
	whitelist := map[string]string{}
	if cfgErr == nil {
		whitelist = config.Whitelist
	}
	blacklist := map[string]string{}
	if current, blErr := s.core.PeerBlacklist(ctx); blErr == nil {
		blacklist = current
	}
	graph := s.accountGraph(ctx)
	seen := map[string]bool{}
	devices := make([]map[string]any, 0, len(connections)+len(graph.peers)+len(graph.friendDevices))
	addFlags := func(item map[string]any, key string) {
		label, inWhitelist := whitelist[key]
		lighthouse := strings.HasPrefix(label, "@lighthouse:")
		_, accountPeer := graph.peers[key]
		_, friend := graph.friendDevices[key]
		_, blocked := blacklist[key]
		item["trusted"] = inWhitelist && !lighthouse
		item["trustedLabel"] = label
		item["lighthouse"] = lighthouse
		item["accountPeer"] = accountPeer
		item["friend"] = friend
		item["blocked"] = blocked
		if blockedLabel, ok := blacklist[key]; ok {
			item["blockedLabel"] = blockedLabel
		}
	}
	for _, d := range connections {
		key := strings.ToLower(d.PublicKey)
		seen[key] = true
		item := map[string]any{
			"name": d.Name, "status": d.Status, "masterName": d.MasterName, "addr": d.Addr,
			"tunAddr": d.TunAddr, "connectTime": d.ConnectTime, "activeTime": d.ActiveTime,
			"forwardNum": d.ForwardNum, "publicKey": d.PublicKey, "delay": d.Delay, "relayPublicKey": d.RelayPublicKey,
		}
		addFlags(item, key)
		devices = append(devices, item)
	}
	for key, name := range graph.peers {
		if seen[key] {
			continue
		}
		seen[key] = true
		item := map[string]any{"name": name, "status": "Offline", "publicKey": key}
		addFlags(item, key)
		devices = append(devices, item)
	}
	for key, name := range graph.friendDevices {
		if seen[key] {
			continue
		}
		seen[key] = true
		item := map[string]any{"name": name, "status": "Offline", "publicKey": key}
		addFlags(item, key)
		devices = append(devices, item)
	}
	apiOK(w, map[string]any{"devices": devices, "connected": len(connections)})
}

func (s *Server) handleGetPermissions(w http.ResponseWriter, r *http.Request) {
	key, err := normalizePublicKey(r.URL.Query().Get("publicKey"))
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	details, err := s.core.GetPeerPermissionDetails(r.Context(), key)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	apiOK(w, map[string]any{"publicKey": key, "grants": details.Grants, "routes": details.Routes, "accountPeer": details.AccountPeer})
}

func (s *Server) handleAccountStatus(w http.ResponseWriter, r *http.Request) {
	activated, status, err := s.checkAccount(r.Context(), false)
	response := map[string]any{"activated": activated}
	if activated {
		if status != nil {
			response["status"] = status
		}
		if err != nil {
			response["error"] = err.Error()
		}
	}
	apiOK(w, response)
}

func (s *Server) handleFriends(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	ctx := r.Context()
	friends, err := s.runAccountAction(ctx, "friend-list", nil, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	requests, err := s.runAccountAction(ctx, "friend-requests", nil, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	apiOK(w, map[string]any{
		"friends":  friends["friends"],
		"incoming": requests["incoming"],
		"outgoing": requests["outgoing"],
	})
}

func (s *Server) handleFriendDevices(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	friendID, err := validateSafeID(r.URL.Query().Get("friendId"), "好友 ID")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "friend-devices", map[string]any{"friendId": friendID}, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	apiOK(w, map[string]any{"devices": result["devices"]})
}

func (s *Server) handleShares(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	result, err := s.runAccountAction(r.Context(), "share-list", nil, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	apiOK(w, map[string]any{"shares": result["shares"]})
}

func (s *Server) handleTrust(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	ctx := r.Context()
	pending, err := s.runAccountAction(ctx, "trust-pending", nil, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	outgoing, err := s.runAccountAction(ctx, "trust-outgoing", nil, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	apiOK(w, map[string]any{"pending": pending["pending"], "outgoing": outgoing["outgoing"]})
}

func (s *Server) handleServices(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	published, err := s.core.MyForwards(ctx)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	active, err := s.core.OnForwards(ctx)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	blocked, err := s.core.GetForwardBlockedAddresses(ctx)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	apiOK(w, map[string]any{"published": published, "active": active, "blockedAddresses": blocked})
}

func (s *Server) handleSettings(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	config, err := s.core.Config(ctx)
	coreReachable := err == nil
	if err != nil {
		config, _ = readCoreConfigSafe(s.cfg.DataDir)
		config.Whitelist = map[string]string{}
	}
	lighthouses := make([]map[string]any, 0)
	for key, label := range config.Whitelist {
		if strings.HasPrefix(label, "@lighthouse:") {
			lighthouses = append(lighthouses, map[string]any{
				"publicKey": key,
				"label":     label,
				"name":      strings.TrimSpace(strings.TrimPrefix(label, "@lighthouse:")),
			})
		}
	}
	custom := ReadAccountServiceURL(s.cfg.DataDir)
	apiOK(w, map[string]any{
		"dataDir":                s.cfg.DataDir,
		"listen":                 s.cfg.Listen,
		"allowRemote":            s.cfg.AllowRemote,
		"coreReachable":          coreReachable,
		"tunOn":                  config.TunOn,
		"forwardOn":              config.ForwardOn,
		"whiteListMode":          config.WhiteListMode,
		"autoConnectSameAccount": AccountAutoConnectEnabled(s.cfg.DataDir),
		"accountServiceURL": map[string]any{
			"custom":    custom,
			"effective": EffectiveAccountServiceURL(s.cfg.DataDir),
		},
		"lighthouses":       lighthouses,
		"accountActivated":  s.account != nil && s.account.Activated(),
		"coreAutostart":     s.coreAutostartStatus(ctx),
		"adminPasswordHint": "通过环境变量 GULLIX_WEB_PASSWORD 或数据目录 config/web-admin-password 配置",
		"systemd": map[string]any{
			"coreUnit":     "gullix-core.service",
			"webUnit":      "gullix-web.service",
			"passwordFile": "config/web-admin-password",
			"hint":         "可使用 systemd 用户服务管理核心与 Web；日志通过 journalctl --user -u gullix-web -f 查看",
		},
	})
}

func readRedactionPassKey(dataDir string) string {
	id, err := readCoreIdentity(dataDir)
	if err != nil {
		return ""
	}
	return id.passKey
}

func tailLines(filePath string, maxLines, maxBytes int) []string {
	file, err := os.Open(filePath)
	if err != nil {
		return []string{}
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil || !info.Mode().IsRegular() {
		return []string{}
	}
	size := info.Size()
	if maxBytes <= 0 {
		maxBytes = 256 << 10
	}
	start := size - int64(maxBytes)
	if start < 0 {
		start = 0
	}
	if _, err := file.Seek(start, 0); err != nil {
		return []string{}
	}
	data, err := io.ReadAll(io.LimitReader(file, int64(maxBytes)))
	if err != nil {
		return []string{}
	}
	text := strings.ReplaceAll(string(data), "\r\n", "\n")
	lines := strings.Split(text, "\n")
	if start > 0 && len(lines) > 1 {
		lines = lines[1:] // drop partial first line
	}
	if len(lines) > maxLines {
		lines = lines[len(lines)-maxLines:]
	}
	return lines
}

func (s *Server) handleLogs(w http.ResponseWriter, r *http.Request) {
	source := strings.TrimSpace(r.URL.Query().Get("source"))
	if source == "" {
		source = "core"
	}
	var path string
	switch source {
	case "core":
		path = filepath.Join(s.cfg.DataDir, "logs", "core.log")
	case "web":
		path = filepath.Join(s.cfg.DataDir, "logs", "web-core.log")
	default:
		apiError(w, http.StatusBadRequest, "不支持的日志来源")
		return
	}
	linesCount := 200
	if raw := r.URL.Query().Get("lines"); raw != "" {
		if parsed, err := strconv.Atoi(raw); err == nil && parsed > 0 && parsed <= 500 {
			linesCount = parsed
		}
	}
	lines := tailLines(path, linesCount, 256<<10)
	passKey := readRedactionPassKey(s.cfg.DataDir)
	for i := range lines {
		lines[i] = redactSecrets(lines[i], passKey)
	}
	apiOK(w, map[string]any{"source": source, "lines": lines})
}

func (s *Server) handleActivity(w http.ResponseWriter, r *http.Request) {
	limit := 100
	if raw := r.URL.Query().Get("limit"); raw != "" {
		if parsed, err := strconv.Atoi(raw); err == nil && parsed > 0 && parsed <= 200 {
			limit = parsed
		}
	}
	apiOK(w, map[string]any{"activity": s.activity.List(limit)})
}

// ---------------- POST handlers ----------------

func (s *Server) handleAPIPost(w http.ResponseWriter, r *http.Request) bool {
	switch r.URL.Path {
	case "/api/core/start":
		s.handleCoreAction(w, r, "start")
	case "/api/core/stop":
		s.handleCoreAction(w, r, "stop")
	case "/api/core/restart":
		s.handleCoreAction(w, r, "restart")
	case "/api/devices/connect":
		s.handleDeviceConnect(w, r)
	case "/api/devices/disconnect":
		s.handleDeviceAction(w, r, "disconnect")
	case "/api/devices/remove":
		s.handleDeviceAction(w, r, "remove")
	case "/api/devices/reconnect":
		s.handleDeviceAction(w, r, "reconnect")
	case "/api/devices/trust":
		s.handleDeviceTrust(w, r)
	case "/api/devices/block":
		s.handleDeviceBlock(w, r)
	case "/api/devices/permissions":
		s.handleSetPermission(w, r)
	case "/api/account/activate":
		s.handleAccountActivate(w, r)
	case "/api/account/unbind":
		s.handleAccountUnbind(w, r)
	case "/api/account/check":
		s.handleAccountCheck(w, r)
	case "/api/friends/request":
		s.handleFriendRequest(w, r)
	case "/api/friends/respond":
		s.handleFriendRespond(w, r)
	case "/api/friends/remove":
		s.handleFriendRemove(w, r)
	case "/api/shares/create":
		s.handleShareCreate(w, r)
	case "/api/shares/revoke":
		s.handleShareRevoke(w, r)
	case "/api/shares/join":
		s.handleShareJoin(w, r)
	case "/api/trust/request":
		s.handleTrustRequest(w, r)
	case "/api/trust/respond":
		s.handleTrustRespond(w, r)
	case "/api/trust/cancel":
		s.handleTrustCancel(w, r)
	case "/api/services/publish":
		s.handleServicePublish(w, r)
	case "/api/services/delete":
		s.handleServiceDelete(w, r)
	case "/api/services/open":
		s.handleServiceOpen(w, r)
	case "/api/services/stop":
		s.handleServiceStop(w, r)
	case "/api/services/blocked-addresses":
		s.handleBlockedAddresses(w, r)
	case "/api/settings/core-autostart":
		s.handleSetCoreAutostart(w, r)
	case "/api/settings/tun":
		s.handleSettingTun(w, r)
	case "/api/routes/settings":
		s.handleSetRouteSettings(w, r)
	case "/api/settings/auto-connect":
		s.handleSettingAutoConnect(w, r)
	case "/api/settings/account-url":
		s.handleSettingAccountURL(w, r)
	case "/api/settings/lighthouse":
		s.handleSettingLighthouse(w, r)
	case "/api/settings/lighthouse/remove":
		s.handleSettingLighthouseRemove(w, r)
	default:
		return false
	}
	return true
}

func (s *Server) handleCoreAction(w http.ResponseWriter, r *http.Request, action string) {
	ctx := r.Context()
	var message string
	var err error
	switch action {
	case "start":
		message, err = s.lifecycle.Start(ctx)
	case "stop":
		message, err = s.lifecycle.Stop(ctx)
	case "restart":
		message, err = s.lifecycle.Restart(ctx)
	}
	if err != nil {
		s.record(r, "core."+action, "core", "failed", err.Error())
		apiError(w, lifecycleErrorStatus(err), err.Error())
		return
	}
	s.record(r, "core."+action, "core", "success", message)
	apiOK(w, map[string]any{"message": message, "core": s.lifecycle.Status(ctx)})
}

func (s *Server) handleDeviceConnect(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Target      string `json:"target"`
		ExpectedKey string `json:"expectedKey"`
	}
	if err := decodeJSONBody(w, r, &body, 64<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	target := strings.ToLower(strings.TrimSpace(body.Target))
	if target == "" {
		apiError(w, http.StatusBadRequest, "请填写目标设备公钥或 host:port 地址")
		return
	}
	isKey := isPublicKeyString(target)
	if !isKey {
		normalized, err := validateEndpoint(target)
		if err != nil {
			apiError(w, http.StatusBadRequest, "请输入 64 位设备公钥或有效的 host:port 地址")
			return
		}
		target = normalized
	}
	expected := ""
	if raw := strings.TrimSpace(body.ExpectedKey); raw != "" {
		key, err := normalizePublicKey(raw)
		if err != nil {
			apiError(w, http.StatusBadRequest, "固定对端公钥无效："+err.Error())
			return
		}
		if isKey {
			apiError(w, http.StatusBadRequest, "固定公钥校验仅用于 host:port 地址连接")
			return
		}
		expected = key
	}
	if err := s.core.Connect(r.Context(), target, expected, ""); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "device.connect", target, "success", "发起连接")
	apiOK(w, map[string]any{"message": "已发起连接请求"})
}

func (s *Server) handleDeviceAction(w http.ResponseWriter, r *http.Request, action string) {
	var body struct {
		Name string `json:"name"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	name, err := validateName(body.Name, "设备名称或公钥")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	ctx := r.Context()
	switch action {
	case "disconnect":
		err = s.core.Disconnect(ctx, name)
	case "remove":
		err = s.core.Remove(ctx, name)
	case "reconnect":
		err = s.core.Reconnect(ctx, name)
	}
	if err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "device."+action, name, "success", "")
	apiOK(w, map[string]any{"message": "操作已完成"})
}

func (s *Server) handleDeviceTrust(w http.ResponseWriter, r *http.Request) {
	var body struct {
		PublicKey string `json:"publicKey"`
		Label     string `json:"label"`
		Remove    bool   `json:"remove"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	key, err := normalizePublicKey(body.PublicKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	label := ""
	if !body.Remove {
		label, err = validateLabel(body.Label)
		if err != nil {
			apiError(w, http.StatusBadRequest, err.Error())
			return
		}
	}
	if err := s.core.TrustPeer(r.Context(), key, label, body.Remove); err != nil {
		writeCoreError(w, err)
		return
	}
	action := "device.trust"
	result := "success"
	if body.Remove {
		action = "device.untrust"
		result = "removed"
	}
	s.record(r, action, key, result, label)
	apiOK(w, map[string]any{"message": "信任设置已更新"})
}

func (s *Server) handleDeviceBlock(w http.ResponseWriter, r *http.Request) {
	var body struct {
		PublicKey string `json:"publicKey"`
		Label     string `json:"label"`
		Remove    bool   `json:"remove"`
		Temporary bool   `json:"temporary"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	key, err := normalizePublicKey(body.PublicKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	label := ""
	if !body.Remove {
		label, err = validateLabel(body.Label)
		if err != nil {
			apiError(w, http.StatusBadRequest, err.Error())
			return
		}
	}
	if err := s.core.SetPeerBlock(r.Context(), key, label, body.Remove, body.Temporary && !body.Remove); err != nil {
		writeCoreError(w, err)
		return
	}
	action := "device.block"
	result := "success"
	if body.Remove {
		action = "device.unblock"
		result = "removed"
	}
	s.record(r, action, key, result, label)
	apiOK(w, map[string]any{"message": "屏蔽设置已更新"})
}

func (s *Server) handleSetPermission(w http.ResponseWriter, r *http.Request) {
	var body struct {
		PublicKey  string `json:"publicKey"`
		Capability string `json:"capability"`
		Network    string `json:"network"`
		Protocol   string `json:"protocol"`
		PortStart  uint32 `json:"portStart"`
		PortEnd    uint32 `json:"portEnd"`
		Remove     bool   `json:"remove"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	key, err := normalizePublicKey(body.PublicKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	capability := strings.ToLower(strings.TrimSpace(body.Capability))
	network := strings.TrimSpace(body.Network)
	protocol := strings.ToLower(strings.TrimSpace(body.Protocol))
	switch capability {
	case "tun.join":
		if network != "" || protocol != "" || body.PortStart != 0 || body.PortEnd != 0 {
			apiError(w, http.StatusBadRequest, "TUN 权限不支持地址、协议或端口过滤条件")
			return
		}
	case "forward.access":
		if len(network) > 128 {
			apiError(w, http.StatusBadRequest, "目标地址或 CIDR 过长")
			return
		}
		if protocol != "" && protocol != "tcp" && protocol != "udp" {
			apiError(w, http.StatusBadRequest, "协议仅支持 tcp、udp 或留空")
			return
		}
		if body.PortStart > 65535 || body.PortEnd > 65535 {
			apiError(w, http.StatusBadRequest, "端口必须在 0–65535 范围内")
			return
		}
		if body.PortStart > 0 && body.PortEnd > 0 && body.PortStart > body.PortEnd {
			apiError(w, http.StatusBadRequest, "起始端口不能大于结束端口")
			return
		}
	case "lan.route":
		if network == "" || protocol != "" || body.PortStart != 0 || body.PortEnd != 0 {
			apiError(w, http.StatusBadRequest, "局域网路由权限需要且仅需要有效的 Network CIDR")
			return
		}
	default:
		apiError(w, http.StatusBadRequest, "不支持的权限能力")
		return
	}
	err = s.core.SetPeerPermission(r.Context(), CorePermissionRequest{
		PublicKey: key, Capability: capability, Network: network, Protocol: protocol,
		PortStart: body.PortStart, PortEnd: body.PortEnd, Remove: body.Remove,
	})
	if err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "permission.set", key, "success", capability)
	response := map[string]any{"message": "设备权限已更新"}
	if details, err := s.core.GetPeerPermissionDetails(r.Context(), key); err == nil {
		response["grants"] = details.Grants
		response["routes"] = details.Routes
		response["accountPeer"] = details.AccountPeer
	}
	apiOK(w, response)
}

func (s *Server) handleAccountActivate(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Key string `json:"key"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	key, err := ValidateActivationKey(body.Key)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if s.account == nil {
		apiError(w, http.StatusServiceUnavailable, "账号服务不可用")
		return
	}
	raw, err := s.account.RunRaw(r.Context(), "activate", []byte(key+"\n"), 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, redactSecrets(err.Error(), key))
		return
	}
	status, err := parseSafeAccountStatus(raw)
	if err != nil {
		apiError(w, http.StatusBadGateway, err.Error())
		return
	}
	s.invalidateAccountCaches()
	s.record(r, "account.activate", "current-device", "success", "激活或重新激活成功")
	apiOK(w, map[string]any{"status": status})
}

func (s *Server) handleAccountUnbind(w http.ResponseWriter, r *http.Request) {
	var body map[string]any
	if err := decodeOptionalJSON(w, r, &body, 8<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if s.account == nil || !s.account.Activated() {
		apiError(w, http.StatusBadRequest, "当前设备尚未激活")
		return
	}
	raw, err := s.account.RunRaw(r.Context(), "unbind", nil, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, sanitizeSensitiveText(err.Error()))
		return
	}
	_ = raw
	s.invalidateAccountCaches()
	s.record(r, "account.unbind", "current-device", "success", "已解绑当前激活 Key")
	apiOK(w, map[string]any{"status": "unbound", "message": "已解绑当前激活 Key"})
}

func (s *Server) handleAccountCheck(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	_, status, err := s.checkAccount(r.Context(), true)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	apiOK(w, map[string]any{"status": status})
}

func (s *Server) handleFriendRequest(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		TargetKey string `json:"targetKey"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	targetKey, err := ValidateActivationKey(body.TargetKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "friend-request", map[string]any{"targetKey": targetKey}, 25*time.Second, targetKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	s.record(r, "friend.request", "好友申请", "success", "")
	response := map[string]any{"result": result, "message": "好友申请已发送"}
	apiOK(w, response)
}

func (s *Server) handleFriendRespond(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		RequestID string `json:"requestId"`
		Accept    *bool  `json:"accept"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	requestID, err := validateSafeID(body.RequestID, "申请 ID")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if body.Accept == nil {
		apiError(w, http.StatusBadRequest, "缺少 accept 字段")
		return
	}
	result, err := s.runAccountAction(r.Context(), "friend-respond", map[string]any{"requestId": requestID, "accept": *body.Accept}, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	s.record(r, "friend.respond", "好友申请", "success", fmt.Sprintf("accept=%v", *body.Accept))
	apiOK(w, map[string]any{"result": result, "message": "好友申请已处理"})
}

func (s *Server) handleFriendRemove(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		FriendID string `json:"friendId"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	friendID, err := validateSafeID(body.FriendID, "好友 ID")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "friend-remove", map[string]any{"friendId": friendID}, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	s.invalidateAccountCaches()
	s.record(r, "friend.remove", friendID, "success", "")
	apiOK(w, map[string]any{"result": result, "message": "已解除好友关系"})
}

func (s *Server) handleShareCreate(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		ExpiresInSeconds int64 `json:"expiresInSeconds"`
		SingleUse        bool  `json:"singleUse"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if body.ExpiresInSeconds < 0 || (body.ExpiresInSeconds != 0 && (body.ExpiresInSeconds < 60 || body.ExpiresInSeconds > 365*24*3600)) {
		apiError(w, http.StatusBadRequest, "有效期需在 60 秒到 365 天之间")
		return
	}
	payload := map[string]any{"singleUse": body.SingleUse}
	if body.ExpiresInSeconds > 0 {
		payload["expiresInSeconds"] = body.ExpiresInSeconds
	}
	result, err := s.runAccountAction(r.Context(), "share-create", payload, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	code, _ := result["code"].(string)
	if code == "" {
		apiError(w, http.StatusBadGateway, "分享码创建响应缺少明文分享码")
		return
	}
	if _, err := ValidateShareCode(code); err != nil {
		apiError(w, http.StatusBadGateway, "分享码创建响应格式无效")
		return
	}
	// The plaintext code is only returned in this response and is never logged
	// or persisted by the web server.
	s.record(r, "share.create", "分享码", "success", "")
	apiOK(w, map[string]any{
		"shareId":   result["shareId"],
		"code":      code,
		"expiresAt": result["expiresAt"],
		"singleUse": result["singleUse"],
		"message":   "分享码已创建，明文只显示一次，请立即保存",
	})
}

func (s *Server) handleShareRevoke(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		ShareID string `json:"shareId"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	shareID, err := validateSafeID(body.ShareID, "分享码 ID")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "share-revoke", map[string]any{"shareId": shareID}, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	s.record(r, "share.revoke", shareID, "success", "")
	apiOK(w, map[string]any{"result": result, "message": "分享码已吊销"})
}

func (s *Server) handleShareJoin(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		Code string `json:"code"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	code, err := ValidateShareCode(body.Code)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "share-join", map[string]any{"code": code}, 25*time.Second, code)
	if err != nil {
		apiError(w, http.StatusBadRequest, redactSecrets(err.Error(), code))
		return
	}
	s.invalidateAccountCaches()
	s.record(r, "share.join", "分享码", "success", "")
	apiOK(w, map[string]any{"result": result, "message": "已通过分享码加入好友"})
}

func (s *Server) handleTrustRequest(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		TargetPublicKey string `json:"targetPublicKey"`
		Note            string `json:"note"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	key, err := normalizePublicKey(body.TargetPublicKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	note, err := validateNote(body.Note)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "trust-request", map[string]any{"targetPublicKey": key, "note": note}, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	s.record(r, "trust.request", key, "success", "")
	apiOK(w, map[string]any{"result": result, "message": "信任请求已发送"})
}

func findPendingTrust(pending map[string]any, requestID string) (key, name string) {
	list, _ := pending["pending"].([]any)
	for _, raw := range list {
		item, _ := raw.(map[string]any)
		id, _ := item["requestId"].(string)
		if id != requestID {
			continue
		}
		key, _ = item["fromDeviceKey"].(string)
		name, _ = item["fromDeviceName"].(string)
		return strings.ToLower(strings.TrimSpace(key)), strings.TrimSpace(name)
	}
	return "", ""
}

func (s *Server) handleTrustRespond(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		RequestID string `json:"requestId"`
		Decision  string `json:"decision"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	requestID, err := validateSafeID(body.RequestID, "信任请求 ID")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	decision := strings.TrimSpace(body.Decision)
	switch decision {
	case "accept", "accept_once", "reject", "decline_5m", "block":
	default:
		apiError(w, http.StatusBadRequest, "未知处理动作")
		return
	}
	ctx := r.Context()
	fromKey := ""
	fromName := ""
	if decision == "accept" || decision == "block" {
		if pending, pendingErr := s.runAccountAction(ctx, "trust-pending", nil, 15*time.Second); pendingErr == nil {
			fromKey, fromName = findPendingTrust(pending, requestID)
		}
	}
	result, err := s.runAccountAction(ctx, "trust-respond", map[string]any{"requestId": requestID, "decision": decision}, 25*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	response := map[string]any{"result": result, "message": "信任请求已处理"}
	switch decision {
	case "accept":
		if !isPublicKeyString(fromKey) {
			apiError(w, http.StatusBadGateway, "已接受请求，但无法确定对方设备公钥，未能写入本机信任")
			return
		}
		if err := s.core.TrustPeer(ctx, fromKey, validateTrustLabelSafe(fromName), false); err != nil {
			s.record(r, "trust.respond", requestID, "partial", "accepted but core trust failed")
			apiError(w, coreErrorStatus(err), "已接受请求，但本机信任设备失败: "+err.Error())
			return
		}
		response["trusted"] = true
		response["message"] = "已接受并信任该设备"
		s.backgroundConnect(fromKey)
	case "block":
		if isPublicKeyString(fromKey) {
			if err := s.core.SetPeerBlock(ctx, fromKey, validateTrustLabelSafe(fromName), false, false); err != nil {
				s.record(r, "trust.respond", requestID, "partial", "blocked remotely but local block failed")
				apiError(w, coreErrorStatus(err), "已记录拉黑，但本机核心屏蔽失败: "+err.Error())
				return
			}
		}
		response["message"] = "已拉黑该设备"
	case "accept_once":
		response["message"] = "已同意本次连接"
	case "reject", "decline_5m":
		response["message"] = "已拒绝该请求"
	}
	s.record(r, "trust.respond", requestID, "success", decision)
	apiOK(w, response)
}

func validateTrustLabelSafe(name string) string {
	value := strings.TrimSpace(name)
	if len([]rune(value)) > 120 || strings.ContainsAny(value, "\r\n\x00=") {
		return ""
	}
	return value
}

func (s *Server) handleTrustCancel(w http.ResponseWriter, r *http.Request) {
	if !s.requireActivated(w) {
		return
	}
	var body struct {
		RequestID string `json:"requestId"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	requestID, err := validateSafeID(body.RequestID, "信任请求 ID")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	result, err := s.runAccountAction(r.Context(), "trust-cancel", map[string]any{"requestId": requestID}, 20*time.Second)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	s.record(r, "trust.cancel", requestID, "success", "")
	apiOK(w, map[string]any{"result": result, "message": "已取消信任请求"})
}

func parsePortsInput(raw json.RawMessage) ([]string, error) {
	if len(bytes.TrimSpace(raw)) == 0 || string(bytes.TrimSpace(raw)) == "null" {
		return nil, errors.New("请填写至少一个端口")
	}
	var values []string
	var single string
	if err := json.Unmarshal(raw, &single); err == nil {
		values = strings.FieldsFunc(single, func(r rune) bool {
			return r == '|' || r == ',' || r == '，' || r == ' ' || r == '\t' || r == '\r' || r == '\n'
		})
	} else if err := json.Unmarshal(raw, &values); err != nil {
		return nil, errors.New("端口列表格式无效")
	}
	if len(values) == 0 {
		return nil, errors.New("请填写至少一个端口")
	}
	if len(values) > 64 {
		return nil, errors.New("一次最多发布 64 个端口")
	}
	seen := map[string]bool{}
	ports := make([]string, 0, len(values))
	for _, item := range values {
		value := strings.TrimSpace(item)
		port, err := strconv.Atoi(value)
		if err != nil || port < 1 || port > 65535 {
			return nil, fmt.Errorf("端口无效：%q", value)
		}
		canonical := strconv.Itoa(port)
		if !seen[canonical] {
			seen[canonical] = true
			ports = append(ports, canonical)
		}
	}
	return ports, nil
}

func (s *Server) handleServicePublish(w http.ResponseWriter, r *http.Request) {
	var body struct {
		IP     string          `json:"ip"`
		Proto  string          `json:"proto"`
		Ports  json.RawMessage `json:"ports"`
		Notice string          `json:"notice"`
	}
	if err := decodeJSONBody(w, r, &body, 64<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	ip := strings.TrimSpace(body.IP)
	if parsed := net.ParseIP(ip); parsed == nil || strings.Contains(ip, "%") {
		apiError(w, http.StatusBadRequest, "目标 IP 地址无效")
		return
	}
	proto := strings.ToLower(strings.TrimSpace(body.Proto))
	if proto != "tcp" && proto != "udp" {
		apiError(w, http.StatusBadRequest, "协议仅支持 tcp 或 udp")
		return
	}
	ports, err := parsePortsInput(body.Ports)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	notice, err := validateNote(body.Notice)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := s.core.SetNewForward(r.Context(), ip, proto, ports, notice); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "service.publish", ip+":"+strings.Join(ports, ",")+"/"+proto, "success", "")
	apiOK(w, map[string]any{"message": "服务已发布"})
}

func (s *Server) handleServiceDelete(w http.ResponseWriter, r *http.Request) {
	var body struct {
		ForwardName string `json:"forwardName"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	name, err := validateName(body.ForwardName, "服务名称")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := s.core.DeleteForward(r.Context(), name); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "service.delete", name, "success", "")
	apiOK(w, map[string]any{"message": "已删除发布服务"})
}

func (s *Server) handleServiceOpen(w http.ResponseWriter, r *http.Request) {
	var body struct {
		TargetName  string `json:"targetName"`
		ForwardName string `json:"forwardName"`
		ListenAddr  string `json:"listenAddr"`
	}
	if err := decodeJSONBody(w, r, &body, 32<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	target := strings.ToLower(strings.TrimSpace(body.TargetName))
	if !isPublicKeyString(target) {
		target = strings.TrimSpace(body.TargetName)
		if len(target) == 0 || len(target) > 128 || strings.ContainsAny(target, "\r\n\x00") {
			apiError(w, http.StatusBadRequest, "目标设备名称或公钥无效")
			return
		}
	}
	forwardName, err := validateName(body.ForwardName, "远端服务名称")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	listen, ok := JettyNat.ForwardListenAddress(strings.TrimSpace(body.ListenAddr))
	if !ok {
		apiError(w, http.StatusBadRequest, "请输入本机 IP 地址和端口（1–65535），IPv6 地址请用方括号括起")
		return
	}
	if err := s.core.OpenForward(r.Context(), target, forwardName, listen); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "service.open", target+"/"+forwardName, "success", "")
	apiOK(w, map[string]any{"message": "已创建本机访问映射"})
}

func (s *Server) handleServiceStop(w http.ResponseWriter, r *http.Request) {
	var body struct {
		InfoName    string `json:"infoName"`
		ForwardName string `json:"forwardName"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	infoName, err := validateName(body.InfoName, "目标设备")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	forwardName, err := validateName(body.ForwardName, "映射名称")
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := s.core.StopForward(r.Context(), infoName, forwardName); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "service.stop", infoName+"/"+forwardName, "success", "")
	apiOK(w, map[string]any{"message": "已停止转发映射"})
}

func (s *Server) handleBlockedAddresses(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Addresses []string `json:"addresses"`
	}
	if err := decodeJSONBody(w, r, &body, 64<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if len(body.Addresses) > 128 {
		apiError(w, http.StatusBadRequest, "黑名单最多 128 条")
		return
	}
	addresses := make([]string, 0, len(body.Addresses))
	for _, raw := range body.Addresses {
		value := strings.TrimSpace(raw)
		if value == "" {
			continue
		}
		if _, _, err := net.ParseCIDR(value); err != nil {
			if net.ParseIP(value) == nil {
				apiError(w, http.StatusBadRequest, "无效的地址或 CIDR："+value)
				return
			}
		}
		addresses = append(addresses, value)
	}
	if err := s.core.SetForwardBlockedAddresses(r.Context(), addresses); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "service.blocklist", "forward-blocked-addresses", "success", fmt.Sprintf("%d rules", len(addresses)))
	apiOK(w, map[string]any{"success": true, "message": "转发目标黑名单已更新"})
}

func (s *Server) handleGetCoreAutostart(w http.ResponseWriter, r *http.Request) {
	status := s.coreAutostartStatus(r.Context())
	apiOK(w, map[string]any{"coreAutostart": status})
}

func (s *Server) handleSetCoreAutostart(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Enabled *bool `json:"enabled"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if body.Enabled == nil {
		apiError(w, http.StatusBadRequest, "缺少 enabled 字段")
		return
	}
	if s.boot == nil || !s.boot.Supported() {
		apiError(w, http.StatusBadRequest, ErrUnsupported.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()
	state, err := s.boot.UnitState(ctx)
	if err != nil {
		if errors.Is(err, ErrUnitMissing) {
			apiError(w, http.StatusConflict, "未找到用户级 gullix-core.service；请先运行 install.sh --service 创建用户服务")
			return
		}
		s.record(r, "settings.core-autostart", CoreServiceName, "failed", err.Error())
		apiError(w, bootErrorStatus(err), err.Error())
		return
	}
	if !state.Exists {
		apiError(w, http.StatusConflict, "未找到用户级 gullix-core.service；请先运行 install.sh --service 创建用户服务")
		return
	}
	enabled := *body.Enabled
	message := ""
	if enabled {
		if err := s.boot.EnableUnit(ctx); err != nil {
			s.record(r, "settings.core-autostart", CoreServiceName, "failed", err.Error())
			apiError(w, bootErrorStatus(err), "启用核心开机自启失败: "+err.Error())
			return
		}
		if err := s.boot.StartUnit(ctx); err != nil {
			s.record(r, "settings.core-autostart", CoreServiceName, "partial", "enabled but start failed")
			apiError(w, bootErrorStatus(err), "已启用核心开机自启，但启动 gullix-core.service 失败: "+err.Error()+"；请检查 systemctl --user status gullix-core.service")
			return
		}
		message = "已启用核心开机自启并启动 gullix-core.service"
	} else {
		if err := s.boot.DisableUnit(ctx); err != nil {
			s.record(r, "settings.core-autostart", CoreServiceName, "failed", err.Error())
			apiError(w, bootErrorStatus(err), "关闭核心开机自启失败: "+err.Error())
			return
		}
		message = "已取消核心开机自启；当前运行中的核心未被停止，如需停止请使用“停止核心”按钮"
	}
	status := s.coreAutostartStatus(ctx)
	if status.Warning != "" {
		message = message + "；注意：" + status.Warning
	}
	s.record(r, "settings.core-autostart", CoreServiceName, "success", fmt.Sprintf("enabled=%v", enabled))
	apiOK(w, map[string]any{
		"enabled":       enabled,
		"message":       message,
		"warning":       status.Warning,
		"coreAutostart": status,
	})
}

func (s *Server) handleSettingTun(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Enabled *bool `json:"enabled"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if body.Enabled == nil {
		apiError(w, http.StatusBadRequest, "缺少 enabled 字段")
		return
	}
	message, err := s.core.SetTun(r.Context(), *body.Enabled)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "settings.tun", "core", "success", fmt.Sprintf("enabled=%v", *body.Enabled))
	apiOK(w, map[string]any{"tunOn": *body.Enabled, "message": message})
}

func (s *Server) handleSettingAutoConnect(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Enabled *bool `json:"enabled"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if body.Enabled == nil {
		apiError(w, http.StatusBadRequest, "缺少 enabled 字段")
		return
	}
	if err := SetAccountAutoConnect(s.cfg.DataDir, *body.Enabled); err != nil {
		apiError(w, http.StatusInternalServerError, err.Error())
		return
	}
	s.record(r, "settings.auto-connect", "auto-connect-same-account", "success", fmt.Sprintf("enabled=%v", *body.Enabled))
	apiOK(w, map[string]any{"enabled": *body.Enabled, "message": "同账号自动连接设置已保存"})
}

func (s *Server) handleSettingAccountURL(w http.ResponseWriter, r *http.Request) {
	var body struct {
		URL string `json:"url"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	normalized, err := ValidateAccountServiceURL(body.URL)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := WriteAccountServiceURL(s.cfg.DataDir, normalized); err != nil {
		apiError(w, http.StatusInternalServerError, err.Error())
		return
	}
	s.record(r, "settings.account-url", "account-service-url", "success", "")
	message := "账号服务地址已保存"
	if normalized == "" {
		message = "已清除自定义账号服务地址，回退到环境变量或默认地址"
	} else {
		message = "账号服务地址已保存；gullix-init 立即使用，已运行的核心需要重启后生效"
	}
	apiOK(w, map[string]any{
		"custom":    normalized,
		"effective": EffectiveAccountServiceURL(s.cfg.DataDir),
		"message":   message,
	})
}

func (s *Server) handleSettingLighthouse(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Address   string `json:"address"`
		PublicKey string `json:"publicKey"`
		Name      string `json:"name"`
	}
	if err := decodeJSONBody(w, r, &body, 16<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	address, err := validateEndpoint(body.Address)
	if err != nil {
		apiError(w, http.StatusBadRequest, "灯塔地址无效："+err.Error())
		return
	}
	key, err := normalizePublicKey(body.PublicKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, "灯塔公钥无效："+err.Error())
		return
	}
	name := strings.TrimSpace(body.Name)
	if name == "" || len([]rune(name)) > 64 || strings.ContainsAny(name, "\r\n\x00=") {
		apiError(w, http.StatusBadRequest, "灯塔名称无效（最多 64 个字符，不含控制字符）")
		return
	}
	ctx := r.Context()
	config, err := s.core.Config(ctx)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	if label, exists := config.Whitelist[key]; exists && !strings.HasPrefix(label, "@lighthouse:") {
		apiError(w, http.StatusConflict, "该公钥已作为普通设备信任，不能同时配置为灯塔")
		return
	}
	label := "@lighthouse: " + name
	if err := s.core.TrustPeer(ctx, key, label, false); err != nil {
		writeCoreError(w, err)
		return
	}
	connectCtx, cancel := context.WithTimeout(ctx, 25*time.Second)
	err = s.core.Connect(connectCtx, address, "", key)
	cancel()
	if err != nil {
		s.record(r, "settings.lighthouse", key, "partial", "trust saved but connect failed")
		writeCoreError(w, err)
		return
	}
	s.record(r, "settings.lighthouse", key, "success", name)
	apiOK(w, map[string]any{"message": "自定义灯塔已保存并已发起连接"})
}

func (s *Server) handleSettingLighthouseRemove(w http.ResponseWriter, r *http.Request) {
	var body struct {
		PublicKey string `json:"publicKey"`
	}
	if err := decodeJSONBody(w, r, &body, 16*1024); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	key, err := normalizePublicKey(body.PublicKey)
	if err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	ctx := r.Context()
	config, err := s.core.Config(ctx)
	if err != nil {
		writeCoreError(w, err)
		return
	}
	label, exists := config.Whitelist[key]
	if !exists || !strings.HasPrefix(label, "@lighthouse:") {
		apiError(w, http.StatusBadRequest, "只能移除由灯塔配置添加的条目")
		return
	}
	_ = s.core.Disconnect(ctx, key)
	if err := s.core.TrustPeer(ctx, key, "", true); err != nil {
		writeCoreError(w, err)
		return
	}
	s.record(r, "settings.lighthouse.remove", key, "success", "")
	apiOK(w, map[string]any{"message": "已移除灯塔配置"})
}
