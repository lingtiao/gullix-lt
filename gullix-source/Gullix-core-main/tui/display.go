package tui

import (
	"fmt"
	"maps"
	"slices"
	"strings"
	"time"

	pb "core/core_grpc"
)

type row struct {
	id, name, info, tone string
	detail               []string
	choices              []choice
}

type choice struct {
	label string
	run   func()
}

func (m *terminal) option(name string, values []string, complete bool) choice {
	return choice{lookupCommand(name).title.render(m.prefs.Language), func() { m.invoke(name, values, complete) }}
}

func shortKey(key string) string {
	if len(key) <= 16 {
		return key
	}
	return key[:9] + "…" + key[len(key)-5:]
}

func peerName(name, key string) string {
	if name != "" {
		return name
	}
	return shortKey(key)
}

func peerDetails(p *pb.InfoDTO) []message {
	path := tr("直连", "Direct")
	if p.GetRelayPublicKey() != "" {
		path = tr("中继 · %s", "Relay · %s", p.GetRelayPublicKey())
	} else if p.GetMasterName() != "" && p.GetMasterName() != "None" {
		path = tr("经由 · %s", "Via · %s", p.GetMasterName())
	}
	return []message{
		tr("状态  %s · %s", "Status  %s · %s", peerStatus(p.GetStatus()), path),
		tr("公钥  %s", "Public key  %s", p.GetPublicKey()),
		tr("会话地址  %s", "Session address  %s", p.GetAddr()),
		tr("TUN 地址  %s", "TUN address  %s", value(p.GetTunAddr())),
		tr("时延  %s", "Latency  %s", value(p.GetDelay())),
		tr("连接时间  %s", "Connected at  %s", value(p.GetConnectTime())),
		tr("会话时长  %s", "Session duration  %s", value(p.GetActiveTime())),
		tr("活动映射  %d", "Active mappings  %d", p.GetForwardNum()),
	}
}

func peerStatus(status string) message {
	switch status {
	case "Online":
		return tr("在线", "Online")
	case "Offline":
		return tr("离线", "Offline")
	default:
		return literal(value(status))
	}
}

func value(s string) string {
	if s == "" {
		return "—"
	}
	return s
}
func onOffLabel(l language, b bool) string {
	if b {
		return l.text("开启", "On")
	}
	return l.text("关闭", "Off")
}
func onOffValue(b bool) string {
	if b {
		return "on"
	}
	return "off"
}

func natDetails(l language, d *pb.NetworkDiagnosticDTO) []string {
	if d == nil {
		return []string{l.text("暂无 NAT 探测结果", "No NAT probe results yet")}
	}
	return []string{l.text("NAT 状态  ", "NAT status  ") + value(d.GetState()), l.text("映射行为  ", "Mapping behavior  ") + value(d.GetMapping()), l.text("过滤行为  ", "Filtering behavior  ") + value(d.GetFiltering()),
		l.text("映射地址  ", "Mapped address  ") + value(d.GetMappedAddr()), l.text("探测来源  ", "Probe scope  ") + value(d.GetScope()), l.text("探测时间  ", "Last probe  ") + value(d.GetCheckedAt()),
		l.text("探测端  ", "Probe server  ") + value(d.GetServer()), value(d.GetDetail())}
}

func formatBytes(b uint64) string {
	if b < 1024 {
		return fmt.Sprintf("%d B", b)
	}
	n := float64(b)
	for _, unit := range []string{"KB", "MB", "GB", "TB", "PB", "EB"} {
		n /= 1024
		if n < 1024 || unit == "EB" {
			return fmt.Sprintf("%.2f %s", n, unit)
		}
	}
	return ""
}
func FormatBytesPerSec(bps uint64) string { return formatBytes(bps) + "/s" }

