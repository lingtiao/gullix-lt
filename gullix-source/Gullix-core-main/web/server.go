package web

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"embed"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"io/fs"
	"mime"
	"net"
	"net/http"
	"net/url"
	"path"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

//go:embed static/*
var staticFiles embed.FS

const sessionCookieName = "gullix_web_session"

const contentSecurityPolicy = "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'"

// Server serves the embedded web console and the authenticated /api/* endpoints.
type Server struct {
	cfg            Config
	core           CoreClient
	lifecycle      CoreLifecycle
	boot           BootService
	account        AccountRunner
	passwordHash   [32]byte
	sessions       *sessionStore
	limiter        *loginLimiter
	activity       *activityLog
	mux            *http.ServeMux
	accountCacheMu sync.Mutex
	accountCache   *accountStatusCache
	graphCacheMu   sync.Mutex
	graphCache     *accountGraphCache
}

type accountStatusCache struct {
	status    map[string]any
	err       error
	checkedAt time.Time
}

type accountGraphCache struct {
	peers         map[string]string
	friendDevices map[string]string
	at            time.Time
}

func NewServer(cfg Config, core CoreClient, lifecycle CoreLifecycle, account AccountRunner) (*Server, error) {
	if cfg.DataDir == "" {
		return nil, errors.New("数据目录不能为空")
	}
	if cfg.Password == "" {
		return nil, errors.New("管理员口令不能为空")
	}
	if cfg.PasswordFile == "" {
		cfg.PasswordFile = filepath.Join(cfg.DataDir, "config", "web-admin-password")
	}
	password := cfg.Password
	cfg.Password = ""
	hash := sha256.Sum256([]byte(password))
	password = ""
	if core == nil || lifecycle == nil {
		return nil, errors.New("核心客户端与生命周期管理器不能为空")
	}
	if cfg.BootService == nil {
		cfg.BootService = NewSystemdManager()
	}
	s := &Server{
		cfg:          cfg,
		core:         core,
		lifecycle:    lifecycle,
		boot:         cfg.BootService,
		account:      account,
		passwordHash: hash,
		sessions:     newSessionStore(12 * time.Hour),
		limiter:      newLoginLimiter(5, 5*time.Minute),
		activity:     newActivityLog(200),
		mux:          http.NewServeMux(),
	}
	s.mux.HandleFunc("/api/", s.handleAPI)
	s.mux.HandleFunc("/", s.handleStatic)
	return s, nil
}

// Handler returns the HTTP handler with security headers and no-store caching.
func (s *Server) Handler() http.Handler {
	return securityHeaders(s.mux)
}

func securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Frame-Options", "DENY")
		h.Set("Referrer-Policy", "no-referrer")
		h.Set("Content-Security-Policy", contentSecurityPolicy)
		h.Set("Permissions-Policy", "camera=(), microphone=(), geolocation=()")
		h.Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	data, err := json.Marshal(value)
	if err != nil {
		data = []byte(`{"ok":false,"error":"响应序列化失败"}`)
		status = http.StatusInternalServerError
	}
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_, _ = w.Write(data)
}

func apiError(w http.ResponseWriter, status int, message string) {
	writeJSON(w, status, map[string]any{"ok": false, "error": message})
}

func apiOK(w http.ResponseWriter, payload map[string]any) {
	if payload == nil {
		payload = map[string]any{}
	}
	payload["ok"] = true
	writeJSON(w, http.StatusOK, payload)
}

func methodNotAllowed(w http.ResponseWriter) {
	w.Header().Set("Allow", "GET, POST")
	apiError(w, http.StatusMethodNotAllowed, "不支持的请求方法")
}

func clientIP(r *http.Request) string {
	if r == nil {
		return ""
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err == nil {
		return host
	}
	if r.RemoteAddr == "" {
		return "unknown"
	}
	return r.RemoteAddr
}

func secureEqual(a, b string) bool {
	if a == "" || b == "" {
		return false
	}
	left := sha256.Sum256([]byte(a))
	right := sha256.Sum256([]byte(b))
	return subtle.ConstantTimeCompare(left[:], right[:]) == 1
}

func randomToken() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(buf), nil
}

