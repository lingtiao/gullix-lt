package account

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

func TestRunActionRejectsInvalidInputsWithoutNetwork(t *testing.T) {
	dir := t.TempDir()

	if _, err := RunAction(context.Background(), dir, "activate", []byte(`{`)); err == nil {
		t.Fatal("expected malformed JSON to fail")
	}
	if _, err := RunAction(context.Background(), dir, "unknown", nil); err == nil {
		t.Fatal("expected unknown action to fail")
	}
	if _, err := RunAction(context.Background(), dir, "activate", []byte(`{"key":"bad"}`)); err == nil {
		t.Fatal("expected invalid activation key to fail")
	}
	// A missing account.json must be classified as an authorization state
	// without reaching the portal.
	_, err := RunAction(context.Background(), dir, "peers", nil)
	if err == nil {
		t.Fatal("expected missing account credential to fail")
	}
	if !DeviceAuthorizationRejected(err) {
		t.Fatalf("expected authorization rejection, got %v", err)
	}
	var credential deviceCredentialError
	if !errors.As(err, &credential) {
		t.Fatalf("expected device credential error, got %T", err)
	}
}

func TestClientForDirReadsAccountServiceURLFile(t *testing.T) {
	dir := t.TempDir()
	if err := os.MkdirAll(filepath.Join(dir, "config"), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "config", "account-service-url"), []byte("https://active.lt12138.top\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("GULLIX_PORTAL_URL", "")
	client, err := ClientForDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if client.base != "https://active.lt12138.top" {
		t.Fatalf("account client ignored config/account-service-url: %q", client.base)
	}
}
