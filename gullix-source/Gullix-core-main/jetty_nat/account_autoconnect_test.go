package JettyNat

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"core/relaypolicy"
)

func accountTestKey(ch byte) string {
	return strings.Repeat(string(ch), 64)
}

func TestAccountAutoConnectorSkipsSelfOnlineLighthouseAndForeignPeers(t *testing.T) {
	self := accountTestKey('1')
	online := accountTestKey('2')
	lighthouse := accountTestKey('3')
	peerA := accountTestKey('a')
	peerB := accountTestKey('b')
	done := make(chan string, 8)
	connector := &accountAutoConnector{
		now:     time.Now,
		enabled: func() bool { return true },
		peers: func() map[string]string {
			return map[string]string{
				self:       "self",
				online:     "online",
				lighthouse: "lighthouse",
				peerA:      "laptop",
				peerB:      "desktop",
				"bad-key":  "invalid",
			}
		},
		isOnline: func(key string) bool { return key == online },
		isExcluded: func(key string) bool {
			return key == self || key == lighthouse
		},
		connect: func(context.Context, string) error { return nil },
		onDone:  func(key string, err error) { done <- key },
	}
	if got := connector.trigger(t.Context()); got != 2 {
		t.Fatalf("expected 2 eligible same-account peers, got %d", got)
	}
	connected := map[string]bool{}
	for len(connected) < 2 {
		select {
		case key := <-done:
			connected[key] = true
		case <-time.After(2 * time.Second):
			t.Fatal("timed out waiting for auto-connect attempts")
		}
	}
	if !connected[peerA] || !connected[peerB] {
		t.Fatalf("unexpected auto-connect targets: %v", connected)
	}
}

func TestAccountAutoConnectExclusionsUseConfig(t *testing.T) {
	self := accountTestKey('1')
	lighthouse := accountTestKey('2')
	managed := accountTestKey('3')
	community := accountTestKey('4')
	blocked := accountTestKey('5')
	peer := accountTestKey('a')
	cfg := &AppConfig{
		Key: KeyConfig{PublicKey: self},
		Whitelist: map[string]string{
			lighthouse: "@lighthouse: relay",
			managed:    relaypolicy.ManagedRelayLabel + "relay",
			community:  relaypolicy.CommunityRelayLabel + "relay",
		},
		peerBlocks: map[string]peerBlock{
			blocked: {Label: "blocked", Until: time.Now().Add(time.Hour)},
		},
	}
	m := &NatInfoManager{Config: cfg}
	for _, key := range []string{self, lighthouse, managed, community, blocked} {
		if !m.excludedFromAccountAutoConnect(key) {
			t.Fatalf("expected %s to be excluded from auto-connect", key)
		}
	}
	if m.excludedFromAccountAutoConnect(peer) {
		t.Fatal("ordinary same-account peer must be eligible")
	}
}

func TestAccountAutoConnectorCooldownAndRetry(t *testing.T) {
	peer := accountTestKey('a')
	var mu sync.Mutex
	now := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)
	connects := 0
	online := false
	allowSuccess := false
	done := make(chan error, 4)
	connector := &accountAutoConnector{
		now: func() time.Time {
			mu.Lock()
			defer mu.Unlock()
			return now
		},
		retryAfter:     45 * time.Second,
		attemptTimeout: time.Second,
		enabled:        func() bool { return true },
		peers: func() map[string]string {
			return map[string]string{peer: "laptop"}
		},
		isOnline: func(string) bool {
			mu.Lock()
			defer mu.Unlock()
			return online
		},
		connect: func(context.Context, string) error {
			mu.Lock()
			defer mu.Unlock()
			connects++
			if !allowSuccess {
				return errors.New("offline")
			}
			online = true
			return nil
		},
		onDone: func(_ string, err error) { done <- err },
	}
	advance := func(d time.Duration) {
		mu.Lock()
		now = now.Add(d)
		mu.Unlock()
	}

	if got := connector.trigger(t.Context()); got != 1 {
		t.Fatalf("expected first attempt, got %d", got)
	}
	if err := <-done; err == nil {
		t.Fatal("expected first attempt to fail")
	}
	if got := connector.trigger(t.Context()); got != 0 {
		t.Fatalf("immediate retry must be suppressed, got %d", got)
	}
	advance(44 * time.Second)
	if got := connector.trigger(t.Context()); got != 0 {
		t.Fatalf("retry before 45s must be suppressed, got %d", got)
	}
	advance(time.Second)
	mu.Lock()
	allowSuccess = true
	mu.Unlock()
	if got := connector.trigger(t.Context()); got != 1 {
		t.Fatalf("retry after 45s should be attempted, got %d", got)
	}
	if err := <-done; err != nil {
		t.Fatalf("expected retry to succeed: %v", err)
	}
	if got := connector.trigger(t.Context()); got != 0 {
		t.Fatalf("online peer must be skipped, got %d", got)
	}
	mu.Lock()
	online = false
	mu.Unlock()
	if got := connector.trigger(t.Context()); got != 1 {
		t.Fatalf("success should clear cooldown so a later disconnect reconnects, got %d", got)
	}
	<-done
	mu.Lock()
	defer mu.Unlock()
	if connects != 3 {
		t.Fatalf("expected 3 connection attempts, got %d", connects)
	}
}

