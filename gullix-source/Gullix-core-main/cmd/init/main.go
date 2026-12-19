package main

import (
	"context"
	"core/account"
	"core/desktopinit"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
	"time"
)

func main() {
	dir := flag.String("dir", "", "application data directory")
	name := flag.String("name", "我的电脑", "device name")
	action := flag.String("account", "", "activate (key on stdin), check, peers, unbind, or friend/share/trust actions (JSON on stdin)")
	flag.Parse()
	deviceActions := map[string]string{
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
	if *dir == "" {
		fmt.Fprintln(os.Stderr, "--dir is required")
		os.Exit(2)
	}
	var result any
	var err error
	if *action != "" {
		var client *account.Client
		client, err = account.DefaultClient()
		if err == nil {
			switch *action {
			case "activate":
				var data []byte
				data, err = io.ReadAll(io.LimitReader(os.Stdin, 1024))
				if err == nil {
					result, err = client.Activate(context.Background(), *dir, strings.TrimSpace(string(data)))
				}
			case "check":
				result, err = client.Check(context.Background(), *dir)
			case "peers":
				ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
				result, err = client.Peers(ctx, *dir)
				cancel()
			case "unbind":
				ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
				result, err = client.Unbind(ctx, *dir)
				cancel()
			default:
				if path, ok := deviceActions[*action]; ok {
					var payload map[string]any
					raw, readErr := io.ReadAll(io.LimitReader(os.Stdin, 64<<10))
					if readErr != nil {
						err = readErr
					} else {
						if strings.TrimSpace(string(raw)) != "" {
							if unmarshalErr := json.Unmarshal(raw, &payload); unmarshalErr != nil {
								err = fmt.Errorf("设备请求 JSON 无效: %w", unmarshalErr)
							}
						}
						if err == nil {
							if payload == nil {
								payload = map[string]any{}
							}
							var out json.RawMessage
							ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
							err = client.DeviceRequest(ctx, *dir, path, payload, &out)
							cancel()
							result = out
						}
					}
				} else {
					err = fmt.Errorf("unknown account action")
				}
			}
		}
	} else {
		result, err = desktopinit.Create(*dir, *name)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		if *action == "peers" && account.DeviceAuthorizationRejected(err) {
			os.Exit(3)
		}
		os.Exit(1)
	}
	if err = json.NewEncoder(os.Stdout).Encode(result); err != nil {
		os.Exit(1)
	}
}