func tabs(page int) []message {
	switch page {
	case devicesPage:
		return []message{tr("连接", "Connections"), tr("历史", "History"), tr("信任", "Trusted"), tr("黑名单", "Blocklist"), tr("灯塔", "Lighthouses")}
	case servicesPage:
		return []message{tr("本机发布", "Published"), tr("活动映射", "Active mappings"), tr("远端服务", "Remote services")}
	}
	return nil
}

func (m *terminal) rows() []row {
	var rows []row
	switch m.page {
	case devicesPage:
		rows = m.deviceRows()
	case servicesPage:
		rows = m.serviceRows()
	case topologyPage:
		rows = m.topologyRows()
	case approvalsPage:
		rows = m.approvalRows()
	case activityPage:
		for i, a := range slices.Backward(m.recent) {
			tone := "muted"
			if a.level == "ERROR" || a.level == "WARN" {
				tone = "orange"
			}
			if a.level == "AUTH" {
				tone = "blue"
			}
			text := a.text.render(m.prefs.Language)
			rows = append(rows, row{fmt.Sprintf("%v/%d", a.stamp.UnixNano(), i), a.stamp.Format("15:04:05") + "  " + a.level, text, tone, []string{text}, nil})
		}
	case settingsPage:
		rows = m.settingsRows()
	case routesPage:
		rows = m.routeRows()
	}
	if f := strings.ToLower(m.filters[m.page]); f != "" {
		rows = slices.DeleteFunc(rows, func(r row) bool {
			return !strings.Contains(strings.ToLower(r.name+"\n"+r.info+"\n"+strings.Join(r.detail, "\n")), f)
		})
	}
	return rows
}

func (m *terminal) deviceRows() []row {
	l := m.prefs.Language
	s := m.snapshot
	if s == nil {
		return nil
	}
	var out []row
	trusted := s.config.GetWhitelist()
	switch m.tabs[devicesPage] {
	case 0:
		for _, p := range s.peers {
			key := p.GetPublicKey()
			if key == "" || discoveryRole(trusted[key]) {
				continue
			}
			name := peerName(p.GetName(), key)
			if m.prefs.Favorites[key] {
				name = "★ " + name
			}
			tone, label := "muted", peerStatus(p.GetStatus()).render(l)
			if p.GetStatus() == "Online" {
				tone = "green"
			}
			if p.GetRelayPublicKey() != "" {
				label += l.text(" · 中继", " · Relay")
			}
			choices := []choice{
				m.option("peer", []string{key}, true), m.option("remote", []string{key}, true), m.option("peers", []string{key}, true),
				m.option("favorite", []string{key}, true), m.option("reconnect", []string{key}, true), m.option("disconnect", []string{key}, true),
				m.option("tun", []string{key}, true), m.option("trust", []string{key, p.GetName()}, false), m.option("pause", []string{key, p.GetName()}, true),
				m.option("block", []string{key, p.GetName()}, true), m.option("remove", []string{key}, true),
			}
			_, trustedPeer := trusted[key]
			_, blocked := s.blocked[key]
			if (trustedPeer || p.GetStatus() == "Online") && !blocked {
				choices = append([]choice{m.option("permissions", []string{key}, true)}, choices...)
			}
			out = append(out, row{key, name, label + "  " + value(p.GetDelay()), tone, renderLines(peerDetails(p), l), choices})
		}
	case 1:
		for _, p := range s.history {
			if m.prefs.HiddenHistory[p.Key] {
				continue
			}
			name := peerName(p.Name, p.Key)
			if m.prefs.Favorites[p.Key] {
				name = "★ " + name
			}
			stamp := p.Time.Local().Format("2006-01-02 15:04")
			out = append(out, row{p.Key, name, stamp, "muted", []string{l.text("公钥  ", "Public key  ") + p.Key, l.text("最近连接  ", "Last connected  ") + stamp}, []choice{
				m.option("connect", []string{p.Key, ""}, true), m.option("favorite", []string{p.Key}, true), m.option("hide-history", []string{p.Key}, true)}})
		}
	case 2, 3:
		entries := trusted
		blocked := m.tabs[devicesPage] == 3
		if blocked {
			entries = s.blocked
		}
		for _, key := range slices.Sorted(maps.Keys(entries)) {
			label := entries[key]
			if !blocked && discoveryRole(label) {
				continue
			}
			choices := []choice{m.option("permissions", []string{key}, true), m.option("connect", []string{key, ""}, true), m.option("untrust", []string{key}, true), m.option("block", []string{key, label}, true)}
			if blocked {
				choices = []choice{m.option("unblock", []string{key}, true)}
			}
			out = append(out, row{key, peerName(label, key), shortKey(key), "muted", []string{l.text("公钥  ", "Public key  ") + key, l.text("备注  ", "Note  ") + value(label)}, choices})
		}
	case 4:
		return m.beaconRows()
	}
	if m.tabs[devicesPage] <= 1 {
		slices.SortStableFunc(out, func(a, b row) int {
			if m.prefs.Favorites[a.id] != m.prefs.Favorites[b.id] {
				if m.prefs.Favorites[a.id] {
					return -1
				}
				return 1
			}
			return 0
		})
	}
	return out
}