func TestAccountAutoConnectorDeduplicatesInFlightAttempts(t *testing.T) {
	peerA := accountTestKey('a')
	peerB := accountTestKey('b')
	started := make(chan string, 4)
	release := make(chan struct{})
	done := make(chan string, 4)
	connector := &accountAutoConnector{
		now:            time.Now,
		attemptTimeout: 5 * time.Second,
		enabled:        func() bool { return true },
		peers: func() map[string]string {
			return map[string]string{peerA: "a", peerB: "b"}
		},
		connect: func(ctx context.Context, key string) error {
			started <- key
			select {
			case <-release:
				return nil
			case <-ctx.Done():
				return ctx.Err()
			}
		},
		onDone: func(key string, _ error) { done <- key },
	}
	if got := connector.trigger(t.Context()); got != 2 {
		t.Fatalf("expected 2 attempts, got %d", got)
	}
	for i := 0; i < 2; i++ {
		select {
		case <-started:
		case <-time.After(2 * time.Second):
			t.Fatal("attempt did not start")
		}
	}
	if got := connector.trigger(t.Context()); got != 0 {
		t.Fatalf("in-flight attempts must not be duplicated, got %d", got)
	}
	close(release)
	for i := 0; i < 2; i++ {
		select {
		case <-done:
		case <-time.After(2 * time.Second):
			t.Fatal("attempt did not finish")
		}
	}
}

func TestAccountAutoConnectorRespectsDisabledSetting(t *testing.T) {
	peer := accountTestKey('a')
	enabled := false
	done := make(chan struct{}, 1)
	connector := &accountAutoConnector{
		now:            time.Now,
		attemptTimeout: time.Second,
		enabled:        func() bool { return enabled },
		peers: func() map[string]string {
			return map[string]string{peer: "laptop"}
		},
		connect: func(context.Context, string) error { return nil },
		onDone:  func(string, error) { done <- struct{}{} },
	}
	if got := connector.trigger(t.Context()); got != 0 {
		t.Fatalf("disabled setting must not launch attempts, got %d", got)
	}
	enabled = true
	if got := connector.trigger(t.Context()); got != 1 {
		t.Fatalf("enabled setting should launch one attempt, got %d", got)
	}
	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatal("attempt did not finish")
	}
}

func TestAccountAutoConnectFlagFileDefaultsEnabled(t *testing.T) {
	path := filepath.Join(t.TempDir(), "auto-connect-same-account")
	if !accountAutoConnectEnabledAt(path) {
		t.Fatal("missing flag file must default to enabled")
	}
	write := func(value string) bool {
		t.Helper()
		if err := os.WriteFile(path, []byte(value), 0600); err != nil {
			t.Fatal(err)
		}
		return accountAutoConnectEnabledAt(path)
	}
	for _, value := range []string{"0", "0\n", " false \r\n", "off", "disabled"} {
		if write(value) {
			t.Fatalf("flag %q should disable auto-connect", value)
		}
	}
	for _, value := range []string{"1", "true", "on", "enabled", "unknown"} {
		if !write(value) {
			t.Fatalf("flag %q should keep auto-connect enabled", value)
		}
	}
}

func TestAccountPeerSnapshotHonoursTTL(t *testing.T) {
	peer := accountTestKey('a')
	cfg := &AppConfig{
		Key:               KeyConfig{PublicKey: accountTestKey('1')},
		accountPeers:      map[string]string{peer: "laptop"},
		accountPeersUntil: time.Now().Add(time.Minute),
	}
	m := &NatInfoManager{Config: cfg}
	snapshot := m.accountPeerSnapshot()
	if len(snapshot) != 1 || snapshot[peer] != "laptop" {
		t.Fatalf("unexpected snapshot: %v", snapshot)
	}
	snapshot[peer] = "mutated"
	if cfg.accountPeers[peer] != "laptop" {
		t.Fatal("snapshot must not alias the config map")
	}
	cfg.accountPeersUntil = time.Now().Add(-time.Second)
	if got := m.accountPeerSnapshot(); len(got) != 0 {
		t.Fatalf("expired account peers must not be used, got %v", got)
	}
}

