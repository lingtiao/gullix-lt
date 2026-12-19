package tun

import (
	"errors"
	"fmt"
	"net"
)

// ManagedRoute identifies a route owned by the automatic LAN route manager.
// The manager only removes routes that it recorded as owned.
type ManagedRoute struct {
	CIDR      string
	GatewayIP string
	Interface string
}

func validateManagedRoute(route ManagedRoute) error {
	if route.CIDR == "" || route.Interface == "" {
		return errors.New("路由 CIDR 与接口不能为空")
	}
	ip, _, err := net.ParseCIDR(route.CIDR)
	if err != nil || ip.To4() == nil {
		return fmt.Errorf("无效的 IPv4 CIDR: %q", route.CIDR)
	}
	if route.GatewayIP != "" {
		if gw := net.ParseIP(route.GatewayIP); gw == nil || gw.To4() == nil {
			return fmt.Errorf("无效的 IPv4 网关: %q", route.GatewayIP)
		}
	}
	return nil
}

// BuildLinuxManagedRouteAddArgs returns the iproute2 command for adding a
// peer-advertised LAN route through the peer TUN interface. The command never
// uses replace so an unexpected pre-existing route cannot be overwritten.
func BuildLinuxManagedRouteAddArgs(route ManagedRoute) ([]string, error) {
	if err := validateManagedRoute(route); err != nil {
		return nil, err
	}
	args := []string{"ip", "-4", "route", "add", route.CIDR}
	if route.GatewayIP != "" {
		args = append(args, "via", route.GatewayIP)
	}
	args = append(args, "dev", route.Interface)
	return args, nil
}

// BuildLinuxManagedRouteDeleteArgs returns the exact iproute2 delete command
// matching a route previously added by the route manager.
func BuildLinuxManagedRouteDeleteArgs(route ManagedRoute) ([]string, error) {
	if err := validateManagedRoute(route); err != nil {
		return nil, err
	}
	args := []string{"ip", "-4", "route", "del", route.CIDR}
	if route.GatewayIP != "" {
		args = append(args, "via", route.GatewayIP)
	}
	args = append(args, "dev", route.Interface)
	return args, nil
}

// BuildWindowsManagedRouteAddArgs returns a non-persistent Windows netsh route
// command bound to the peer TUN interface (on-link next hop 0.0.0.0). Using
// store=active ensures the route disappears with the interface/core lifecycle.
func BuildWindowsManagedRouteAddArgs(route ManagedRoute) ([]string, error) {
	if err := validateManagedRoute(route); err != nil {
		return nil, err
	}
	return []string{
		"netsh", "interface", "ipv4", "add", "route",
		route.CIDR, route.Interface, "0.0.0.0", "metric=5", "store=active",
	}, nil
}

// BuildWindowsManagedRouteDeleteArgs returns the matching non-persistent route
// deletion command.
func BuildWindowsManagedRouteDeleteArgs(route ManagedRoute) ([]string, error) {
	if err := validateManagedRoute(route); err != nil {
		return nil, err
	}
	return []string{
		"netsh", "interface", "ipv4", "delete", "route",
		route.CIDR, route.Interface, "0.0.0.0", "store=active",
	}, nil
}