func (m *terminal) beaconRows() []row {
	l := m.prefs.Language
	var out []row
	best := ""
	bestScore := 0.0
	seen := make(map[string]bool)
	for _, p := range m.discovery.results {
		score, rate := beaconScore(m.beaconHistory[p.PublicKey])
		state, tone := value(p.problem.render(l)), "orange"
		if p.latency > 0 {
			state, tone = l.format("已注册 · %d ms", "Registered · %d ms", p.latency.Milliseconds()), "green"
			if best == "" || score < bestScore {
				best, bestScore = p.PublicKey, score
			}
		}
		seen[p.PublicKey] = true
		out = append(out, row{p.PublicKey, p.Name, state, tone, []string{l.text("地址  ", "Address  ") + p.Address, l.text("公钥  ", "Public key  ") + p.PublicKey, l.text("注册状态  ", "Registration status  ") + state,
			l.format("最近探测成功率  %.0f%%", "Recent probe success  %.0f%%", rate), l.format("稳定性代价  %.0f ms", "Stability cost  %.0f ms", score)}, nil})
	}
	for i := range out {
		if out[i].id == best {
			out[i].name = "★ " + out[i].name
		}
	}
	for _, p := range m.snapshot.peers {
		key := p.GetPublicKey()
		label := m.snapshot.config.GetWhitelist()[key]
		if seen[key] || !discoveryRole(label) {
			continue
		}
		out = append(out, row{key, strings.TrimSpace(strings.TrimPrefix(label, "@lighthouse:")), peerStatus(p.GetStatus()).render(l), "muted", renderLines(peerDetails(p), l), nil})
	}
	return out
}

func (m *terminal) serviceRows() []row {
	l := m.prefs.Language
	var rows []row
	if m.snapshot == nil {
		return nil
	}
	switch m.tabs[servicesPage] {
	case 0, 2:
		list := m.snapshot.published
		remote := m.tabs[servicesPage] == 2
		if remote {
			if m.inventory == nil {
				return nil
			}
			list = m.inventory.services
		}
		for _, s := range list {
			name, proto, addr := s.GetName(), strings.ToUpper(s.GetProto()), s.GetLAddr()
			choices := []choice{m.option("unpublish", []string{name}, true)}
			if remote {
				choices = []choice{m.option("open", []string{m.inventory.device, name}, false)}
			}
			rows = append(rows, row{name, peerName(s.GetNotice(), name), proto + "  " + addr, "blue", []string{l.text("服务  ", "Service  ") + name, l.text("协议  ", "Protocol  ") + proto, l.text("目标  ", "Target  ") + addr, l.text("备注  ", "Note  ") + value(s.GetNotice())}, choices})
		}
	case 1:
		for _, f := range m.snapshot.forwards {
			device := value(f.GetTargetPublicKey())
			if f.GetTargetPublicKey() == "" {
				device = f.GetTargetName()
			}
			direction := l.text("本机访问", "Local access")
			if !f.GetMaster() {
				direction = l.text("对端访问", "Peer access")
			}
			rows = append(rows, row{device + "/" + f.GetName(), peerName(f.GetNotice(), f.GetName()), strings.ToUpper(f.GetProto()) + "  " + f.GetLAddr(), "green",
				[]string{direction, l.text("连接  ", "Device  ") + device, l.text("映射  ", "Mapping  ") + f.GetName(), l.text("本地端  ", "Local endpoint  ") + f.GetLAddr(), l.text("远端  ", "Remote endpoint  ") + f.GetRAddr()},
				[]choice{m.option("close-forward", []string{device, f.GetName()}, true)}})
		}
	}
	return rows
}