func validOrigin(r *http.Request) bool {
	source := strings.TrimSpace(r.Header.Get("Origin"))
	if source == "" {
		referer := strings.TrimSpace(r.Header.Get("Referer"))
		if referer == "" {
			return false
		}
		parsed, err := url.Parse(referer)
		if err != nil || parsed.Host == "" {
			return false
		}
		source = parsed.Scheme + "://" + parsed.Host
	}
	if source == "null" {
		return false
	}
	parsed, err := url.Parse(source)
	if err != nil || parsed.Host == "" || (parsed.Scheme != "http" && parsed.Scheme != "https") {
		return false
	}
	return strings.EqualFold(parsed.Host, r.Host)
}

func (s *Server) cookieSecure(r *http.Request) bool {
	if r.TLS != nil {
		return true
	}
	return strings.EqualFold(strings.TrimSpace(r.Header.Get("X-Forwarded-Proto")), "https")
}

func (s *Server) setSessionCookie(w http.ResponseWriter, r *http.Request, value string, maxAge int) {
	http.SetCookie(w, &http.Cookie{
		Name:     sessionCookieName,
		Value:    value,
		Path:     "/",
		HttpOnly: true,
		SameSite: http.SameSiteStrictMode,
		Secure:   s.cookieSecure(r),
		MaxAge:   maxAge,
	})
}

func (s *Server) currentSession(r *http.Request) *session {
	cookie, err := r.Cookie(sessionCookieName)
	if err != nil || cookie.Value == "" {
		return nil
	}
	return s.sessions.Get(cookie.Value)
}

func decodeJSONBody(w http.ResponseWriter, r *http.Request, dst any, maxBytes int64) error {
	if r.Body == nil {
		return errors.New("请求体不能为空")
	}
	limited := http.MaxBytesReader(w, r.Body, maxBytes)
	data, err := io.ReadAll(limited)
	if err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			return errors.New("请求体过大")
		}
		return errors.New("读取请求失败")
	}
	trimmed := bytes.TrimSpace(data)
	if len(trimmed) == 0 {
		return errors.New("请求体不能为空")
	}
	decoder := json.NewDecoder(bytes.NewReader(trimmed))
	if err := decoder.Decode(dst); err != nil {
		return errors.New("请求 JSON 格式无效")
	}
	var extra any
	if err := decoder.Decode(&extra); err != io.EOF {
		return errors.New("请求 JSON 格式无效")
	}
	return nil
}

func decodeOptionalJSON(w http.ResponseWriter, r *http.Request, dst any, maxBytes int64) error {
	if r.Body == nil {
		return nil
	}
	limited := http.MaxBytesReader(w, r.Body, maxBytes)
	data, err := io.ReadAll(limited)
	if err != nil {
		return errors.New("读取请求失败")
	}
	trimmed := bytes.TrimSpace(data)
	if len(trimmed) == 0 {
		return nil
	}
	if err := json.Unmarshal(trimmed, dst); err != nil {
		return errors.New("请求 JSON 格式无效")
	}
	return nil
}

func (s *Server) handleStatic(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		methodNotAllowed(w)
		return
	}
	clean := path.Clean(r.URL.Path)
	var name, contentType string
	switch clean {
	case "/", "/index.html":
		name, contentType = "static/index.html", "text/html; charset=utf-8"
	case "/static/app.js":
		name, contentType = "static/app.js", "application/javascript; charset=utf-8"
	case "/static/style.css":
		name, contentType = "static/style.css", "text/css; charset=utf-8"
	default:
		http.NotFound(w, r)
		return
	}
	data, err := fs.ReadFile(staticFiles, name)
	if err != nil {
		http.Error(w, "页面文件缺失", http.StatusInternalServerError)
		return
	}
	if contentType == "" {
		contentType = mime.TypeByExtension(path.Ext(clean))
	}
	w.Header().Set("Content-Type", contentType)
	w.WriteHeader(http.StatusOK)
	if r.Method != http.MethodHead {
		_, _ = w.Write(data)
	}
}

