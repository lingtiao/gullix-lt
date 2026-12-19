package web

import (
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
)

// Config holds the runtime configuration for the local Gullix web console.
// Password is read from an environment variable or a private file and is
// immediately hashed by NewServer; it is never logged or returned to clients.
type Config struct {
	DataDir       string
	Listen        string
	AllowRemote   bool
	Password      string
	PasswordFile  string
	CoreBinary    string
	InitBinary    string
	CoreAddr      string
	AutoStartCore bool
	BootService   BootService
}

// FileConfig is the optional JSON configuration at <data-dir>/config/gullix-web.json.
type FileConfig struct {
	Listen          string `json:"listen"`
	AllowRemote     bool   `json:"allow_remote"`
	PasswordFile    string `json:"password_file"`
	CoreBin         string `json:"core_bin"`
	InitBin         string `json:"init_bin"`
	CoreAddr        string `json:"core_addr"`
	NoCoreAutostart bool   `json:"no_core_autostart"`
}

// ResolveDataDir resolves an explicit data directory, an environment override,
// the current working directory when it already contains an identity, or the
// standard per-user Linux data directory.
func ResolveDataDir(explicit string) (string, error) {
	if explicit == "" {
		explicit = os.Getenv("GULLIX_DATA_DIR")
	}
	if explicit != "" {
		abs, err := filepath.Abs(explicit)
		if err != nil {
			return "", errors.New("无法解析数据目录路径")
		}
		return abs, nil
	}
	if _, err := os.Stat(filepath.Join("config", "core.ini")); err == nil {
		return os.Getwd()
	}
	if runtime.GOOS == "linux" {
		if dir := os.Getenv("XDG_DATA_HOME"); filepath.IsAbs(dir) {
			return filepath.Join(dir, "gullix"), nil
		}
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return "", errors.New("无法确定用户主目录；请使用 --data-dir 指定数据目录")
	}
	return filepath.Join(home, ".local", "share", "gullix"), nil
}

// LoadFileConfig reads the optional web configuration. Relative paths inside
// the file are resolved against the data directory.
func LoadFileConfig(dataDir, path string) (FileConfig, error) {
	if path == "" {
		path = filepath.Join(dataDir, "config", "gullix-web.json")
	}
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return FileConfig{}, nil
		}
		return FileConfig{}, fmt.Errorf("无法读取配置文件 %s", path)
	}
	var cfg FileConfig
	decoder := json.NewDecoder(strings.NewReader(string(data)))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&cfg); err != nil {
		return FileConfig{}, fmt.Errorf("配置文件格式无效: %w", err)
	}
	cfg.PasswordFile = resolveRelativePath(dataDir, cfg.PasswordFile)
	cfg.CoreBin = resolveRelativePath(dataDir, cfg.CoreBin)
	cfg.InitBin = resolveRelativePath(dataDir, cfg.InitBin)
	return cfg, nil
}

func resolveRelativePath(base, value string) string {
	if value == "" || filepath.IsAbs(value) {
		return value
	}
	return filepath.Join(base, value)
}

// ValidateListenAddress enforces loopback-only binding unless remote access
// was explicitly enabled. It returns whether the listener is non-loopback.
func ValidateListenAddress(listen string, allowRemote bool) (nonLoopback bool, err error) {
	host, portText, err := net.SplitHostPort(strings.TrimSpace(listen))
	if err != nil {
		return false, errors.New("监听地址无效，应为 host:port（例如 127.0.0.1:8787）")
	}
	port, err := strconv.Atoi(portText)
	if err != nil || port < 1 || port > 65535 {
		return false, errors.New("监听端口必须是 1–65535 的数字")
	}
	if host == "" {
		nonLoopback = true
	} else if strings.EqualFold(host, "localhost") {
		nonLoopback = false
	} else if ip := net.ParseIP(host); ip != nil {
		nonLoopback = !ip.IsLoopback()
	} else {
		nonLoopback = true
	}
	if nonLoopback && !allowRemote {
		return true, errors.New("默认仅允许监听本机回环地址；如确需远程访问，请显式传入 --allow-remote 并启用 HTTPS 反向代理与防火墙限制")
	}
	return nonLoopback, nil
}

// LoadAdminPassword reads the administrator password from GULLIX_WEB_PASSWORD
// or a private file. Missing configuration is a fatal startup error and the
// error text never contains the password value.
func LoadAdminPassword(envValue, filePath string) (password, source string, err error) {
	if envValue != "" {
		return envValue, "env", nil
	}
	if filePath == "" {
		return "", "", errors.New("未配置管理员口令：请设置环境变量 GULLIX_WEB_PASSWORD，或创建口令文件")
	}
	info, statErr := os.Stat(filePath)
	if statErr != nil {
		if errors.Is(statErr, os.ErrNotExist) {
			return "", "", fmt.Errorf("未配置管理员口令：请设置环境变量 GULLIX_WEB_PASSWORD，或创建口令文件 %s（例如：openssl rand -hex 32 > %s && chmod 600 %s）", filePath, filePath, filePath)
		}
		return "", "", fmt.Errorf("无法读取管理员口令文件 %s", filePath)
	}
	if info.IsDir() {
		return "", "", fmt.Errorf("管理员口令路径 %s 是目录", filePath)
	}
	if info.Size() > 64<<10 {
		return "", "", fmt.Errorf("管理员口令文件 %s 过大", filePath)
	}
	data, readErr := os.ReadFile(filePath)
	if readErr != nil {
		return "", "", fmt.Errorf("无法读取管理员口令文件 %s", filePath)
	}
	password = strings.TrimSpace(string(data))
	if password == "" {
		return "", "", fmt.Errorf("管理员口令文件 %s 为空", filePath)
	}
	return password, "file", nil
}

// ResolveExecutable resolves an explicit binary path, a sibling of the web
// binary, or a PATH lookup, in that order.
func ResolveExecutable(name, explicit string) string { return resolveExecutable(name, explicit) }

func resolveExecutable(name, explicit string) string {
	if explicit != "" {
		if abs, err := filepath.Abs(explicit); err == nil {
			return abs
		}
		return explicit
	}
	if self, err := os.Executable(); err == nil {
		if resolved, err := filepath.EvalSymlinks(self); err == nil {
			self = resolved
		}
		candidate := filepath.Join(filepath.Dir(self), name)
		if info, err := os.Stat(candidate); err == nil && info.Mode().IsRegular() {
			return candidate
		}
	}
	if found, err := exec.LookPath(name); err == nil {
		return found
	}
	return ""
}