func (m *terminal) nodeLabel(key string) string {
	l := m.prefs.Language
	if key == m.id.key {
		return peerName(m.id.name, key) + l.text("（本机）", " (local)")
	}
	if m.snapshot != nil {
		for _, p := range m.snapshot.peers {
			if p.GetPublicKey() == key {
				return peerName(p.GetName(), key)
			}
		}
		if label := m.snapshot.config.GetWhitelist()[key]; label != "" {
			return label
		}
	}
	return shortKey(key)
}

func (m *terminal) topologyRows() []row {
	l := m.prefs.Language
	nodes := m.topology.GetNodes()
	var out []row
	for _, key := range slices.Sorted(maps.Keys(nodes)) {
		node := nodes[key]
		neighbors := slices.Clone(node.GetPeers())
		slices.Sort(neighbors)
		details := append([]string{l.text("公钥  ", "Public key  ") + key}, natDetails(l, node.GetDiagnostic())...)
		details = append(details, "", l.format("关联节点 %d", "Neighbors: %d", len(neighbors)))
		for i, other := range neighbors {
			branch := "├─ "
			if i == len(neighbors)-1 {
				branch = "└─ "
			}
			via := l.text("直连", "Direct")
			if relay := node.GetRelay()[other]; relay != "" {
				via = l.format("经 %s 中继", "Relayed via %s", m.nodeLabel(relay))
			}
			details = append(details, branch+m.nodeLabel(other)+" · "+via)
		}
		out = append(out, row{key, m.nodeLabel(key), l.format("%d 条链路  %s", "Links: %d  %s", len(neighbors), value(node.GetDiagnostic().GetState())), "blue", details, nil})
	}
	slices.SortStableFunc(out, func(a, b row) int {
		if a.id == m.id.key && b.id != m.id.key {
			return -1
		}
		if b.id == m.id.key && a.id != m.id.key {
			return 1
		}
		return 0
	})
	return out
}

var approvalOptions = [...]struct {
	action  approvalAction
	title   message
	confirm bool
}{
	{approveOnce, tr("接受一次", "Accept once"), false},
	{approveAndTrust, tr("信任并接受", "Trust and accept"), true},
	{denyApproval, tr("拒绝", "Deny"), false},
	{blockTemporarily, tr("屏蔽五分钟", "Block for five minutes"), false},
	{blockPermanently, tr("永久拉黑", "Block permanently"), true},
}

func (m *terminal) approvalRows() []row {
	l := m.prefs.Language
	var out []row
	for id, e := range m.pending {
		remaining := time.Until(time.UnixMilli(e.GetExpiresAtUnixMs())).Round(time.Second)
		if remaining < 0 {
			continue
		}
		key := e.GetMeta()["pub_key"]
		details := []string{l.text("来源  ", "Source  ") + e.GetRemoteAddr(), l.text("公钥  ", "Public key  ") + key, l.text("剩余  ", "Time remaining  ") + remaining.String()}
		var choices []choice
		for _, option := range approvalOptions {
			label := option.title.render(l)
			choices = append(choices, choice{label, func() {
				if option.confirm {
					m.confirm(label, []string{key}, func() { m.approve(id, option.action, option.title) })
					return
				}
				m.approve(id, option.action, option.title)
			}})
		}
		out = append(out, row{id, peerName(e.GetMeta()["name"], key), remaining.String(), "orange", details, choices})
	}
	slices.SortFunc(out, func(a, b row) int {
		if n := m.pending[a.id].GetExpiresAtUnixMs() - m.pending[b.id].GetExpiresAtUnixMs(); n < 0 {
			return -1
		} else if n > 0 {
			return 1
		}
		return strings.Compare(a.id, b.id)
	})
	return out
}

