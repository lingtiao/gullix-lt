package corelib

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestReadControlInfoNeverReturnsPrivateMaterial(t *testing.T) {
	dir := t.TempDir()
	if err := os.MkdirAll(filepath.Join(dir, "config"), 0700); err != nil {
		t.Fatal(err)
	}
	publicKey := strings.Repeat("a", 64)
	privateKey := strings.Repeat("b", 128)
	passKey := "test-pass-key-only"
	config := `[KeyConfig]
PublicKey = ` + publicKey + `
PrivateKey = ` + privateKey + `
PassKey = ` + passKey + `
[CommonConfig]
CoreGRPCAddr = 127.0.0.1:19000
listenPort = 15502
name = Test iPhone
[TunConfig]
On = true
`
	if err := os.WriteFile(filepath.Join(dir, "config", "core.ini"), []byte(config), 0600); err != nil {
		t.Fatal(err)
	}
	account := `{"token":"` + strings.Repeat("c", 64) + `","username":"tester","publicKey":"` + publicKey + `","name":"Test iPhone"}`
	if err := os.WriteFile(filepath.Join(dir, "config", "account.json"), []byte(account), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "config", "control-cert.pem"), []byte("CERT-PEM"), 0600); err != nil {
		t.Fatal(err)
	}
	info := ReadControlInfo(dir)
	if info["ok"] != true || info["initialized"] != true || info["activated"] != true {
		t.Fatalf("unexpected status: %#v", info)
	}
	if info["publicKey"] != publicKey || info["deviceName"] != "Test iPhone" ||
		info["grpcAddr"] != "127.0.0.1:19000" || info["listenPort"] != 15502 ||
		info["passKey"] != passKey || info["controlCertPEM"] != "CERT-PEM" ||
		info["accountName"] != "tester" || info["tunOn"] != true {
		t.Fatalf("unexpected control info: %#v", info)
	}
	for _, key := range []string{"privateKey", "token", "PrivateKey"} {
		if _, present := info[key]; present {
			t.Fatalf("sensitive field %q must not be returned", key)
		}
	}
}

func TestReadControlInfoMissingConfig(t *testing.T) {
	info := ReadControlInfo(t.TempDir())
	if info["ok"] != true || info["initialized"] != false {
		t.Fatalf("missing config should be a clean uninitialized state: %#v", info)
	}
	if info := ReadControlInfo(""); info["ok"] != false {
		t.Fatalf("empty data dir must fail: %#v", info)
	}
}
