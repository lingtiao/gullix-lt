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
	"context"
	"crypto/ed25519"
	"crypto/tls"
	"encoding/hex"
	"errors"
	"net"
	"slices"
	"time"

	"core/logger"
	"core/relaypolicy"

	"github.com/quic-go/quic-go"
)

func (m *NatInfoManager) init() error {
	m.Ctx, m.Cancel = context.WithCancel(context.Background())
	tlsConf, err := GenTLSConfig()
	if err != nil {
		return err
	}
	if m.Config.Lighthouse.CommunityAddress != "" {
		privateKey, err := hex.DecodeString(m.Config.Key.PrivateKey)
		if err != nil || len(privateKey) != ed25519.PrivateKeySize {
			return errors.New("自建灯塔身份无效")
		}
		probe, err := relaypolicy.LighthouseProbeTLS(privateKey)
		if err != nil {
			return err
		}
		tlsConf.GetConfigForClient = func(hello *tls.ClientHelloInfo) (*tls.Config, error) {
			if slices.Equal(hello.SupportedProtos, probe.NextProtos) {
				return probe, nil
			}
			return nil, nil
		}
	}
	m.registry, err = newLighthouseRegistry(m.Config)
	if err != nil {
		return err
	}
	if m.Config.Lighthouse.ManagedRelay || m.Config.Lighthouse.CommunityRelay {
		m.relayController = newManagedRelayController(m.registry)
	}
	var management *lighthouseManagement
	if m.Config.Lighthouse.CommunityRelay {
		policy := initialLighthousePolicy(m.Config.Lighthouse.RelayOwnerKeys)
		if m.Config.Lighthouse.ManagementURL != "" {
			management, err = newLighthouseManagement(m.Config, policy)
			if err != nil {
				return err
			}
			policy = management.applied.LighthousePolicy
		}
		m.relayController.setLocalPolicy(policy)
	}
	m.Config.TlsConfig = tlsConf
	m.Config.QuicConfig = GetQUICConfig()
	cfg := m.GetConfig()
	listenPort := cfg.Common.ListenPort

	name := cfg.Common.Name
	if name == "null" || name == "" {
		return errors.New("用户名称为空！")
	}

	UDPAddr, err := net.ResolveUDPAddr("udp", ":"+listenPort)
	if err != nil {
		return err
	}
	pc, err := m.GetUDPConn(UDPAddr)
	if err != nil {
		return err
	}

	monitorConn := &TrafficMonitorConn{PacketConn: pc}
	transport := &quic.Transport{
		Conn: monitorConn,
	}

	m.QUICTransport = transport
	listener, err := transport.Listen(cfg.TlsConfig, cfg.QuicConfig)
	if err != nil {
		return err
	}
	go HandleQuicListener(m.Ctx, listener)

	if cfg.Forward.On && !cfg.Lighthouse.Serve {
		rules, err := loadForwardRules(cfg.Forward.ForwardPath)
		if err != nil {
			return err
		}
		m.mu.Lock()
		m.ForwardServer = rules
		m.mu.Unlock()
		logger.Sugar.Infof("核心启动: 恢复了 %d 条转发规则", len(rules))
	}

	// 速度监控协程 (保持不变)
	go func() {
		ticker := time.NewTicker(1 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-m.Ctx.Done():
				m.CloseAllForwards()
				m.CloseAllConnection()
				if m.routes != nil {
					m.routes.Shutdown()
				}
				return
			case <-ticker.C:
				rx, tx := monitorConn.GetAndReset()
				m.CurrentSpeed.CurrentRxSpeed = rx
				m.CurrentSpeed.CurrentTxSpeed = tx
				CurrentSpeedCh.Publish(m.CurrentSpeed)
			}
		}
	}()

	if !cfg.Lighthouse.Serve {
		m.startNetworkDiagnostics(cfg.Network)
	} else {
		m.startFederation()
		if management != nil {
			go management.run(m.Ctx, m.relayController)
		}
	}
	if cfg.Lighthouse.AutoConnect {
		go func() {
			targets := append([]string{cfg.Lighthouse.Addr}, LoadAutoConnKeys(autoConnPath)...)
			autoConnectTargets(m.Ctx, targets, m.DirectConnect, m.ToPubKeyConnect)
		}()
	}

	return nil
}

// GetUDPConn 开启一个UDPConn
func (m *NatInfoManager) GetUDPConn(addr *net.UDPAddr) (*net.UDPConn, error) {
	pc, err := net.ListenUDP("udp", addr)
	if err != nil {
		return nil, err
	}
	go func() {
		select {
		case <-m.Ctx.Done():
			pc.Close()
		}
	}()
	return pc, nil
}

// FlushConfig 刷新内存中的config
func (m *NatInfoManager) FlushConfig() error {
	appCfg, err := LoadConfig(ConfigPath)
	if err != nil {
		logger.Sugar.Error("加载配置文件失败:", err)
		return err
	}
	m.mu.Lock()
	m.Config = appCfg
	m.mu.Unlock()
	m.attachAccountAutoConnect(appCfg)
	if m.routes != nil {
		if settings, err := LoadRouteSettings(GatewaySettingsPath); err == nil {
			m.routes.applySettings(settings)
		} else {
			logger.Sugar.Errorf("重新加载网关路由配置失败: %v", err)
		}
	}

	ConfigReLoadCh.Publish(appCfg)
	return nil
}

func (m *NatInfoManager) GetConfig() *AppConfig {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.Config
}
