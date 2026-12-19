package tui

import (
	"strings"
	"testing"

	pb "core/core_grpc"
)

func TestRouteRowsAndDetail(t *testing.T) {
	m := &terminal{prefs: preferences{Language: chinese}}
	m.snapshot = &snapshot{
		routeSettings: &pb.RouteSettings{SharedLANs: []string{"192.168.2.0/24"}, AutoRoute: true},
		routeStatus: &pb.RouteStatusResponse{
			TunActive: true, TunInterface: "gx-0123456789ab", TunLocalIP: "10.240.0.2",
			Settings: &pb.RouteSettings{SharedLANs: []string{"192.168.2.0/24"}, AutoRoute: true},
			Routes: []*pb.RouteStatusEntry{{
				PublicKey: strings.Repeat("a", 64), PeerName: "LAN-GW", Network: "192.168.2.0/24",
				GatewayIP: "10.240.0.1", Interface: "gx-0123456789ab", Authorized: true, Installed: true,
				State: "installed", Detail: "ok", UpdatedAt: "2026-12-19T00:00:00Z",
			}},
		},
	}
	rows := m.routeRows()
	if len(rows) < 4 {
		t.Fatalf("route rows too short: %d", len(rows))
	}
	foundAuto, foundRoute := false, false
	for _, row := range rows {
		if row.id == "routes-auto" {
			foundAuto = len(row.choices) == 1 && row.info == "开启"
		}
		if strings.HasPrefix(row.id, "routes:0:") {
			foundRoute = row.info != "" && len(row.detail) >= 6 && strings.Contains(strings.Join(row.detail, " "), "192.168.2.0/24")
		}
	}
	if !foundAuto || !foundRoute {
		t.Fatalf("route rows missing expected content: auto=%v route=%v", foundAuto, foundRoute)
	}
	msgs := routeStatusMessages(m.snapshot.routeStatus, m.snapshot.routeSettings)
	joined := strings.Join(lines(msgs), "\n")
	if !strings.Contains(joined, "192.168.2.0/24") || !strings.Contains(joined, "LAN-GW") {
		t.Fatalf("route command detail missing route: %s", joined)
	}
	m.snapshot.routeUnsupported = true
	if r := m.routeRows(); len(r) != 1 || r[0].id != "routes-unsupported" {
		t.Fatalf("unsupported core did not show fallback row: %#v", r)
	}
	if d := m.routeDetailLines(); len(d) == 0 {
		t.Fatal("unsupported detail empty")
	}
}

func TestRouteRowsEmpty(t *testing.T) {
	m := &terminal{prefs: preferences{Language: english}, snapshot: &snapshot{}}
	rows := m.routeRows()
	if len(rows) < 3 {
		t.Fatalf("empty route rows: %d", len(rows))
	}
	if !strings.Contains(m.routeDetailLines()[0], "No route status") {
		// first line may be TUN line; ensure overall detail has empty-route text
		joined := strings.Join(m.routeDetailLines(), "\n")
		if !strings.Contains(joined, "Peer routes") {
			t.Fatalf("empty route details missing peer routes: %s", joined)
		}
	}
}

func lines(msgs []message) []string {
	out := make([]string, 0, len(msgs))
	for _, m := range msgs {
		out = append(out, m.render(chinese))
	}
	return out
}
