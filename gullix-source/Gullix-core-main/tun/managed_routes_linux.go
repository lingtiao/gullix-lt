//go:build linux && !android

package tun

import (
	"fmt"
	"os/exec"
	"strings"
)

func AddPeerRoute(route ManagedRoute) error {
	args, err := BuildLinuxManagedRouteAddArgs(route)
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
	args, err := BuildLinuxManagedRouteDeleteArgs(route)
	if err != nil {
		return err
	}
	out, err := exec.Command(args[0], args[1:]...).CombinedOutput()
	if err != nil {
		msg := string(out)
		if strings.Contains(msg, "No such process") ||
			strings.Contains(msg, "Cannot find device") ||
			strings.Contains(msg, "No such device") {
			return nil
		}
		return fmt.Errorf("删除路由 %s 失败: %w, 输出: %s", route.CIDR, err, strings.TrimSpace(msg))
	}
	return nil
}

func ListRouteNetworks() ([]string, error) {
	out, err := exec.Command("ip", "-4", "route", "show").CombinedOutput()
	if err != nil {
		return nil, fmt.Errorf("读取系统路由失败: %w, 输出: %s", err, strings.TrimSpace(string(out)))
	}
	return ParseLinuxRouteList(string(out)), nil
}
