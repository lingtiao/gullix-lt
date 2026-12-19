//go:build linux && !android

package tun

import (
	"context"
	"core/logger"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"net"
	"os/exec"
	"strings"

	"github.com/songgao/water"
)

const linuxTunNameMax = 15

// linuxTunInterfaceName maps a logical device name to a valid Linux interface
// name (IFNAMSIZ is 16 bytes including the terminating NUL). Peer TUN names are
// built from a 64-character public key plus a suffix and therefore exceed the
// kernel limit; derive a stable gx-<12 hex> name from them so gateway firewall
// rules can match gx-* without relying on kernel-assigned tunN names.
func linuxTunInterfaceName(name string) string {
	if name == "" {
		return ""
	}
	if len(name) <= linuxTunNameMax {
		return name
	}
	if strings.HasPrefix(name, "gx-") {
		body := strings.TrimSuffix(strings.TrimPrefix(name, "gx-"), ".gullix")
		if len(body) >= 12 && isLowerHexString(body) {
			return "gx-" + body[:12]
		}
	}
	digest := sha256.Sum256([]byte(name))
	return "gx-" + hex.EncodeToString(digest[:6])
}

func isLowerHexString(s string) bool {
	if len(s) == 0 {
		return false
	}
	for _, ch := range s {
		if (ch < '0' || ch > '9') && (ch < 'a' || ch > 'f') {
			return false
		}
	}
	return true
}

type linuxTunDevice struct {
	ifce *water.Interface
	name string
}

func (d *linuxTunDevice) Read(p []byte) (int, error)  { return d.ifce.Read(p) }
func (d *linuxTunDevice) Write(p []byte) (int, error) { return d.ifce.Write(p) }
func (d *linuxTunDevice) Close() error                { return d.ifce.Close() }
func (d *linuxTunDevice) Name() string                { return d.name }

// OpenTun Linux 版本
func OpenTun(ctx context.Context, name string, virtualIP string, cidr string) (Device, error) {
	ifaceName := linuxTunInterfaceName(name)
	config := water.Config{
		DeviceType: water.TUN,
	}
	config.Name = ifaceName
	if ifaceName != "" {
		cleanupCmd := exec.Command("ip", "link", "del", ifaceName)
		_, _ = cleanupCmd.CombinedOutput() // 不存在也无所谓
	}

	ifce, err := water.New(config)
	if err != nil {
		return nil, fmt.Errorf("创建 TUN 设备失败: %w", err)
	}

	mask, err := ipMaskFromCIDR(cidr)
	if err != nil {
		ifce.Close()
		return nil, fmt.Errorf("解析 CIDR 失败: %w", err)
	}

	// 配置 IP 地址
	if err := runCmd("ip", "addr", "add", virtualIP+mask, "dev", ifce.Name()); err != nil {
		ifce.Close()
		return nil, fmt.Errorf("配置 IP 失败: %w", err)
	}

	// 启用网卡
	if err := runCmd("ip", "link", "set", "dev", ifce.Name(), "up"); err != nil {
		ifce.Close()
		return nil, fmt.Errorf("启用网卡失败: %w", err)
	}

	// 设置 MTU
	if err := runCmd("ip", "link", "set", "dev", ifce.Name(), "mtu", "1400"); err != nil {
		logger.Sugar.Warnf("设置 MTU 失败（可忽略）: %v", err)
	}

	// 添加路由：让目标网段走 TUN
	if err := addRoute(cidr, ifce.Name()); err != nil {
		ifce.Close()
		return nil, err
	}

	dev := &linuxTunDevice{
		ifce: ifce,
		name: ifce.Name(),
	}

	go func() {
		<-ctx.Done()
		_ = dev.Close()
		logger.Sugar.Infof("正在关闭并销毁 TUN 设备 [%s]...\n", ifce.Name())
		removeRoute(cidr, ifce.Name())
		ifce.Close()
	}()

	return dev, nil
}

func runCmd(name string, args ...string) error {
	cmd := exec.Command(name, args...)
	out, err := cmd.CombinedOutput()
	if err != nil {
		return fmt.Errorf("%s %v 失败: %w, 输出: %s", name, args, err, string(out))
	}
	return nil
}

// addRoute 添加路由，让目标网段流量进入 TUN 设备
func addRoute(cidr, ifName string) error {
	if cidr == "" || ifName == "" {
		return fmt.Errorf("cidr 和设备名不能为空")
	}

	// 先尝试删除（忽略结果，可能本来就不存在）
	delCmd := exec.Command("ip", "route", "del", cidr, "dev", ifName)
	_, _ = delCmd.CombinedOutput()

	// 再添加
	cmd := exec.Command("ip", "route", "add", cidr, "dev", ifName)
	out, err := cmd.CombinedOutput()
	if err != nil {
		// 容忍"已存在"（ip addr add 会自动生成同网段路由）
		if strings.Contains(string(out), "File exists") {
			logger.Sugar.Infof("路由 %s dev %s 已存在，跳过", cidr, ifName)
			return nil
		}
		return fmt.Errorf("添加路由 %s dev %s 失败: %w, 输出: %s",
			cidr, ifName, err, string(out))
	}
	logger.Sugar.Infof("已添加路由: %s dev %s", cidr, ifName)
	return nil
}

func ipMaskFromCIDR(cidr string) (string, error) {
	_, ipNet, err := net.ParseCIDR(cidr)
	if err != nil {
		return "", err
	}
	ones, bits := ipNet.Mask.Size()
	if bits == 0 {
		return "", fmt.Errorf("无效的 CIDR: %s", cidr)
	}
	return fmt.Sprintf("/%d", ones), nil
}

// removeRoute 清理路由
func removeRoute(cidr, ifName string) {
	if cidr == "" || ifName == "" {
		return
	}
	cmd := exec.Command("ip", "route", "del", cidr, "dev", ifName)
	out, err := cmd.CombinedOutput()
	if err != nil {
		msg := string(out)
		// 路由本来就不存在，或设备已被删，都视为成功
		if strings.Contains(msg, "No such process") ||
			strings.Contains(msg, "Cannot find device") {
			return
		}
		logger.Sugar.Warnf("删除路由 %s dev %s 失败（可忽略）: %v, 输出: %s",
			cidr, ifName, err, msg)
		return
	}
	logger.Sugar.Infof("已删除路由: %s dev %s", cidr, ifName)
}
