/*
   Copyright (C) 2026  X140J

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU Affero General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU Affero General Public License for more details.

   You should have received a copy of the GNU Affero General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

package JettyNat

import (
	"core/relaypolicy"
	"crypto/tls"
	"errors"
	"net/netip"
	"os"
	"sync"
	"time"

	"core/core_grpc"

	"github.com/quic-go/quic-go"
	"gopkg.in/ini.v1"
)

const (
	ConfigPath = "./config/core.ini"
)

// AppConfig 对应整个 ini 文件
type AppConfig struct {
	Network                     NetworkConfig             `ini:"NetworkConfig"`
	Key                         KeyConfig                 `ini:"KeyConfig"`
	Common                      CommonConfig              `ini:"CommonConfig"`
	Lighthouse                  LighthouseConfig          `ini:"LighthouseConfig"`
	Forward                     ForwardConfig             `ini:"ForwardConfig"`
	Tun                         TunConfig                 `ini:"TunConfig"`
	FirstTime                   bool                      `ini:"FirstTime"`
	Whitelist                   map[string]string         `ini:"-"`
	PeerPermissions             map[string]PeerPermission `ini:"-"`
	accountPeers                map[string]string
	accountPeersUntil           time.Time
	accountPeerSync             accountPeerSync
	accountPeersUpdated         func()
	federationRoster            map[string]relaypolicy.Site
	federationUntil             time.Time
	peerBlocks                  map[string]peerBlock
	peerBlocksFile              string
	forwardBlockedAddresses     []netip.Prefix
	forwardBlockedAddressesFile string
	TlsConfig                   *tls.Config  `ini:"-"`
	QuicConfig                  *quic.Config `ini:"-"`
	mu                          sync.RWMutex `ini:"-"`
}

type KeyConfig struct {
	PublicKey  string `ini:"PublicKey"`
	PrivateKey string `ini:"PrivateKey"`
	PassKey    string `ini:"PassKey"`
}

type TunConfig struct {
	On          bool   `ini:"On"`
	AutoForward bool   `ini:"AutoForward"`
	IPPool      string `ini:"IPPool"`
	Gateway     string `ini:"Gateway"`
	CopyNetWork bool   `ini:"CopyNetWork"`
}

type ThemeConfig struct {
	Name   string `ini:"name"`
	IsDark bool   `ini:"IsDark"`
}

type NetworkConfig struct {
	Disabled   bool   `ini:"Disabled"`
	Server     string `ini:"Server"`
	PreferIPv6 bool   `ini:"PreferIPv6"`
}

type LighthouseConfig struct {
	CommunityRelay    bool   `ini:"CommunityRelay"`
	CommunityAddress  string `ini:"CommunityAddress"`
	RelayOwnerKeys    string `ini:"RelayOwnerKeys"`
	ManagementURL     string `ini:"ManagementURL"`
	ManagementAddress string `ini:"ManagementAddress"`
	RegistryURL       string `ini:"RegistryURL"`
	RegistryTokenFile string `ini:"RegistryTokenFile"`
	ManagedRelay      bool   `ini:"ManagedRelay"`
	FederationAddr    string `ini:"FederationAddr"`
	FederationKey     string `ini:"FederationKey"`
	Serve             bool   `ini:"Serve"` // Discovery only: never expose forwarding or TUN services.
	AutoConnect       bool   `ini:"AutoConnect"`
	Addr              string `ini:"Addr"`
}

type CommonConfig struct {
	DaemonAddr    string `ini:"DaemonAddr"`
	CoreGRPCAddr  string `ini:"CoreGRPCAddr"`
	ListenPort    string `ini:"listenPort"`
	Name          string `ini:"name"`
	WhiteListMode bool   `ini:"WhiteListMode"`
}

type ForwardConfig struct {
	On          bool   `ini:"On"`
	ForwardPath string `ini:"ForwardPath"`
}

// LoadConfig 只读取、检查已有配置，不创建文件、目录或密钥。
func LoadConfig(filePath string) (*AppConfig, error) {
	defaultConfig := &AppConfig{
		Common: CommonConfig{
			DaemonAddr:   "127.0.0.1:6700",
			CoreGRPCAddr: "127.0.0.1:9000",
			ListenPort:   "5502", // 默认端口
			Name:         "null", // 默认名称
		},
		Lighthouse: LighthouseConfig{
			AutoConnect: true,
			Addr:        "scpu.top:5504",
		},
		Forward: ForwardConfig{
			On:          false,
			ForwardPath: "./config/forward",
		},
		Tun: TunConfig{
			On:          false,
			AutoForward: false,
			IPPool:      "192.168.90.0/24",
			Gateway:     "192.168.90.1",
		},
		FirstTime:       true,
		Whitelist:       make(map[string]string),
		PeerPermissions: make(map[string]PeerPermission),
	}

	data, err := os.ReadFile(filePath)
	if err != nil {
		code := "CONFIG_READ"
		if errors.Is(err, os.ErrNotExist) {
			code = "CONFIG_MISSING"
		}
		return nil, &ConfigError{Code: code, Path: filePath, Message: "配置文件不存在或无法读取；请先初始化或恢复配置", Cause: err}
	}
	cfg, err := ini.Load(data)
	if err != nil {
		// INI 库的错误可能携带原始行（含私钥），不可回传。
		return nil, &ConfigError{Code: "CONFIG_PARSE", Path: filePath, Message: "INI 解析失败，请检查节名和键值格式"}
	}
	if err := cfg.StrictMapTo(defaultConfig); err != nil {
		return nil, &ConfigError{Code: "CONFIG_PARSE", Path: filePath, Message: "配置解析失败，请检查布尔值和字段类型"}
	}
	if err := defaultConfig.Validate(); err != nil {
		var configErr *ConfigError
		if errors.As(err, &configErr) {
			configErr.Path = filePath
		}
		return nil, err
	}

	whitelist, err := LoadWhitelist(WhiteListPath)
	if err != nil {
		if !errors.Is(err, os.ErrNotExist) || defaultConfig.Common.WhiteListMode {
			return nil, &ConfigError{Code: "CONFIG_READ", Path: WhiteListPath, Field: "CommonConfig.WhiteListMode", Message: "白名单无法读取；开启白名单模式时必须提供独立白名单文件", Cause: err}
		}
		whitelist = make(map[string]string)
	}
	defaultConfig.Whitelist = whitelist
	permissions, err := LoadPeerPermissions(PeerPermissionsPath)
	if err != nil {
		return nil, &ConfigError{Code: "CONFIG_READ", Path: PeerPermissionsPath, Message: "对端权限配置无法读取", Cause: err}
	}
	defaultConfig.PeerPermissions = permissions
	if err := defaultConfig.loadPeerBlocks(filePath); err != nil {
		return nil, &ConfigError{Code: "CONFIG_READ", Path: defaultConfig.peerBlocksFile, Message: "设备黑名单无法读取", Cause: err}
	}
	if err := defaultConfig.loadForwardBlockedAddresses(filePath); err != nil {
		return nil, &ConfigError{Code: "CONFIG_READ", Path: defaultConfig.forwardBlockedAddressesFile, Message: "转发地址黑名单无法读取", Cause: err}
	}
	if defaultConfig.Forward.On {
		if _, err := loadForwardRules(defaultConfig.Forward.ForwardPath); err != nil {
			return nil, err
		}
	}

	return defaultConfig, nil
}

// LoadOrCreateConfig 保留旧调用方兼容性；不再创建配置。
// Deprecated: use LoadConfig.
func LoadOrCreateConfig(filePath string) (*AppConfig, error) {
	return LoadConfig(filePath)
}

// SaveConfig 将当前内存中的配置结构体重新写回 ini 文件
func (a *AppConfig) SaveConfig(filePath string) error {
	cfg := ini.Empty()

	if err := ini.ReflectFrom(cfg, a); err != nil {
		return err
	}

	if err := cfg.SaveTo(filePath); err != nil {
		return err
	}

	a.mu.RLock()
	whitelistCopy := make(map[string]string, len(a.Whitelist))
	for k, v := range a.Whitelist {
		whitelistCopy[k] = v
	}
	a.mu.RUnlock()

	return SaveWhitelist(WhiteListPath, whitelistCopy)
}

type AppConfigDTO struct {
	PublicKey     string            `json:"public_key"`
	PassKey       string            `json:"pass_key"`
	DaemonAddr    string            `json:"daemon_addr"`
	ListenPort    string            `json:"listen_port"`
	Name          string            `json:"my_name"`
	ForwardOn     bool              `json:"forward_on"`
	ForwardPath   string            `json:"forward_path"`
	TunOn         bool              `json:"tun_on"`
	AutoForward   bool              `json:"auto_forward"`
	IPPool        string            `json:"ip_pool"`
	Gateway       string            `json:"gateway"`
	CopyNetWork   bool              `json:"copy_net_work"`
	FirstTime     bool              `json:"first_time"`
	WhiteListMode bool              `json:"white_list_mode"`
	Whitelist     map[string]string `json:"whitelist"`
}

func (m *NatInfoManager) UpdateConfig(currentDTO AppConfigDTO) error {
	cfg := m.Config

	cfg.mu.Lock()
	// 同步 Common 部分 (注意 DTO 与 Config 的字段映射关系)
	cfg.Common.Name = currentDTO.Name
	cfg.Common.ListenPort = currentDTO.ListenPort
	cfg.Common.WhiteListMode = currentDTO.WhiteListMode

	// 同步 Key 部分
	cfg.Key.PassKey = currentDTO.PassKey

	// 同步 Forward 部分
	cfg.Forward.On = currentDTO.ForwardOn
	cfg.Forward.ForwardPath = currentDTO.ForwardPath

	// 同步 Tun 部分
	cfg.Tun.On = currentDTO.TunOn
	cfg.Tun.AutoForward = currentDTO.AutoForward
	cfg.Tun.IPPool = currentDTO.IPPool
	cfg.Tun.Gateway = currentDTO.Gateway
	cfg.Tun.CopyNetWork = currentDTO.CopyNetWork

	// 同步白名单 (DTO 内部已处理深拷贝)
	cfg.Whitelist = currentDTO.Whitelist
	cfg.mu.Unlock()

	return cfg.SaveConfig(ConfigPath)
}

func (a *AppConfig) DTO() *core_grpc.AppConfigDTO {
	a.mu.RLock()
	defer a.mu.RUnlock()

	var whitelistCopy map[string]string
	if a.Whitelist != nil {
		whitelistCopy = make(map[string]string, len(a.Whitelist))
		for k, v := range a.Whitelist {
			whitelistCopy[k] = v
		}
	}

	return &core_grpc.AppConfigDTO{
		// KeyConfig
		PublicKey: a.Key.PublicKey,
		PassKey:   a.Key.PassKey,

		// CommonConfig
		DaemonAddr:    a.Common.DaemonAddr,
		ListenPort:    a.Common.ListenPort,
		Name:          a.Common.Name,
		WhiteListMode: a.Common.WhiteListMode,

		// ForwardConfig
		ForwardOn:   a.Forward.On,
		ForwardPath: a.Forward.ForwardPath,

		// TunConfig
		TunOn:       a.Tun.On,
		AutoForward: a.Tun.AutoForward,
		IPPool:      a.Tun.IPPool,
		Gateway:     a.Tun.Gateway,
		CopyNetWork: a.Tun.CopyNetWork,

		FirstTime: a.FirstTime,
		Whitelist: whitelistCopy,
	}
}
