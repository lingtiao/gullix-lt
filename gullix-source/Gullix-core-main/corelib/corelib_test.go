package corelib

import (
	"encoding/json"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"core/auth"
	JettyNat "core/jetty_nat"
)

func freeTCP(t *testing.T) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	addr := listener.Addr().String()
	listener.Close()
	return addr
}

func freeUDPPort(t *testing.T) string {
	t.Helper()
	conn, err := net.ListenPacket("udp4", "0.0.0.0:0")
	if err != nil {
		t.Fatal(err)
	}
	port := conn.LocalAddr().(*net.UDPAddr).Port
	conn.Close()
	return strconv.Itoa(port)
}

func writeCoreConfig(t *testing.T, dir, grpcAddr, listenPort string) (pub, priv, pass string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Join(dir, "config"), 0o700); err != nil {
		t.Fatal(err)
	}
	var err error
	pub, priv, err = auth.GenerateKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	pass, err = auth.GeneratePassKey()
	if err != nil {
		t.Fatal(err)
	}
	text := fmt.Sprintf(`[KeyConfig]
PublicKey = %s
PrivateKey = %s
PassKey = %s
[CommonConfig]
DaemonAddr = 127.0.0.1:6700
CoreGRPCAddr = %s
listenPort = %s
name = ios-test-node
WhiteListMode = false
[LighthouseConfig]
AutoConnect = false
[ForwardConfig]
On = false
ForwardPath = ./config/forward
[TunConfig]
On = false
AutoForward = false
IPPool = 192.168.90.0/24
Gateway = 192.168.90.1
CopyNetWork = false
`, pub, priv, pass, grpcAddr, listenPort)
	if err := os.WriteFile(filepath.Join(dir, "config", "core.ini"), []byte(text), 0o600); err != nil {
		t.Fatal(err)
	}
	return pub, priv, pass
}

func TestRuntimeStartStopRestart(t *testing.T) {
	dir := t.TempDir()
	t.Chdir(dir)
	grpcAddr := freeTCP(t)
	listenPort := freeUDPPort(t)
	_, priv, pass := writeCoreConfig(t, dir, grpcAddr, listenPort)

	runtime := New(Options{DataDir: dir, InitIfMissing: true, DebugLog: false})
	if err := runtime.Start(); err != nil {
		t.Fatal(err)
	}
	status := runtime.Status()
	if !status.Running || status.Starting || status.Revision != Revision {
		t.Fatalf("unexpected running status: %+v", status)
	}
	if status.DataDir != dir || status.GRPCAddr != grpcAddr || status.ListenPort != listenPort {
		t.Fatalf("status paths mismatch: %+v", status)
	}
	if status.CoreVersion == "" {
		t.Fatal("missing core version")
	}
	if status.DeviceName != "ios-test-node" {
		t.Fatalf("device name = %q", status.DeviceName)
	}
	encoded, err := json.Marshal(status)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(encoded), pass) || strings.Contains(string(encoded), priv) {
		t.Fatal("status leaked private key or passkey")
	}
	conn, err := net.DialTimeout("tcp", grpcAddr, time.Second)
	if err != nil {
		t.Fatalf("gRPC listener not reachable after Start: %v", err)
	}
	conn.Close()

	runtime.Stop()
	if runtime.Status().Running {
		t.Fatal("runtime still running after Stop")
	}
	select {
	case <-runtime.Done():
	default:
		t.Fatal("Done was not closed after Stop")
	}
	tcpListener, err := net.Listen("tcp", grpcAddr)
	if err != nil {
		t.Fatalf("gRPC port still held after Stop: %v", err)
	}
	tcpListener.Close()
	udpConn, err := net.ListenPacket("udp4", "0.0.0.0:"+listenPort)
	if err != nil {
		t.Fatalf("UDP port still held after Stop: %v", err)
	}
	udpConn.Close()

	// A second Start in the same process must work (the iOS extension may stop
	// and start the embedded core while the VPN session stays alive).
	if err := runtime.Start(); err != nil {
		t.Fatalf("restart failed: %v", err)
	}
	if err := runtime.Start(); err != nil {
		t.Fatalf("idempotent Start failed: %v", err)
	}
	runtime.Stop()
	runtime.Stop()
}

func TestRuntimeStartFailureExposesStatusError(t *testing.T) {
	dir := t.TempDir()
	t.Chdir(dir)
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	writeCoreConfig(t, dir, listener.Addr().String(), freeUDPPort(t))

	runtime := New(Options{DataDir: dir})
	if err := runtime.Start(); err == nil {
		runtime.Stop()
		t.Fatal("Start succeeded with an occupied gRPC port")
	}
	status := runtime.Status()
	if status.Running || status.Starting || status.Error == "" {
		t.Fatalf("unexpected failed status: %+v", status)
	}
	select {
	case <-runtime.Done():
	default:
		t.Fatal("Done was not closed after failed Start")
	}
	runtime.Stop()
}

func TestEnsureIdentityCreatesOnceAndNeverOverwrites(t *testing.T) {
	dir := t.TempDir()
	created, err := ensureIdentity(dir, "iPhone")
	if err != nil {
		t.Fatal(err)
	}
	if !created {
		t.Fatal("expected a new identity")
	}
	configPath := filepath.Join(dir, "config", "core.ini")
	before, err := os.ReadFile(configPath)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(before), `name = "iPhone"`) {
		t.Fatal("created config does not contain the requested device name")
	}
	t.Chdir(dir)
	cfg, err := JettyNat.LoadConfig(JettyNat.ConfigPath)
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Tun.On {
		t.Fatal("default TUN should stay off in the persisted config")
	}

	created, err = ensureIdentity(dir, "replacement")
	if err != nil {
		t.Fatal(err)
	}
	if created {
		t.Fatal("existing identity was recreated")
	}
	after, err := os.ReadFile(configPath)
	if err != nil {
		t.Fatal(err)
	}
	if string(before) != string(after) {
		t.Fatal("existing config was rewritten")
	}

	badDir := t.TempDir()
	if created, err := ensureIdentity(badDir, "bad|name"); err == nil || created {
		t.Fatalf("invalid name accepted: created=%t err=%v", created, err)
	}
	if _, err := os.Stat(filepath.Join(badDir, "config", "core.ini")); !os.IsNotExist(err) {
		t.Fatal("invalid name created a config file")
	}
}