func (s *Server) handleAPI(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path == "/api/login" {
		if r.Method != http.MethodPost {
			methodNotAllowed(w)
			return
		}
		s.handleLogin(w, r)
		return
	}
	sess := s.currentSession(r)
	if sess == nil {
		apiError(w, http.StatusUnauthorized, "未登录或会话已过期")
		return
	}
	if r.Method == http.MethodPost {
		if !validOrigin(r) {
			apiError(w, http.StatusForbidden, "Origin/Referer 校验失败")
			return
		}
		if !secureEqual(r.Header.Get("X-CSRF-Token"), sess.CSRF) {
			apiError(w, http.StatusForbidden, "CSRF 校验失败")
			return
		}
	}
	if r.URL.Path == "/api/logout" {
		if r.Method != http.MethodPost {
			methodNotAllowed(w)
			return
		}
		s.handleLogout(w, r, sess)
		return
	}
	if r.URL.Path == "/api/session" {
		if r.Method != http.MethodGet {
			methodNotAllowed(w)
			return
		}
		apiOK(w, map[string]any{"authenticated": true, "csrfToken": sess.CSRF, "expiresAt": sess.Expires.UTC().Format(time.RFC3339)})
		return
	}
	if r.Method == http.MethodGet {
		if s.handleAPIGet(w, r) {
			return
		}
	} else if r.Method == http.MethodPost {
		if s.handleAPIPost(w, r) {
			return
		}
	} else {
		methodNotAllowed(w)
		return
	}
	apiError(w, http.StatusNotFound, "接口不存在")
}

func (s *Server) handleLogin(w http.ResponseWriter, r *http.Request) {
	if !validOrigin(r) {
		apiError(w, http.StatusForbidden, "Origin/Referer 校验失败")
		return
	}
	ip := clientIP(r)
	if blocked, retryAfter := s.limiter.Blocked(ip); blocked {
		w.Header().Set("Retry-After", strconvItoa(int(retryAfter.Seconds())+1))
		apiError(w, http.StatusTooManyRequests, "登录尝试过于频繁，请稍后再试")
		return
	}
	var body struct {
		Password string `json:"password"`
	}
	if err := decodeJSONBody(w, r, &body, 8<<10); err != nil {
		apiError(w, http.StatusBadRequest, err.Error())
		return
	}
	provided := sha256.Sum256([]byte(body.Password))
	if body.Password == "" || subtle.ConstantTimeCompare(provided[:], s.passwordHash[:]) != 1 {
		s.limiter.Fail(ip)
		s.record(r, "login", "web", "failed", "口令错误")
		apiError(w, http.StatusUnauthorized, "管理员口令错误")
		return
	}
	s.limiter.Success(ip)
	sess, err := s.sessions.Create()
	if err != nil {
		apiError(w, http.StatusInternalServerError, "无法创建会话")
		return
	}
	s.setSessionCookie(w, r, sess.ID, int(s.sessions.TTL.Seconds()))
	s.record(r, "login", "web", "success", "管理员登录")
	apiOK(w, map[string]any{"authenticated": true, "csrfToken": sess.CSRF, "expiresAt": sess.Expires.UTC().Format(time.RFC3339)})
}

func (s *Server) handleLogout(w http.ResponseWriter, r *http.Request, sess *session) {
	s.sessions.Delete(sess.ID)
	s.setSessionCookie(w, r, "", -1)
	s.record(r, "logout", "web", "success", "管理员退出")
	apiOK(w, map[string]any{"authenticated": false})
}

func strconvItoa(value int) string {
	if value <= 0 {
		return "0"
	}
	var buf [20]byte
	i := len(buf)
	for value > 0 {
		i--
		buf[i] = byte('0' + value%10)
		value /= 10
	}
	return string(buf[i:])
}

// sessionStore stores short-lived in-memory sessions with CSRF tokens.
type session struct {
	ID      string
	CSRF    string
	Expires time.Time
}

type sessionStore struct {
	mu    sync.Mutex
	items map[string]*session
	TTL   time.Duration
	now   func() time.Time
}

func newSessionStore(ttl time.Duration) *sessionStore {
	return &sessionStore{items: make(map[string]*session), TTL: ttl, now: time.Now}
}

