package tun

import (
	"reflect"
	"strings"
	"testing"
)

func TestManagedRouteCommandBuilders(t *testing.T) {
	route := ManagedRoute{CIDR: "192.168.2.0/24", GatewayIP: "10.240.0.1", Interface: "gx-0123456789ab"}
	got, err := BuildLinuxManagedRouteAddArgs(route)
	want := []string{"ip", "-4", "route", "add", "192.168.2.0/24", "via", "10.240.0.1", "dev", "gx-0123456789ab"}
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("linux add args: %v %v", got, err)
	}
	got, err = BuildLinuxManagedRouteDeleteArgs(route)
	want = []string{"ip", "-4", "route", "del", "192.168.2.0/24", "via", "10.240.0.1", "dev", "gx-0123456789ab"}
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("linux del args: %v %v", got, err)
	}
	// No gateway -> dev-only route (must not include a stray "via").
	noGateway := ManagedRoute{CIDR: "192.168.3.0/24", Interface: "gx-0123456789ab"}
	got, err = BuildLinuxManagedRouteAddArgs(noGateway)
	want = []string{"ip", "-4", "route", "add", "192.168.3.0/24", "dev", "gx-0123456789ab"}
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("linux dev-only add args: %v %v", got, err)
	}
	got, err = BuildWindowsManagedRouteAddArgs(route)
	want = []string{"netsh", "interface", "ipv4", "add", "route", "192.168.2.0/24", "gx-0123456789ab", "0.0.0.0", "metric=5", "store=active"}
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("windows add args: %v %v", got, err)
	}
	got, err = BuildWindowsManagedRouteDeleteArgs(route)
	want = []string{"netsh", "interface", "ipv4", "delete", "route", "192.168.2.0/24", "gx-0123456789ab", "0.0.0.0", "store=active"}
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("windows delete args: %v %v", got, err)
	}
	for _, bad := range []ManagedRoute{
		{CIDR: "", Interface: "gx-0123456789ab"},
		{CIDR: "192.168.2.0/24", Interface: ""},
		{CIDR: "bad", Interface: "gx-0123456789ab"},
		{CIDR: "fd00::/64", Interface: "gx-0123456789ab"},
		{CIDR: "192.168.2.0/24", GatewayIP: "not-ip", Interface: "gx-0123456789ab"},
		{CIDR: "192.168.2.0/24", GatewayIP: "fd00::1", Interface: "gx-0123456789ab"},
	} {
		if _, err := BuildLinuxManagedRouteAddArgs(bad); err == nil {
			t.Fatalf("invalid route accepted: %+v", bad)
		}
		if _, err := BuildWindowsManagedRouteAddArgs(bad); err == nil {
			t.Fatalf("invalid windows route accepted: %+v", bad)
		}
	}
}

func TestParseLinuxRouteList(t *testing.T) {
	lines := []string{
		"default via 192.168.1.1 dev eth0",
		"0.0.0.0/1 via 192.168.1.1 dev eth0",
		"10.240.0.0/24 dev gx-0123456789ab scope link",
		"192.168.2.0/24 via 10.240.1.1 dev gx-0123456789ab",
		"10.99.0.5 dev eth0 scope link",
		"unreachable 172.16.0.0/16",
		"192.168.2.0/24 dev gx-0123456789ab",
	}
	got := ParseLinuxRouteList(strings.Join(lines, "\n"))
	want := []string{"0.0.0.0/1", "10.240.0.0/24", "192.168.2.0/24", "10.99.0.5/32"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("linux route parse: %#v want %#v", got, want)
	}
}

func TestParseWindowsRoutePrint(t *testing.T) {
	lines := []string{
		"===========================================================================",
		"Interface List",
		"  1...aa bb cc dd ee ff ......Intel(R) Ethernet",
		"===========================================================================",
		"IPv4 Route Table",
		"===========================================================================",
		"Active Routes:",
		"Network Destination        Netmask          Gateway       Interface  Metric",
		"          0.0.0.0          0.0.0.0      192.168.1.1     192.168.1.2     25",
		"        127.0.0.0        255.0.0.0         On-link         127.0.0.1    331",
		"       192.168.2.0    255.255.255.0         On-link      10.240.0.2    281",
		"     192.168.2.10  255.255.255.255         On-link      10.240.0.2    281",
		"===========================================================================",
		"Persistent Routes:",
		"  None",
	}
	got := ParseWindowsRoutePrint(strings.Join(lines, "\n"))
	want := []string{"127.0.0.0/8", "192.168.2.0/24", "192.168.2.10/32"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("windows route parse: %#v want %#v", got, want)
	}
}
