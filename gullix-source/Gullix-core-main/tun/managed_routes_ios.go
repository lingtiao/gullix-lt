//go:build ios

package tun

func AddPeerRoute(route ManagedRoute) error {
	return addVirtualRoute(route)
}

func DeletePeerRoute(route ManagedRoute) error {
	return deleteVirtualRoute(route)
}

func ListRouteNetworks() ([]string, error) {
	return IncludedRoutes(), nil
}

func ListInterfaceNetworks() ([]string, error) {
	return []string{IOSVirtualRouteBase}, nil
}
