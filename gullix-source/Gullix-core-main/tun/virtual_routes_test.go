package tun

import (
	"net"
	"reflect"
	"strings"
	"testing"
)

func resetVirtualRoutes(t *testing.T) {
	t.Helper()
	virtualRoutes.mu.Lock()
	virtualRoutes.entries = make(map[string]virtualRouteEntry)
	virtualRoutes.mu.Unlock()
}

func TestIncludedRoutesForAlwaysKeepsBaseAndRejectsUnsafeRoutes(t *testing.T) {
	included, rejected := IncludedRoutesFor(nil)
	if !reflect.DeepEqual(included, []string{IOSVirtualRouteBase}) {
		t.Fatalf("empty extra routes = %#v", included)
	}
	if len(rejected) != 0 {
		t.Fatalf("unexpected rejected routes: %#v", rejected)
	}

	included, rejected = IncludedRoutesFor([]string{
		"192.168.2.0/24",
		"192.168.2.5/24",
		"192.168.3.0/24",
		"192.168.2.0/24",
		"0.0.0.0/0",
		"127.0.0.0/8",
		"169.254.1.0/24",
		"224.0.0.0/24",
		"10.240.0.0/24",
		"bad-cidr",
	})
	want := []string{"10.240.0.0/24", "192.168.2.0/24", "192.168.3.0/24"}
	if !reflect.DeepEqual(included, want) {
		t.Fatalf("included routes = %#v, want %#v", included, want)
	}
	if len(rejected) != 6 {
		t.Fatalf("rejected routes = %#v, want 6", rejected)
	}
	for _, cidr := range included {
		if cidr == "0.0.0.0/0" || strings.HasSuffix(cidr, "/0") {
			t.Fatalf("default route leaked into included routes: %#v", included)
		}
	}
}

func TestVirtualRouteRegistryTracksManagedLANs(t *testing.T) {
	resetVirtualRoutes(t)
	defer resetVirtualRoutes(t)

	routeA := ManagedRoute{CIDR: "192.168.2.0/24", GatewayIP: "10.240.0.1", Interface: "gx-a"}
	routeB := ManagedRoute{CIDR: "192.168.10.0/24", GatewayIP: "10.240.0.2", Interface: "gx-b"}
	if err := addVirtualRoute(routeA); err != nil {
		t.Fatal(err)
	}
	if err := addVirtualRoute(routeB); err != nil {
		t.Fatal(err)
	}
	if err := addVirtualRoute(routeA); err != nil {
		t.Fatalf("duplicate identical route must be idempotent: %v", err)
	}
	if err := addVirtualRoute(ManagedRoute{CIDR: "192.168.2.128/25", GatewayIP: "10.240.0.3", Interface: "gx-c"}); err == nil {
		t.Fatal("overlapping managed route was accepted")
	}
	if err := addVirtualRoute(ManagedRoute{CIDR: "0.0.0.0/0", Interface: "gx-c"}); err == nil {
		t.Fatal("default route was accepted")
	}

	wantManaged := []string{"192.168.2.0/24", "192.168.10.0/24"}
	if got := VirtualManagedRoutes(); !reflect.DeepEqual(got, wantManaged) {
		t.Fatalf("managed routes = %#v, want %#v", got, wantManaged)
	}
	wantIncluded := []string{IOSVirtualRouteBase, "192.168.2.0/24", "192.168.10.0/24"}
	if got := IncludedRoutes(); !reflect.DeepEqual(got, wantIncluded) {
		t.Fatalf("included routes = %#v, want %#v", got, wantIncluded)
	}

	if got, ok := VirtualRouteFor(net.ParseIP("192.168.2.10")); !ok || got != routeA {
		t.Fatalf("route for 192.168.2.10 = %#v, %v", got, ok)
	}
	if got, ok := VirtualRouteFor(net.ParseIP("192.168.10.10")); !ok || got != routeB {
		t.Fatalf("route for 192.168.10.10 = %#v, %v", got, ok)
	}
	if _, ok := VirtualRouteFor(net.ParseIP("192.168.11.10")); ok {
		t.Fatal("unexpected route for unrelated address")
	}

	if err := deleteVirtualRoute(ManagedRoute{CIDR: routeA.CIDR, Interface: "gx-other"}); err == nil {
		t.Fatal("route belonging to another peer was deleted")
	}
	if err := deleteVirtualRoute(routeA); err != nil {
		t.Fatal(err)
	}
	if err := deleteVirtualRoute(routeA); err != nil {
		t.Fatalf("deleting a missing route must be idempotent: %v", err)
	}
	wantIncluded = []string{IOSVirtualRouteBase, "192.168.10.0/24"}
	if got := IncludedRoutes(); !reflect.DeepEqual(got, wantIncluded) {
		t.Fatalf("included routes after delete = %#v, want %#v", got, wantIncluded)
	}
}

func TestVirtualRouteForUsesLongestPrefix(t *testing.T) {
	resetVirtualRoutes(t)
	defer resetVirtualRoutes(t)

	wide := virtualRouteEntry{
		route:  ManagedRoute{CIDR: "192.168.2.0/24", GatewayIP: "10.240.0.1", Interface: "gx-wide"},
		prefix: mustPrefix(t, "192.168.2.0/24"),
	}
	narrow := virtualRouteEntry{
		route:  ManagedRoute{CIDR: "192.168.2.0/25", GatewayIP: "10.240.0.2", Interface: "gx-narrow"},
		prefix: mustPrefix(t, "192.168.2.0/25"),
	}
	virtualRoutes.mu.Lock()
	virtualRoutes.entries[wide.route.CIDR] = wide
	virtualRoutes.entries[narrow.route.CIDR] = narrow
	virtualRoutes.mu.Unlock()

	if got, ok := VirtualRouteFor(net.ParseIP("192.168.2.10")); !ok || got != narrow.route {
		t.Fatalf("longest prefix route = %#v, %v", got, ok)
	}
	if got, ok := VirtualRouteFor(net.ParseIP("192.168.2.200")); !ok || got != wide.route {
		t.Fatalf("fallback route = %#v, %v", got, ok)
	}
}
