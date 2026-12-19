package tui

import (
	"context"
	"fmt"
	"strings"

	pb "core/core_grpc"
)

// routeRows renders the routesPage: local TUN / auto-route status, shared LAN
// advertisements, and each peer-advertised LAN route installed by the core.
func (m *terminal) routeRows() []row {
	l := m.prefs.Language
	s := m.snapshot
	if s == nil {
		return nil
	}
	if s.routeUnsupported {
		return []row{{id: "routes-unsupported", name: l.text("路由状态不可用", "Route status unavailable"), info: l.text("核心版本过旧", "Core too old"), tone: "orange", detail: []string{l.text("此核心版本未提供路由状态接口。", "This core version does not expose route status.")}}}
	}
	var rows []row
	rows = append(rows, row{id: "routes-overview", name: l.text("路由状态", "Route status"), info: l.text("按 r 刷新", "Press r to refresh"), tone: "blue", detail: m.routeDetailLines()})
	var settings *pb.RouteSettings
	if s.routeSettings != nil {
		settings = s.routeSettings
	} else if s.routeStatus != nil {
		settings = s.routeStatus.GetSettings()
	}
	auto := true
	if settings != nil {
		auto = settings.GetAutoRoute()
	}
	shared := settings.GetSharedLANs()
	sharedText := value(strings.Join(shared, ", "))
	if len(shared) == 0 {
		sharedText = l.text("无", "None")
	}
	rows = append(rows, row{id: "routes-shared", name: l.text("共享 LAN 网段", "Shared LANs"), info: sharedText, tone: "muted", detail: []string{l.text("本机作为网关向已授权 TUN 对端通告的网段。", "LAN CIDRs this node advertises to authorized TUN peers.")}})
	rows = append(rows, row{
		id: "routes-auto", name: l.text("自动安装对端局域网路由", "Install peer LAN routes automatically"),
		info: onOffLabel(l, auto), tone: "muted",
		detail:  []string{l.text("关闭后不再自动添加新路由，并清理由本核心管理的对端路由；手动路由不受影响。", "When off, new peer routes are not installed and core-managed routes are removed; manual routes are unaffected.")},
		choices: []choice{{label: l.text("切换自动路由", "Toggle automatic routes"), run: func() { m.setRouteAuto(!auto) }}},
	})
	if s.routeStatus != nil {
		routes := s.routeStatus.GetRoutes()
		if len(routes) == 0 {
			rows = append(rows, row{id: "routes-empty", name: l.text("对端路由", "Peer routes"), info: l.text("暂无", "None"), tone: "muted", detail: []string{l.text("没有已通告或已安装的对端局域网路由。", "No peer LAN routes have been advertised or installed yet.")}})
		}
		for i, route := range routes {
			id := fmt.Sprintf("routes:%d:%s:%s", i, route.GetPublicKey(), route.GetNetwork())
			name := peerName(route.GetPeerName(), route.GetPublicKey())
			state := route.GetState()
			if state == "" {
				state = l.text("未知", "Unknown")
			}
			info := state
			if route.GetAuthorized() {
				info += " · " + l.text("已授权", "allowed")
			} else {
				info += " · " + l.text("未授权", "denied")
			}
			if route.GetInstalled() {
				info += " · " + l.text("已安装", "installed")
			}
			detail := []string{
				l.text("对端  ", "Peer  ") + name + "  " + shortKey(route.GetPublicKey()),
				l.text("网段  ", "Network  ") + value(route.GetNetwork()),
				l.text("网关虚拟 IP  ", "Gateway IP  ") + value(route.GetGatewayIP()),
				l.text("接口  ", "Interface  ") + value(route.GetInterface()),
				l.text("已授权  ", "Authorized  ") + onOffLabel(l, route.GetAuthorized()),
				l.text("已安装  ", "Installed  ") + onOffLabel(l, route.GetInstalled()),
				l.text("状态  ", "State  ") + value(state),
				l.text("详情  ", "Detail  ") + value(route.GetDetail()),
				l.text("更新时间  ", "Updated  ") + value(route.GetUpdatedAt()),
			}
			tone := "muted"
			if route.GetInstalled() && route.GetAuthorized() {
				tone = "green"
			} else if route.GetAuthorized() {
				tone = "orange"
			}
			rows = append(rows, row{id: id, name: name, info: info, tone: tone, detail: detail})
		}
	}
	return rows
}

