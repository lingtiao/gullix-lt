package corelib

import (
	"encoding/json"
	"os"
	"path/filepath"

	"gopkg.in/ini.v1"
)

// ReadControlInfo reads the secret-bearing control material from dataDir for
// the iOS extension/provider bridge. It never returns the private key or the
// account token. Callers must treat the returned passKey and client
// certificate as sensitive and only hand them to the containing app.
func ReadControlInfo(dataDir string) map[string]any {
	if dataDir == "" {
		return map[string]any{"ok": false, "error": "dataDir is empty"}
	}
	abs, err := filepath.Abs(dataDir)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}
	}
	result := map[string]any{
		"ok":               true,
		"dataDir":          abs,
		"initialized":      false,
		"publicKey":        "",
		"deviceName":       "",
		"grpcAddr":         "127.0.0.1:9000",
		"listenPort":       5502,
		"passKey":          "",
		"controlCertPEM":   "",
		"tunOn":            false,
		"accountPresent":   false,
		"accountName":      "",
		"activated":        false,
	}
	configPath := filepath.Join(abs, "config", "core.ini")
	if _, err := os.Stat(configPath); os.IsNotExist(err) {
		return result
	}
	if err != nil {
		result["ok"] = false
		result["error"] = err.Error()
		return result
	}
	cfg, err := ini.Load(configPath)
	if err != nil {
		result["ok"] = false
		result["error"] = "读取核心配置失败: " + err.Error()
		return result
	}
	keySection := cfg.Section("KeyConfig")
	common := cfg.Section("CommonConfig")
	tunSection := cfg.Section("TunConfig")
	publicKey := keySection.Key("PublicKey").String()
	passKey := keySection.Key("PassKey").String()
	grpcAddr := common.Key("CoreGRPCAddr").String()
	if grpcAddr == "" {
		grpcAddr = "127.0.0.1:9000"
	}
	listenPort := common.Key("listenPort").MustInt(5502)
	initialized := len(publicKey) == 64 && passKey != "" && len(keySection.Key("PrivateKey").String()) == 128
	result["initialized"] = initialized
	result["publicKey"] = publicKey
	result["deviceName"] = common.Key("name").String()
	result["grpcAddr"] = grpcAddr
	result["listenPort"] = listenPort
	result["passKey"] = passKey
	result["tunOn"] = tunSection.Key("On").MustBool(false)

	accountPath := filepath.Join(abs, "config", "account.json")
	if raw, err := os.ReadFile(accountPath); err == nil {
		result["accountPresent"] = true
		var account struct {
			Token     string `json:"token"`
			Username  string `json:"username"`
			PublicKey string `json:"publicKey"`
			Name      string `json:"name"`
		}
		if json.Unmarshal(raw, &account) == nil {
			result["accountName"] = account.Username
			result["activated"] = len(account.Token) == 64 && account.Username != "" &&
				(account.PublicKey == "" || account.PublicKey == publicKey)
		}
	}
	if cert, err := os.ReadFile(filepath.Join(abs, "config", "control-cert.pem")); err == nil {
		result["controlCertPEM"] = string(cert)
	}
	return result
}
