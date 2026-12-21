//go:build ((!linux && !windows) || android) && !ios

package tun

import "errors"

func AddPeerRoute(route ManagedRoute) error {
	return errors.New("当前平台不支持自动管理对端局域网路由")
}

func DeletePeerRoute(route ManagedRoute) error {
	return errors.New("当前平台不支持自动管理对端局域网路由")
}

func ListRouteNetworks() ([]string, error) {
	return nil, errors.New("当前平台不支持自动管理对端局域网路由")
}
