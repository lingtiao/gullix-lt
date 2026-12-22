//go:build windows

package tun

import (
	"context"
	"core/logger"
	"fmt"
	"net"
	"os/exec"
	"time"

	wgtun "golang.zx2c4.com/wireguard/tun"
)

type winTunDevice struct {
	dev  wgtun.Device
	name string
}

func (d *winTunDevice) Read(p []byte) (int, error) {
	bufs := [][]byte{p}
	sizes := make([]int, 1)
	_, err := d.dev.Read(bufs, sizes, 0)
	if err != nil {
		return 0, err
	}
	return sizes[0], nil
}

func (d *winTunDevice) Write(p []byte) (int, error) {
	bufs := [][]byte{p}
	_, err := d.dev.Write(bufs, 0)
	if err != nil {
		return 0, err
	}
	return len(p), nil
}

func (d *winTunDevice) Close() error {
	return d.dev.Close()
}

func (d *winTunDevice) Name() string { return d.name }

// OpenTun Windows 版本 (基于 wireguard-go)
func OpenTun(ctx context.Context, name string, virtualIP string, cidr string) (Device, error) {
	// 1. 创建 TUN 设备
	// wireguard-go 的 CreateTUN 在 Windows 上会使用 Wintun 驱动
	dev, err := wgtun.CreateTUN(name, 1400)
	if err != nil {
		return nil, fmt.Errorf("创建 TUN 设备失败: %w", err)
	}

	// 2. 获取系统分配的实际接口名
	// 这一点很重要，因为 Windows 可能会对名称做处理
	realName, err := dev.Name()
	if err != nil {
		dev.Close()
		return nil, fmt.Errorf("获取 TUN 设备名称失败: %w", err)
	}

	// 3. 配置 IP 地址和掩码
	mask, err := maskFromCIDR(cidr)
	if err != nil {
		dev.Close()
		return nil, fmt.Errorf("解析 CIDR 失败: %w", err)
	}

	cmd := exec.Command("netsh", "interface", "ipv4", "set", "address",
		"name="+realName, "source=static", "addr="+virtualIP, "mask="+mask, "gateway=none")
	if out, err := cmd.CombinedOutput(); err != nil {
		dev.Close()
		return nil, fmt.Errorf("配置 IP 失败: %w, 输出: %s", err, string(out))
	}

	// 4. 等待接口就绪 (使用 net.Interfaces 更可靠)
	if err := waitForInterface(realName, 5*time.Second); err != nil {
		dev.Close()
		return nil, fmt.Errorf("等待网卡就绪超时: %w", err)
	}

	// 5. 添加路由
	if err := addRoute(cidr, realName); err != nil {
		dev.Close()
		return nil, fmt.Errorf("添加路由失败: %w", err)
	}

	// 6. 组装 Device 对象
	tunDev := &winTunDevice{
		dev:  dev,
		name: realName,
	}

	// 6.5 Windows 防火墙：放行 Gullix TUN 对端到本机入站直连
	// 失败不阻断 TUN 创建，由状态诊断上报。
	if err := EnsureTunDirectRulesFor("iface:" + realName); err != nil {
		logger.Sugar.Warnf("TUN 直连防火墙规则应用失败 [%s]: %v", realName, err)
	}

	// 7. 优雅关闭
	go func() {
		<-ctx.Done()
		_ = dev.Close()
		logger.Sugar.Infof("正在关闭并销毁 TUN 设备 [%s]...", realName)
		removeRoute(cidr, realName)
		ReleaseTunDirectRulesFor("iface:" + realName)
		tunDev.Close()
	}()

	return tunDev, nil
}

// waitForInterface 轮询检查网卡是否已就绪 (使用 net.Interfaces 更可靠)
func waitForInterface(name string, timeout time.Duration) error {
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		ifaces, err := net.Interfaces()
		if err == nil {
			for _, i := range ifaces {
				if i.Name == name {
					return nil
				}
			}
		}
		time.Sleep(200 * time.Millisecond)
	}
	return fmt.Errorf("等待网卡 %s 就绪超时", name)
}

// addRoute 和 removeRoute 保持不变
func addRoute(cidr, ifName string) error {
	if cidr == "" || ifName == "" {
		return fmt.Errorf("cidr 和设备名不能为空")
	}
	cmd := exec.Command("netsh", "interface", "ipv4", "add", "route",
		cidr, ifName, "0.0.0.0", "metric=1")
	out, err := cmd.CombinedOutput()
	if err != nil {
		return fmt.Errorf("添加路由失败: %w, 输出: %s", err, string(out))
	}
	return nil
}

func removeRoute(cidr, ifName string) {
	exec.Command("netsh", "interface", "ipv4", "delete", "route",
		cidr, ifName).Run()
}

func maskFromCIDR(cidr string) (string, error) {
	_, ipNet, err := net.ParseCIDR(cidr)
	if err != nil {
		return "", err
	}
	mask := ipNet.Mask
	if len(mask) != 4 {
		return "", fmt.Errorf("只支持 IPv4")
	}
	return fmt.Sprintf("%d.%d.%d.%d", mask[0], mask[1], mask[2], mask[3]), nil
}
