//go:build windows

package tun

import (
	"fmt"
	"os/exec"
	"strings"
)

func AddPeerRoute(route ManagedRoute) error {
	args, err := BuildWindowsManagedRouteAddArgs(route)
	if err != nil {
		return err
	}
	out, err := exec.Command(args[0], args[1:]...).CombinedOutput()
	if err != nil {
		return fmt.Errorf("添加路由 %s 失败: %w, 输出: %s", route.CIDR, err, strings.TrimSpace(string(out)))
	}
	return nil
}

func DeletePeerRoute(route ManagedRoute) error {
	args, err := BuildWindowsManagedRouteDeleteArgs(route)
	if err != nil {
		return err
	}
	out, err := exec.Command(args[0], args[1:]...).CombinedOutput()
	if err != nil {
		msg := strings.ToLower(string(out))
		if strings.Contains(msg, "not found") || strings.Contains(msg, "找不到") || strings.Contains(msg, "no route") {
			return nil
		}
		return fmt.Errorf("删除路由 %s 失败: %w, 输出: %s", route.CIDR, err, strings.TrimSpace(string(out)))
	}
	return nil
}

func ListRouteNetworks() ([]string, error) {
	out, err := exec.Command("route", "print", "-4").CombinedOutput()
	if err != nil {
		return nil, fmt.Errorf("读取系统路由失败: %w, 输出: %s", err, strings.TrimSpace(string(out)))
	}
	return ParseWindowsRoutePrint(string(out)), nil
}