func (m *terminal) languageRow() row {
	current := m.prefs.Language
	var options []choice
	for _, l := range []language{chinese, english} {
		label := l.name()
		if l == current {
			label += " ✓"
		}
		options = append(options, choice{label, func() {
			m.invoke("language", []string{string(l)}, true)
		}})
	}
	return row{id: "language", name: lookupCommand("language").title.render(current), info: current.name(), tone: "blue", choices: options}
}

func (m *terminal) settingsRows() []row {
	l := m.prefs.Language
	var cfg *pb.AppConfigDTO
	var ipv6 bool
	if m.snapshot != nil {
		cfg, ipv6 = m.snapshot.config, m.snapshot.ipv6
	}
	identity := value(m.id.name)
	if cfg.GetName() != "" {
		identity = cfg.GetName()
	}
	individual := []choice{m.option("rename", nil, false)}
	if m.id.key == "" {
		individual = []choice{m.option("init", nil, false)}
	}
	login := l.text("未验证", "Unverified")
	if m.accountChecking {
		login = l.text("验证中…", "Verifying…")
	} else if m.accountProblem.zh != "" || m.accountProblem.en != "" {
		login = l.text("验证失败", "Verification failed")
	} else if m.account != nil {
		login = m.account.Username
	}
	coreStatus := l.text("离线", "Offline")
	coreCommands := []choice{m.option("start", nil, true)}
	if m.client != nil {
		coreStatus = l.text("外部启动", "Externally managed")
		coreCommands = nil
		if m.host.owned() {
			coreStatus = l.text("终端管理", "Terminal-managed")
			coreCommands = []choice{m.option("restart", nil, true), m.option("stop", nil, true)}
		}
	}
	discovery := m.prefs.automaticDiscovery(m.host.dir) && !m.id.serve
	if m.prefs.Discovery == nil && !m.host.owned() {
		discovery = false
	}
	layout, theme := m.prefs.Layout, m.prefs.Theme
	switch layout {
	case "auto":
		layout = l.text("自动", "Auto")
	case "stack":
		layout = l.text("单栏", "Single column")
	case "grid":
		layout = l.text("网格", "Grid")
	}
	switch theme {
	case "dark":
		theme = l.text("深色", "Dark")
	case "light":
		theme = l.text("浅色", "Light")
	}
	updateStatus := "v" + m.version
	if m.jobs[checkUpdateCommand] {
		updateStatus = l.text("检查中…", "Checking…")
	}
	publicKey := m.id.key
	keyStatus := l.text("按 Enter 查看", "Enter to view")
	keyDetail := []string{publicKey}
	if !validKey(publicKey) {
		publicKey = ""
		keyStatus = l.text("暂无公钥", "Unavailable")
		keyDetail = []string{l.text("请在「本机身份」中创建身份，或用 --data-dir 打开已有身份的数据目录。", "Create an identity under Local identity, or use --data-dir to open an existing identity.")}
	}
	accountDetail := []string{l.text("激活 Key 在隐藏输入框录入。", "Enter the activation key in the hidden input form."), l.text("绑定后可启用官网发现与设备上报。", "Linking enables portal discovery and device reporting."), l.text("启动 TUI 时会自动验证已保存的绑定。", "Saved account bindings are verified automatically when the TUI starts.")}
	if m.accountChecking {
		accountDetail = append(accountDetail, l.text("正在检查官网账号和本机设备绑定…", "Checking the portal account and this device…"))
	} else if m.accountProblem.zh != "" || m.accountProblem.en != "" {
		accountDetail = append(accountDetail, l.text("上次验证失败：", "Last verification failed: ")+m.accountProblem.render(l), l.text("按 Enter 可重新验证。", "Press Enter to retry verification."))
	}
	return []row{
		m.languageRow(),
		{id: checkUpdateCommand, name: lookupCommand(checkUpdateCommand).title.render(l), info: updateStatus, tone: "blue", detail: []string{l.text("按 Enter 检查适用于当前系统和架构的 Gullix TUI 版本。", "Press Enter to check for a Gullix TUI release for your platform.")}},
		{"identity", l.text("本机身份", "Local identity"), identity, "blue", []string{l.text("设备名  ", "Device name  ") + identity, l.text("公钥  ", "Public key  ") + value(publicKey), l.text("数据目录  ", "Data directory  ") + m.host.dir}, individual},
		{id: "local-public-key", name: l.text("本机公钥", "Local public key"), info: keyStatus, tone: "blue", detail: keyDetail},
		{"core", l.text("核心进程", "Core process"), coreStatus, "blue", []string{l.text("控制接口  ", "Control interface  ") + value(m.id.address), value(m.problem.render(l)), l.text("核心日志  logs/core.log", "Core log  logs/core.log")}, coreCommands},
		{"account", l.text("账号绑定", "Account binding"), login, "blue", accountDetail, []choice{m.option("activate", nil, false), m.option("account", nil, true)}},
		{"tun", l.text("TUN 虚拟组网", "TUN virtual network"), onOffLabel(l, cfg.GetTunOn()), "muted", []string{l.text("已准入的设备默认获准组网。双方都需开启 TUN。", "Admitted devices can join by default. Both devices must enable TUN."), l.text("需以管理员身份启动核心，Windows 需要对应架构 Wintun。", "Start the core with elevated privileges. On Windows, use Wintun for your architecture.")}, []choice{m.option("tun-mode", []string{onOffValue(!cfg.GetTunOn())}, true)}},
		{id: "forward-blocklist", name: lookupCommand("forward-blocklist").title.render(l), tone: "muted", detail: []string{l.text("阻止所有设备通过服务转发访问列出的目标 IP 或网段。", "Block service forwarding to these destination IP addresses or CIDR ranges for all peers.")}},
		{"ipv6", l.text("IPv6 发现优先", "Prefer IPv6 discovery"), onOffLabel(l, ipv6), "muted", []string{l.text("优先尝试可用的 IPv6 发现路径。", "Try available IPv6 discovery routes first.")}, []choice{m.option("ipv6", []string{onOffValue(!ipv6)}, true)}},
		{"discovery", l.text("自动灯塔发现", "Automatic lighthouse discovery"), onOffLabel(l, discovery), "muted", []string{l.text("自动探测候选灯塔和本机注册状态。", "Probe candidate lighthouses and local registration automatically."), l.text("设备 → 灯塔可添加固定公钥的自定义灯塔。", "Use Devices → Lighthouses to add a custom lighthouse with a pinned key.")}, []choice{m.option("discovery", []string{onOffValue(!discovery)}, true), m.option("lighthouse", nil, false)}},
		{"auto", l.text("启动终端时启动核心", "Start core with terminal"), onOffLabel(l, m.prefs.AutoStart), "muted", nil, []choice{m.option("autostart", []string{onOffValue(!m.prefs.AutoStart)}, true)}},
		{"overview", l.text("总览布局", "Overview layout"), layout, "muted", []string{l.text("切换单双栏、调整卡片尺寸、重新排序和隐藏卡片。", "Change columns, resize and reorder cards, or hide them.")}, []choice{m.option("overview", nil, false), m.option("layout", nil, false), m.option("card-size", nil, false), m.option("overview-reset", nil, true)}},
		{"theme", l.text("界面配色", "Terminal theme"), theme, "muted", nil, []choice{m.option("theme", nil, false)}},
	}
}
