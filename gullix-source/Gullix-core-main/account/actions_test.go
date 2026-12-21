package account

import (
	"context"
	"errors"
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
