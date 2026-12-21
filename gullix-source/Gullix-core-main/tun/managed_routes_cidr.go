package tun

import (
	"fmt"
	"net"
)

func parseCIDRNetwork(value string) (string, *net.IPNet, error) {
	_, network, err := net.ParseCIDR(value)
	if err != nil || network == nil || network.IP.To4() == nil {
		return "", nil, fmt.Errorf("无效的 IPv4 CIDR: %q", value)
	}
	return network.String(), network, nil
}