func TestAccountPeerRefreshTriggersAutoConnectCallback(t *testing.T) {
	peer := accountTestKey('a')
	triggered := make(chan struct{}, 1)
	cfg := &AppConfig{
		accountPeerSync: accountPeerSync{
			ctx: t.Context(),
			lookup: func(context.Context) (map[string]string, error) {
				return map[string]string{peer: "Laptop"}, nil
			},
		},
		accountPeersUpdated: func() { triggered <- struct{}{} },
	}
	cfg.refreshAccountPeerList(t.Context(), peer)
	select {
	case <-triggered:
	case <-time.After(2 * time.Second):
		t.Fatal("account peer refresh did not trigger auto-connect callback")
	}
}
func TestAccountAutoConnectorRetriesAfterNoLighthouse(t *testing.T) {
	peer := accountTestKey('a')
	var mu sync.Mutex
	attempts := 0
	online := false
	done := make(chan error, 2)
	connector := &accountAutoConnector{
		now:            time.Now,
		retryAfter:     45 * time.Second,
		attemptTimeout: time.Second,
		enabled:        func() bool { return true },
		peers:          func() map[string]string { return map[string]string{peer: "laptop"} },
		isOnline: func(string) bool {
			mu.Lock()
			defer mu.Unlock()
			return online
		},
		connect: func(context.Context, string) error {
			mu.Lock()
			attempts++
			current := attempts
			mu.Unlock()
			if current == 1 {
				return fmt.Errorf("公钥连接与自动中继均失败: %w", errors.Join(
					fmt.Errorf("%w：%w，无法查找目标设备", ErrPeerNetwork, ErrNoLighthouse),
					errors.New("自动中继：没有同时直连本机和目标的可用中继"),
				))
			}
			mu.Lock()
			online = true
			mu.Unlock()
			return nil
		},
		onDone: func(_ string, err error) { done <- err },
	}
	if got := connector.trigger(t.Context()); got != 1 {
		t.Fatalf("expected first attempt, got %d", got)
	}
	if err := <-done; err == nil || !errors.Is(err, ErrNoLighthouse) {
		t.Fatalf("expected transient no-lighthouse failure, got %v", err)
	}
	// The lighthouse connection trigger must be able to retry immediately;
	// startup ordering must not hide the peer behind the 45s cooldown.
	if got := connector.trigger(t.Context()); got != 1 {
		t.Fatalf("transient lighthouse absence must not apply cooldown, got %d attempts", got)
	}
	if err := <-done; err != nil {
		t.Fatalf("retry after lighthouse became available failed: %v", err)
	}
	mu.Lock()
	defer mu.Unlock()
	if attempts != 2 || !online {
		t.Fatalf("expected two attempts and online peer, got attempts=%d online=%v", attempts, online)
	}
}

func TestDiscoveryConnectionTriggersAccountAutoConnect(t *testing.T) {
	peer := accountTestKey('a')
	lighthouse := accountTestKey('b')
	cfg := &AppConfig{
		Key:               KeyConfig{PublicKey: accountTestKey('1')},
		Whitelist:         map[string]string{lighthouse: "@lighthouse: test"},
		accountPeers:      map[string]string{peer: "laptop"},
		accountPeersUntil: time.Now().Add(time.Minute),
	}
	m := &NatInfoManager{Config: cfg, Ctx: t.Context()}
	m.accountAutoConnectOnce.Do(func() {})
	done := make(chan struct{}, 1)
	m.accountAutoConnect = &accountAutoConnector{
		now:        time.Now,
		enabled:    func() bool { return true },
		peers:      m.accountPeerSnapshot,
		isExcluded: m.excludedFromAccountAutoConnect,
		connect:    func(context.Context, string) error { done <- struct{}{}; return nil },
	}
	m.triggerAccountAutoConnectOnConnect(peer)
	select {
	case <-done:
		t.Fatal("ordinary peer connection must not trigger account auto-connect")
	case <-time.After(80 * time.Millisecond):
	}
	m.triggerAccountAutoConnectOnConnect(lighthouse)
	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatal("discovery connection did not trigger account auto-connect")
	}
}
