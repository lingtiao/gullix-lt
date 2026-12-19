package JettyNat

import (
	"context"
	"errors"
	"os"
	"sort"
	"strings"
	"sync"
	"time"

	"core/logger"
)

const (
	accountAutoConnectCooldown = 45 * time.Second
	accountAutoConnectTimeout  = 45 * time.Second
	accountAutoConnectFlagPath = "./config/auto-connect-same-account"
)

// accountAutoConnector launches background connections to same-account devices
// advertised by the account service. It lives in the core so sign-in / headless
// cores keep reconnecting even when no GUI is running.
type accountAutoConnector struct {
	mu             sync.Mutex
	inFlight       map[string]struct{}
	cooldown       map[string]time.Time
	now            func() time.Time
	retryAfter     time.Duration
	attemptTimeout time.Duration
	enabled        func() bool
	peers          func() map[string]string
	isOnline       func(string) bool
	isExcluded     func(string) bool
	connect        func(context.Context, string) error
	onDone         func(string, error)
}

func (c *accountAutoConnector) clock() time.Time {
	if c.now != nil {
		return c.now()
	}
	return time.Now()
}

func (c *accountAutoConnector) retryDelay() time.Duration {
	if c.retryAfter > 0 {
		return c.retryAfter
	}
	return accountAutoConnectCooldown
}

func (c *accountAutoConnector) timeout() time.Duration {
	if c.attemptTimeout > 0 {
		return c.attemptTimeout
	}
	return accountAutoConnectTimeout
}

// trigger starts at most one connection attempt per eligible account peer and
// returns the number of attempts launched.
func (c *accountAutoConnector) trigger(parent context.Context) int {
	if c == nil || parent == nil || parent.Err() != nil {
		return 0
	}
	if c.enabled != nil && !c.enabled() {
		return 0
	}
	if c.peers == nil || c.connect == nil {
		return 0
	}
	peers := c.peers()
	if len(peers) == 0 {
		return 0
	}
	now := c.clock()
	c.mu.Lock()
	if c.inFlight == nil {
		c.inFlight = make(map[string]struct{})
	}
	if c.cooldown == nil {
		c.cooldown = make(map[string]time.Time)
	}
	keys := make([]string, 0, len(peers))
	seen := make(map[string]struct{}, len(peers))
	for raw := range peers {
		key := strings.ToLower(strings.TrimSpace(raw))
		if !isAutoConnPubKey(key) {
			continue
		}
		if _, dup := seen[key]; dup {
			continue
		}
		seen[key] = struct{}{}
		if c.isExcluded != nil && c.isExcluded(key) {
			continue
		}
		if c.isOnline != nil && c.isOnline(key) {
			continue
		}
		if _, busy := c.inFlight[key]; busy {
			continue
		}
		if next, ok := c.cooldown[key]; ok && now.Before(next) {
			continue
		}
		c.inFlight[key] = struct{}{}
		keys = append(keys, key)
	}
	c.mu.Unlock()
	if len(keys) == 0 {
		return 0
	}
	sort.Strings(keys)
	for _, key := range keys {
		go c.attempt(parent, key)
	}
	return len(keys)
}

func (c *accountAutoConnector) attempt(parent context.Context, key string) {
	ctx, cancel := context.WithTimeout(parent, c.timeout())
	err := c.connect(ctx, key)
	cancel()
	c.mu.Lock()
	delete(c.inFlight, key)
	if err != nil && !errors.Is(err, ErrNoLighthouse) {
		c.cooldown[key] = c.clock().Add(c.retryDelay())
	} else {
		// A peer is not at fault when the core has no discovery lighthouse
		// connected yet. The connection-established trigger retries promptly
		// instead of hiding the peer behind the full retry cooldown.
		delete(c.cooldown, key)
	}
	c.mu.Unlock()
	if err != nil {
		logger.Sugar.Warnf("同账号设备自动连接 %s 失败: %v", key, err)
	} else {
		logger.Sugar.Infof("同账号设备已自动连接: %s", key)
	}
	if c.onDone != nil {
		c.onDone(key, err)
	}
}

