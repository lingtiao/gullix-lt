package tun

import (
	"fmt"
	"net"
)

// ListInterfaceNetworks returns IPv4 networks configured on local interfaces
// (including TUN interfaces). The route manager uses it to refuse advertised
// prefixes that overlap an existing local network.
func ListInterfaceNetworks() ([]string, error) {
	ifaces, err := net.Interfaces()
	if err != nil {
		return nil, fmt.Errorf("读取本机网卡失败: %w", err)
	}
	seen := make(map[string]bool)
	var result []string
	for _, iface := range ifaces {
		addrs, err := iface.Addrs()
		if err != nil {
			continue
		}
		for _, addr := range addrs {
			ipNet, ok := addr.(*net.IPNet)
			if !ok || ipNet.IP.To4() == nil || len(ipNet.Mask) != net.IPv4len {
				continue
			}
			network := &net.IPNet{IP: ipNet.IP.Mask(ipNet.Mask), Mask: ipNet.Mask}
			cidr := network.String()
			if cidr == "" || cidr == "0.0.0.0/0" || seen[cidr] {
				continue
			}
			seen[cidr] = true
			result = append(result, cidr)
		}
	}
	return result, nil
}

func parseCIDRNetwork(value string) (string, *net.IPNet, error) {
	_, network, err := net.ParseCIDR(value)
	if err != nil || network == nil || network.IP.To4() == nil {
		return "", nil, fmt.Errorf("无效的 IPv4 CIDR: %q", value)
	}
	return network.String(), network, nil
}
