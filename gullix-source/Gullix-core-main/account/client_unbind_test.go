package account

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeUnbindFixture(t *testing.T) (dir, pub, token string) {
	t.Helper()
	pubKey, privKey, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	dir = t.TempDir()
	configDir := filepath.Join(dir, "config")
	if err := os.MkdirAll(configDir, 0700); err != nil {
		t.Fatal(err)
	}
	pub = hex.EncodeToString(pubKey)
	token = strings.Repeat("b", 64)
	iniText := fmt.Sprintf("[KeyConfig]\nPublicKey = %s\nPrivateKey = %s\nPassKey = test-pass\n[CommonConfig]\nname = TestNode\n",
		pub, hex.EncodeToString(privKey))
	if err := os.WriteFile(filepath.Join(configDir, "core.ini"), []byte(iniText), 0600); err != nil {
		t.Fatal(err)
	}
	credential, err := json.Marshal(map[string]string{
		"token": token, "publicKey": pub, "username": "self-test",
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(configDir, "account.json"), credential, 0600); err != nil {
		t.Fatal(err)
	}
	return dir, pub, token
}

func TestUnbindDeletesLocalCredentialAfterServerSuccess(t *testing.T) {
	dir, pub, token := writeUnbindFixture(t)
	unbindCalls := 0
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var body map[string]string
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			http.Error(w, "bad request", http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		switch r.URL.Path {
		case "/api/device/challenge":
			if body["token"] != token || body["publicKey"] != pub {
				http.Error(w, "unauthorized", http.StatusUnauthorized)
				return
			}
			_ = json.NewEncoder(w).Encode(map[string]string{
				"challengeId": "c1", "challenge": "challenge-value",
			})
		case "/api/device/unbind":
			unbindCalls++
			if body["token"] != token || body["publicKey"] != pub ||
				body["challengeId"] != "c1" || len(body["signature"]) != 128 {
				http.Error(w, "bad proof", http.StatusBadRequest)
				return
			}
			_ = json.NewEncoder(w).Encode(map[string]any{"success": true, "status": "unbound"})
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()
	client, err := NewClient(server.URL)
	if err != nil {
		t.Fatal(err)
	}
	result, err := client.Unbind(context.Background(), dir)
	if err != nil {
		t.Fatal(err)
	}
	if !result.Success || result.Status != "unbound" || unbindCalls != 1 {
		t.Fatalf("unexpected unbind result: %+v calls=%d", result, unbindCalls)
	}
	if _, err := os.Stat(filepath.Join(dir, "config", "account.json")); !os.IsNotExist(err) {
		t.Fatalf("account.json should be removed after unbind: %v", err)
	}
}

func TestUnbindKeepsLocalCredentialOnServerOrNetworkFailure(t *testing.T) {
	dir, _, _ := writeUnbindFixture(t)
	credentialPath := filepath.Join(dir, "config", "account.json")
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		if r.URL.Path == "/api/device/challenge" {
			_ = json.NewEncoder(w).Encode(map[string]string{
				"challengeId": "c1", "challenge": "challenge-value",
			})
			return
		}
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = w.Write([]byte(`{"error":"设备激活凭据无效，请重新导入激活 Key"}`))
	}))
	client, err := NewClient(server.URL)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := client.Unbind(context.Background(), dir); err == nil {
		t.Fatal("expected server rejection error")
	}
	if _, err := os.Stat(credentialPath); err != nil {
		t.Fatalf("account.json must remain after server failure: %v", err)
	}
	server.Close()
	if _, err := client.Unbind(context.Background(), dir); err == nil {
		t.Fatal("expected network error")
	}
	if _, err := os.Stat(credentialPath); err != nil {
		t.Fatalf("account.json must remain after network failure: %v", err)
	}
}