// accountAutoConnectEnabledAt reads the core-side flag mirrored by the client.
// Missing, unreadable or unknown content keeps auto-connect enabled.
func accountAutoConnectEnabledAt(path string) bool {
	if strings.TrimSpace(path) == "" {
		return true
	}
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

func accountAutoConnectEnabled() bool {
	return accountAutoConnectEnabledAt(accountAutoConnectFlagPath)
}

func (m *NatInfoManager) attachAccountAutoConnect(cfg *AppConfig) {
	if m == nil {
		return
	}
	if cfg != nil {
		cfg.mu.Lock()
		cfg.accountPeersUpdated = m.triggerAccountAutoConnect
		cfg.mu.Unlock()
	}
	m.triggerAccountAutoConnect()
}

func (m *NatInfoManager) triggerAccountAutoConnect() {
	if m == nil {
		return
	}
	ctx := m.Ctx
	if ctx == nil || ctx.Err() != nil {
		return
	}
	if m.GetConfig() == nil {
		return
	}
	m.accountAutoConnectRunner().trigger(ctx)
}

// triggerAccountAutoConnectOnConnect retries deferred same-account peers once
// a discovery lighthouse becomes available. Startup account-peers refresh can
// complete before the lighthouse handshake; without this trigger, a transient
// no-lighthouse failure would wait for the next 30s peer refresh (and the
// connector cooldown) before retrying.
func (m *NatInfoManager) triggerAccountAutoConnectOnConnect(key string) {
	if m == nil || m.GetConfig() == nil || !m.GetConfig().IsDiscoveryPeer(key) {
		return
	}
	m.triggerAccountAutoConnect()
}

func (m *NatInfoManager) accountAutoConnectRunner() *accountAutoConnector {
	m.accountAutoConnectOnce.Do(func() {
		m.accountAutoConnect = &accountAutoConnector{
			inFlight:       make(map[string]struct{}),
			cooldown:       make(map[string]time.Time),
			now:            time.Now,
			retryAfter:     accountAutoConnectCooldown,
			attemptTimeout: accountAutoConnectTimeout,
			enabled:        accountAutoConnectEnabled,
			peers:          m.accountPeerSnapshot,
			isOnline:       m.accountPeerOnline,
			isExcluded:     m.excludedFromAccountAutoConnect,
			connect:        m.connectAccountPeer,
		}
	})
	return m.accountAutoConnect
}

func (m *NatInfoManager) accountPeerSnapshot() map[string]string {
	cfg := m.GetConfig()
	if cfg == nil {
		return nil
	}
	cfg.mu.RLock()
	defer cfg.mu.RUnlock()
	if len(cfg.accountPeers) == 0 || !time.Now().Before(cfg.accountPeersUntil) {
		return nil
	}
	peers := make(map[string]string, len(cfg.accountPeers))
	for key, name := range cfg.accountPeers {
		peers[key] = name
	}
	return peers
}

func (m *NatInfoManager) excludedFromAccountAutoConnect(key string) bool {
	cfg := m.GetConfig()
	if cfg == nil {
		return true
	}
	cfg.mu.RLock()
	self := strings.ToLower(strings.TrimSpace(cfg.Key.PublicKey))
	cfg.mu.RUnlock()
	if key == "" || key == self {
		return true
	}
	if cfg.PeerBlocked(key) {
		return true
	}
	if cfg.IsDiscoveryPeer(key) || cfg.isManagedRelayPeer(key) ||
		cfg.isCommunityLighthouse(key) {
		return true
	}
	return cfg.federationPeer(key)
}

func (m *NatInfoManager) accountPeerOnline(key string) bool {
	if info, ok := m.GetByName(key); ok && strings.EqualFold(info.GetPubKey(), key) {
		return m.currentOnlinePeer(info)
	}
	if info, ok := m.GetInfoByPubKey(key); ok {
		return m.currentOnlinePeer(info)
	}
	return false
}

func (m *NatInfoManager) connectAccountPeer(ctx context.Context, key string) error {
	return m.Connect(ctx, key)
}