func (s *sessionStore) Create() (*session, error) {
	id, err := randomToken()
	if err != nil {
		return nil, err
	}
	csrf, err := randomToken()
	if err != nil {
		return nil, err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	for key, item := range s.items {
		if !now.Before(item.Expires) {
			delete(s.items, key)
		}
	}
	if len(s.items) >= 64 {
		var oldestKey string
		var oldest time.Time
		for key, item := range s.items {
			if oldestKey == "" || item.Expires.Before(oldest) {
				oldestKey, oldest = key, item.Expires
			}
		}
		delete(s.items, oldestKey)
	}
	sess := &session{ID: id, CSRF: csrf, Expires: now.Add(s.TTL)}
	s.items[id] = sess
	return sess, nil
}

func (s *sessionStore) Get(id string) *session {
	if id == "" {
		return nil
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	item, ok := s.items[id]
	if !ok {
		return nil
	}
	if !s.now().Before(item.Expires) {
		delete(s.items, id)
		return nil
	}
	return item
}

func (s *sessionStore) Delete(id string) {
	s.mu.Lock()
	delete(s.items, id)
	s.mu.Unlock()
}

// loginLimiter throttles failed logins per source IP.
type loginLimiter struct {
	mu     sync.Mutex
	items  map[string]*loginAttempt
	max    int
	window time.Duration
	now    func() time.Time
}

type loginAttempt struct {
	failures     int
	windowStart  time.Time
	blockedUntil time.Time
}

func newLoginLimiter(max int, window time.Duration) *loginLimiter {
	return &loginLimiter{items: make(map[string]*loginAttempt), max: max, window: window, now: time.Now}
}

func (l *loginLimiter) Blocked(ip string) (bool, time.Duration) {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := l.now()
	entry := l.items[ip]
	if entry == nil {
		return false, 0
	}
	if !entry.blockedUntil.IsZero() {
		if now.Before(entry.blockedUntil) {
			return true, entry.blockedUntil.Sub(now)
		}
		delete(l.items, ip)
		return false, 0
	}
	if now.Sub(entry.windowStart) > l.window {
		delete(l.items, ip)
	}
	return false, 0
}

func (l *loginLimiter) Fail(ip string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := l.now()
	entry := l.items[ip]
	if entry == nil {
		entry = &loginAttempt{}
		l.items[ip] = entry
	}
	if now.Sub(entry.windowStart) > l.window {
		entry.failures = 0
		entry.windowStart = now
	}
	if entry.windowStart.IsZero() {
		entry.windowStart = now
	}
	entry.failures++
	if entry.failures >= l.max {
		entry.blockedUntil = now.Add(l.window)
	}
	// Bound memory from many distinct source addresses.
	if len(l.items) > 4096 {
		for key, item := range l.items {
			if key == ip {
				continue
			}
			if !item.blockedUntil.IsZero() && now.After(item.windowStart.Add(l.window*2)) || now.Sub(item.windowStart) > l.window {
				delete(l.items, key)
			}
		}
	}
}

func (l *loginLimiter) Success(ip string) {
	l.mu.Lock()
	delete(l.items, ip)
	l.mu.Unlock()
}

// ActivityEntry is a browser-safe audit record for the web console.
type ActivityEntry struct {
	Time   string `json:"time"`
	Action string `json:"action"`
	Target string `json:"target"`
	Result string `json:"result"`
	Detail string `json:"detail"`
	IP     string `json:"ip"`
}

type activityLog struct {
	mu    sync.Mutex
	items []ActivityEntry
	max   int
	now   func() time.Time
}

func newActivityLog(max int) *activityLog {
	return &activityLog{max: max, now: time.Now}
}

func cleanText(value string, limit int) string {
	value = strings.Map(func(r rune) rune {
		if r == '\n' || r == '' || r == '	' || r == 0 {
			return ' '
		}
		if r < 0x20 || r == 0x7f {
			return -1
		}
		return r
	}, value)
	value = strings.TrimSpace(value)
	if limit > 0 && len(value) > limit {
		value = value[:limit]
	}
	return value
}

func (a *activityLog) Add(entry ActivityEntry) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if len(a.items) >= a.max {
		copy(a.items, a.items[1:])
		a.items = a.items[:len(a.items)-1]
	}
	a.items = append(a.items, entry)
}

func (a *activityLog) List(limit int) []ActivityEntry {
	a.mu.Lock()
	defer a.mu.Unlock()
	if limit <= 0 || limit > len(a.items) {
		limit = len(a.items)
	}
	out := make([]ActivityEntry, 0, limit)
	for i := len(a.items) - 1; i >= len(a.items)-limit; i-- {
		out = append(out, a.items[i])
	}
	return out
}

func (s *Server) record(r *http.Request, action, target, result, detail string) {
	if s.activity == nil {
		return
	}
	s.activity.Add(ActivityEntry{
		Time:   time.Now().UTC().Format(time.RFC3339),
		Action: cleanText(sanitizeSensitiveText(action), 64),
		Target: cleanText(sanitizeSensitiveText(target), 160),
		Result: cleanText(result, 32),
		Detail: cleanText(sanitizeSensitiveText(detail), 200),
		IP:     cleanText(clientIP(r), 64),
	})
}

// context helpers used by lifecycle and handlers.
func requestContext(r *http.Request) context.Context {
	if r == nil {
		return context.Background()
	}
	return r.Context()
}
