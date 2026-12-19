package web

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSyncOpenWrtGatewayConf(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "gateway.conf")
	old := openWrtGatewayConfPath
	openWrtGatewayConfPath = path
	t.Cleanup(func() { openWrtGatewayConfPath = old })

	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.2.0/24"}); synced || warning != "" {
		t.Fatalf("missing gateway.conf should be a no-op: synced=%v warning=%q", synced, warning)
	}
	initial := "PREFIX='/opt/gullix'\nLAN_CIDR='192.168.2.0/24'\nWEB_ENABLED='1'\n"
	if err := os.WriteFile(path, []byte(initial), 0o644); err != nil {
		t.Fatal(err)
	}
	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.3.0/24"}); !synced || warning != "" {
		t.Fatalf("single LAN sync failed: synced=%v warning=%q", synced, warning)
	}
	data, _ := os.ReadFile(path)
	if !strings.Contains(string(data), "LAN_CIDR='192.168.3.0/24'") || !strings.Contains(string(data), "PREFIX='/opt/gullix'") {
		t.Fatalf("gateway.conf not updated cleanly: %s", data)
	}
	before := string(data)
	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.3.0/24", "192.168.4.0/24"}); synced || warning == "" {
		t.Fatalf("multiple LANs must not silently rewrite single-LAN gateway.conf: synced=%v warning=%q", synced, warning)
	}
	data, _ = os.ReadFile(path)
	if string(data) != before {
		t.Fatalf("multiple-LAN warning modified gateway.conf: %s", data)
	}
	if synced, warning := syncOpenWrtGatewayConf(nil); !synced || warning != "" {
		t.Fatalf("clearing LAN_CIDR failed: synced=%v warning=%q", synced, warning)
	}
	data, _ = os.ReadFile(path)
	if !strings.Contains(string(data), "LAN_CIDR=''") {
		t.Fatalf("LAN_CIDR was not cleared: %s", data)
	}
}
