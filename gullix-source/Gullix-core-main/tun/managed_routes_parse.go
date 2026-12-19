package tun

import (
	"fmt"
	"net"
	"regexp"
	"strings"
)

// ParseLinuxRouteList extracts non-default IPv4 destination CIDRs from
// "ip -4 route show" output.
func ParseLinuxRouteList(text string) []string {
	seen := make(map[string]bool)
	var result []string
	for _, line := range strings.Split(text, "\n") {
		fields := strings.Fields(strings.TrimSpace(line))
		if len(fields) == 0 || fields[0] == "default" || fields[0] == "unreachable" || fields[0] == "blackhole" || fields[0] == "prohibit" {
			continue
		}
		cidr := fields[0]
		if !strings.Contains(cidr, "/") {
			ip := strings.TrimSpace(cidr)
			if ip == "" {
				continue
			}
			cidr = ip + "/32"
		}
		ip, _, err := parseCIDRNetwork(cidr)
		if err != nil || ip == "" || cidr == "0.0.0.0/0" {
			continue
		}
		if !seen[cidr] {
			seen[cidr] = true
			result = append(result, cidr)
		}
	}
	return result
}

var windowsRouteLine = regexp.MustCompile("^\\s*(\\d{1,3}(?:\\.\\d{1,3}){3})\\s+(\\d{1,3}(?:\\.\\d{1,3}){3})\\s+")

// ParseWindowsRoutePrint extracts non-default IPv4 destination CIDRs from the
// Active Routes section of "route print -4" output.
func ParseWindowsRoutePrint(text string) []string {
	seen := make(map[string]bool)
	var result []string
	for _, line := range strings.Split(text, "\n") {
		if strings.Contains(line, "Persistent Routes") {
			break
		}
		m := windowsRouteLine.FindStringSubmatch(line)
		if m == nil {
			continue
		}
		dest := net.ParseIP(m[1]).To4()
		maskIP := net.ParseIP(m[2]).To4()
		if dest == nil || maskIP == nil {
			continue
		}
		mask := net.IPMask(maskIP)
		ones, bits := mask.Size()
		if bits != 32 || ones == 0 {
			continue
		}
		network := dest.Mask(mask)
		cidr := fmt.Sprintf("%s/%d", network.String(), ones)
		if !seen[cidr] {
			seen[cidr] = true
			result = append(result, cidr)
		}
	}
	return result
}
