package account

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
)

// DeviceActions maps the mobile/desktop account actions to portal API paths.
var DeviceActions = map[string]string{
	"friend-request":  "/api/friend/request",
	"friend-requests": "/api/friend/requests",
	"friend-respond":  "/api/friend/respond",
	"friend-list":     "/api/friend/list",
	"friend-remove":   "/api/friend/remove",
	"friend-devices":  "/api/friend/devices",
	"share-create":    "/api/share/create",
	"share-list":      "/api/share/list",
	"share-revoke":    "/api/share/revoke",
	"share-join":      "/api/share/join",
	"trust-request":   "/api/trust/request",
	"trust-pending":   "/api/trust/pending",
	"trust-respond":   "/api/trust/respond",
	"trust-outgoing":  "/api/trust/outgoing",
	"trust-cancel":    "/api/trust/cancel",
}

// ActionRequest is the JSON input for RunAction. Key is used by activate and
// Payload carries the request map for friend/share/trust actions.
type ActionRequest struct {
	PortalURL string         `json:"portalUrl"`
	Key       string         `json:"key"`
	Payload   map[string]any `json:"payload"`
}

// ClientForDir resolves the account service URL for a data directory:
// an explicit override, then config/account-service-url, then DefaultClient.
// Embedded runtimes (notably the iOS extension) cannot rely on a launcher
// injecting GULLIX_PORTAL_URL, so core-side account refreshes must use this.
func ClientForDir(dir string) (*Client, error) {
	return clientForDir(dir, "")
}

func clientForDir(dir, override string) (*Client, error) {
	base := strings.TrimSpace(override)
	if base == "" {
		if data, err := os.ReadFile(filepath.Join(dir, "config", "account-service-url")); err == nil {
			base = strings.TrimSpace(string(data))
		}
	}
	if base != "" {
		return NewClient(base)
	}
	return DefaultClient()
}

// RunAction executes one account action for an embedded/mobile runtime. It is
// the library equivalent of the gullix-init --account path and never exits the
// process or writes to stdout.
func RunAction(ctx context.Context, dir, action string, rawInput []byte) (any, error) {
	var req ActionRequest
	if len(bytes.TrimSpace(rawInput)) > 0 {
		if err := json.Unmarshal(rawInput, &req); err != nil {
			return nil, errors.New("账号请求 JSON 无效")
		}
	}
	client, err := clientForDir(dir, req.PortalURL)
	if err != nil {
		return nil, err
	}
	switch action {
	case "activate":
		return client.Activate(ctx, dir, strings.TrimSpace(req.Key))
	case "check":
		return client.Check(ctx, dir)
	case "peers":
		return client.Peers(ctx, dir)
	case "unbind":
		return client.Unbind(ctx, dir)
	default:
		path, ok := DeviceActions[action]
		if !ok {
			return nil, errors.New("未知账号操作: " + action)
		}
		payload := req.Payload
		if payload == nil {
			payload = map[string]any{}
		}
		var out json.RawMessage
		if err := client.DeviceRequest(ctx, dir, path, payload, &out); err != nil {
			return nil, err
		}
		return out, nil
	}
}
