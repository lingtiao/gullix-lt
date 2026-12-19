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
	syncPath := filepath.Join(dir, "gullix-gateway-sync")
	old := openWrtGatewayConfPath
	oldSync := openWrtGatewaySyncPath
	oldRunner := openWrtGatewaySyncRunner
	openWrtGatewayConfPath = path
	openWrtGatewaySyncPath = syncPath
	var runs []string
	openWrtGatewaySyncRunner = func(p string) error {
		runs = append(runs, p)
		return nil
	}
	t.Cleanup(func() {
		openWrtGatewayConfPath = old
		openWrtGatewaySyncPath = oldSync
		openWrtGatewaySyncRunner = oldRunner
	})

	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.2.0/24"}); synced || warning != "" {
		t.Fatalf("missing gateway.conf should be a no-op: synced=%v warning=%q", synced, warning)
	}
	initial := "PREFIX='/opt/gullix'\nLAN_CIDR='192.168.2.0/24'\nWEB_ENABLED='1'\n"
	if err := os.WriteFile(path, []byte(initial), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(syncPath, []byte("#!/bin/sh\nexit 0\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.3.0/24"}); !synced || warning != "" {
		t.Fatalf("single LAN sync failed: synced=%v warning=%q", synced, warning)
	}
	data, _ := os.ReadFile(path)
	if !strings.Contains(string(data), "LAN_CIDR='192.168.3.0/24'") || !strings.Contains(string(data), "LAN_CIDRS='192.168.3.0/24'") || !strings.Contains(string(data), "PREFIX='/opt/gullix'") {
		t.Fatalf("gateway.conf not updated cleanly: %s", data)
	}
	if len(runs) != 1 {
		t.Fatalf("sync helper was not invoked once: %v", runs)
	}
	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.3.0/24", "192.168.4.0/24"}); !synced || warning != "" {
		t.Fatalf("multiple LAN sync failed: synced=%v warning=%q", synced, warning)
	}
	data, _ = os.ReadFile(path)
	if !strings.Contains(string(data), "LAN_CIDRS='192.168.3.0/24 192.168.4.0/24'") || !strings.Contains(string(data), "LAN_CIDR='192.168.3.0/24'") {
		t.Fatalf("multiple-LAN gateway.conf not updated cleanly: %s", data)
	}
	if len(runs) != 2 {
		t.Fatalf("sync helper was not invoked for multiple LANs: %v", runs)
	}
	if synced, warning := syncOpenWrtGatewayConf(nil); !synced || warning != "" {
		t.Fatalf("clearing LAN_CIDR failed: synced=%v warning=%q", synced, warning)
	}
	data, _ = os.ReadFile(path)
	if !strings.Contains(string(data), "LAN_CIDR=''") || !strings.Contains(string(data), "LAN_CIDRS=''") {
		t.Fatalf("LAN CIDRs were not cleared: %s", data)
	}
	if err := os.Remove(syncPath); err != nil {
		t.Fatal(err)
	}
	if synced, warning := syncOpenWrtGatewayConf([]string{"192.168.3.0/24"}); synced || warning == "" {
		t.Fatalf("missing sync helper must warn: synced=%v warning=%q", synced, warning)
	}
}