// routeDetailLines is the refreshable text panel used by the routes page and
// the :routes command. It renders current TUN, auto-route, shared LAN and peer
// route state without exposing keys/tokens.
func (m *terminal) routeDetailLines() []string {
	l := m.prefs.Language
	s := m.snapshot
	if s == nil {
		return []string{l.text("尚无路由状态，按 r 刷新。", "No route status yet; press r to refresh.")}
	}
	if s.routeUnsupported {
		return []string{l.text("此核心版本未提供 GetRouteStatus/GetRouteSettings。", "This core version does not provide GetRouteStatus/GetRouteSettings.")}
	}
	lines := []string{}
	if s.routeProblem.zh != "" || s.routeProblem.en != "" {
		lines = append(lines, l.text("错误  ", "Error  ")+s.routeProblem.render(l))
	}
	settings := s.routeSettings
	if settings == nil && s.routeStatus != nil {
		settings = s.routeStatus.GetSettings()
	}
	tunActive := false
	if s.routeStatus != nil {
		tunActive = s.routeStatus.GetTunActive()
	}
	lines = append(lines, l.text("TUN  ", "TUN  ")+onOffLabel(l, tunActive))
	if s.routeStatus != nil && s.routeStatus.GetTunInterface() != "" {
		lines = append(lines, l.text("TUN 接口  ", "TUN interface  ")+s.routeStatus.GetTunInterface()+"  "+s.routeStatus.GetTunLocalIP())
	}
	if settings != nil {
		lines = append(lines, l.text("自动路由  ", "Automatic routes  ")+onOffLabel(l, settings.GetAutoRoute()))
		shared := strings.Join(settings.GetSharedLANs(), ", ")
		if shared == "" {
			shared = l.text("无", "None")
		}
		lines = append(lines, l.text("共享 LAN 网段  ", "Shared LANs  ")+shared)
	}
	if s.routeStatus == nil || len(s.routeStatus.GetRoutes()) == 0 {
		lines = append(lines, l.text("对端路由  暂无", "Peer routes  none"))
		return lines
	}
	for _, route := range s.routeStatus.GetRoutes() {
		lines = append(lines, "")
		lines = append(lines, peerName(route.GetPeerName(), route.GetPublicKey())+"  "+shortKey(route.GetPublicKey()))
		lines = append(lines, l.text("  网段 ", "  network ")+value(route.GetNetwork())+l.text("  网关 ", "  gateway ")+value(route.GetGatewayIP())+l.text("  接口 ", "  iface ")+value(route.GetInterface()))
		lines = append(lines, l.text("  授权 ", "  authorized ")+onOffLabel(l, route.GetAuthorized())+l.text("  安装 ", "  installed ")+onOffLabel(l, route.GetInstalled())+l.text("  状态 ", "  state ")+value(route.GetState()))
		if route.GetDetail() != "" {
			lines = append(lines, l.text("  详情 ", "  detail ")+route.GetDetail())
		}
		if route.GetUpdatedAt() != "" {
			lines = append(lines, l.text("  更新 ", "  updated ")+route.GetUpdatedAt())
		}
	}
	return lines
}

// setRouteAuto updates the AutoRoute preference while preserving shared LANs.
func (m *terminal) setRouteAuto(enabled bool) {
	if m.client == nil || m.snapshot == nil {
		m.inform("ERROR", tr("核心未连接", "Core is not connected"))
		return
	}
	settings := m.snapshot.routeSettings
	if settings == nil && m.snapshot.routeStatus != nil {
		settings = m.snapshot.routeStatus.GetSettings()
	}
	if settings == nil {
		m.inform("ERROR", tr("无法读取当前路由设置", "Could not read current route settings"))
		return
	}
	next := &pb.RouteSettings{SharedLANs: append([]string(nil), settings.GetSharedLANs()...), AutoRoute: enabled}
	c := m.client
	m.launch(c, "routes:auto", tr("切换自动路由", "Toggle automatic routes"), "", func(ctx context.Context) (actionResult, error) {
		call, cancel := context.WithTimeout(ctx, rpcTimeout)
		defer cancel()
		if _, err := checked(c.SetRouteSettings(call, next)); err != nil {
			return actionResult{}, err
		}
		return actionResult{message: tr("自动路由已%s", "Automatic routes %s", map[bool]string{true: "开启", false: "关闭"}[enabled]), refresh: true}, nil
	})
}

// routeStatusMessages returns the same information as routeDetailLines for
// command results (which are rendered by the shared message renderer).
func routeStatusMessages(status *pb.RouteStatusResponse, settings *pb.RouteSettings) []message {
	out := []message{}
	if settings == nil && status != nil {
		settings = status.GetSettings()
	}
	tunActive := false
	if status != nil {
		tunActive = status.GetTunActive()
	}
	out = append(out, tr("TUN  %s", "TUN  %s", onOffMessage(tunActive)))
	if status != nil && status.GetTunInterface() != "" {
		out = append(out, tr("TUN 接口  %s  %s", "TUN interface  %s  %s", status.GetTunInterface(), value(status.GetTunLocalIP())))
	}
	if settings != nil {
		out = append(out, tr("自动路由  %s", "Automatic routes  %s", onOffMessage(settings.GetAutoRoute())))
		shared := strings.Join(settings.GetSharedLANs(), ", ")
		if shared == "" {
			shared = "—"
		}
		out = append(out, tr("共享 LAN 网段  %s", "Shared LANs  %s", shared))
	}
	if status == nil || len(status.GetRoutes()) == 0 {
		out = append(out, tr("对端路由  暂无", "Peer routes  none"))
		return out
	}
	for _, route := range status.GetRoutes() {
		out = append(out, literal(""))
		out = append(out, literal(peerNameText(route.GetPeerName(), route.GetPublicKey())+"  "+shortKey(route.GetPublicKey())))
		out = append(out, tr("  网段 %s  网关 %s  接口 %s", "  network %s  gateway %s  iface %s", value(route.GetNetwork()), value(route.GetGatewayIP()), value(route.GetInterface())))
		out = append(out, tr("  授权 %s  安装 %s  状态 %s", "  authorized %s  installed %s  state %s", yesNoMessage(route.GetAuthorized()), yesNoMessage(route.GetInstalled()), value(route.GetState())))
		if route.GetDetail() != "" {
			out = append(out, tr("  详情 %s", "  detail %s", route.GetDetail()))
		}
		if route.GetUpdatedAt() != "" {
			out = append(out, tr("  更新 %s", "  updated %s", route.GetUpdatedAt()))
		}
	}
	return out
}

func peerNameText(name, key string) string {
	if name != "" {
		return name
	}
	return shortKey(key)
}

func onOffMessage(v bool) message {
	if v {
		return tr("开启", "on")
	}
	return tr("关闭", "off")
}

func yesNoMessage(v bool) message {
	if v {
		return tr("是", "yes")
	}
	return tr("否", "no")
}
