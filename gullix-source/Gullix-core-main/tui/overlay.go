package tui

import (
	"fmt"
	"slices"
	"strings"
	"unicode"

	"github.com/gdamore/tcell/v2"
)

const maxInputRunes = 512

type overlay struct {
	kind, title, problem  string
	lines                 []string
	choices               []choice
	cmd                   *command
	values                []string
	index, cursor, offset int
	text                  string
	accept                func()
}

func (m *terminal) commandPalette() {
	m.overlay = &overlay{kind: "command", title: m.prefs.Language.text("命令面板", "Command palette")}
}
func (m *terminal) filterBox() {
	text := m.filters[m.page]
	m.overlay = &overlay{kind: "filter", title: m.prefs.Language.text("筛选 · ", "Filter · ") + pageNames[m.page].render(m.prefs.Language), text: text, cursor: len([]rune(text))}
}
func (m *terminal) help() {
	l := m.prefs.Language
	m.showText(l.text("Gullix 快捷键", "Gullix keyboard shortcuts"), []string{
		l.text("1–8  切换总览、设备、服务、拓扑、审批、活动、设置与路由", "1–8  Switch between Overview, Devices, Services, Topology, Approvals, Activity, Settings and Routes"),
		l.text("↑↓ / j k  移动     PgUp / PgDn  翻页     Enter  查看或操作", "↑↓ / j k  Move     PgUp / PgDn  Page     Enter  View or act"),
		l.text("Tab / Shift+Tab  切换设备和服务的子页", "Tab / Shift+Tab  Switch between device or service tabs"),
		l.text("a  新建或连接     f  筛选     r / Ctrl+R  刷新", "a  Add or connect     f  Filter     r / Ctrl+R  Refresh"),
		l.text(": 或 /  打开命令面板     F1 / ?  帮助     q / Ctrl+C  退出", ": or /  Open commands     F1 / ?  Help     q / Ctrl+C  Quit"),
		l.text("表单可用 Tab 切换项目、Ctrl+U 清空、Esc 取消。", "In forms, use Tab to move, Ctrl+U to clear and Esc to cancel."),
		l.text("命令可直接执行，例如 :connect [::1]:5502、:map。", "Run commands directly, such as :connect [::1]:5502 or :map."),
		l.text("包含空格的参数可用引号包裹。账号激活使用隐藏表单。", "Quote arguments containing spaces. Use the hidden form for account activation."),
		l.text("使用 --data-dir DIR 可附加到其他本机 Gullix 身份。", "Use --data-dir DIR to select a different local Gullix identity."),
		l.text("按 7 打开设置并选择界面语言，也可以运行 :language en 或 :language zh-CN。", "Open Settings with 7 and choose Interface language, or run :language en or :language zh-CN."),
	})
}
func (m *terminal) showText(title string, lines []string) {
	m.overlay = &overlay{kind: "text", title: title, lines: lines}
}
func (m *terminal) choose(r row) {
	if r.id == checkUpdateCommand || r.id == "forward-blocklist" {
		m.invoke(r.id, nil, true)
		return
	}
	if len(r.choices) == 0 {
		m.showText(r.name, r.detail)
		return
	}
	items := slices.Clone(r.choices)
	if len(r.detail) > 0 {
		items = append(items, choice{m.prefs.Language.text("查看详情", "View details"), func() { m.showText(r.name, r.detail) }})
	}
	m.overlay = &overlay{kind: "menu", title: r.name, choices: items}
}
func (m *terminal) confirm(title string, values []string, run func()) {
	m.overlay = &overlay{kind: "confirm", title: title, lines: append([]string{m.prefs.Language.text("确认执行以下操作？", "Confirm this operation?")}, values...), accept: run}
}
func (m *terminal) form(cmd *command, values []string) {
	o := &overlay{kind: "form", title: cmd.title.render(m.prefs.Language), cmd: cmd, values: make([]string, len(cmd.fields))}
	for i, f := range cmd.fields {
		o.values[i] = f.initial
	}
	copy(o.values, values)
	o.index = min(len(values), len(cmd.fields)-1)
	o.cursor = len([]rune(o.values[o.index]))
	m.overlay = o
}
func (o *overlay) matches(l language) []command {
	parts := strings.Fields(strings.TrimLeft(strings.TrimSpace(o.text), "/:"))
	if len(parts) == 0 {
		return commands
	}
	if len(parts) > 1 {
		return nil
	}
	query := strings.ToLower(parts[0])
	var out []command
	for _, c := range commands {
		if strings.Contains(c.name, query) || strings.Contains(strings.ToLower(c.title.render(l)), query) {
			out = append(out, c)
		}
	}
	return out
}

func (m *terminal) handleOverlay(key *tcell.EventKey) {
	o := m.overlay
	if key.Key() == tcell.KeyEsc && !m.pasting {
		m.overlay = nil
		return
	}
	if m.pasting && o.kind != "form" && o.kind != "filter" && o.kind != "command" {
		return
	}
	switch o.kind {
	case "confirm":
		if key.Key() == tcell.KeyEnter {
			m.overlay = nil
			o.accept()
		}
	case "text":
		switch key.Key() {
		case tcell.KeyEnter:
			m.overlay = nil
		case tcell.KeyUp:
			o.offset = max(0, o.offset-1)
		case tcell.KeyDown:
			o.offset++
		case tcell.KeyPgUp:
			o.offset = max(0, o.offset-8)
		case tcell.KeyPgDn:
			o.offset += 8
		}
	case "menu":
		switch key.Key() {
		case tcell.KeyUp:
			o.index = max(0, o.index-1)
		case tcell.KeyDown:
			o.index = min(len(o.choices)-1, o.index+1)
		case tcell.KeyHome:
			o.index = 0
		case tcell.KeyEnd:
			o.index = len(o.choices) - 1
		case tcell.KeyEnter:
			m.overlay = nil
			o.choices[o.index].run()
		}
	case "form":
		m.handleForm(o, key)
	case "command":
		m.handleCommand(o, key)
	case "filter":
		if key.Key() == tcell.KeyEnter && !m.pasting {
			m.setFilter(strings.TrimSpace(o.text))
			m.overlay = nil
			return
		}
		o.text, o.cursor = edit(o.text, o.cursor, key, m.pasting, maxInputRunes)
	}
}

func (m *terminal) handleForm(o *overlay, key *tcell.EventKey) {
	step := func(i int) { o.problem = ""; o.index = i; o.cursor = len([]rune(o.values[i])) }
	if !m.pasting {
		switch key.Key() {
		case tcell.KeyBacktab, tcell.KeyUp:
			step((o.index + len(o.values) - 1) % len(o.values))
			return
		case tcell.KeyTab, tcell.KeyDown:
			step((o.index + 1) % len(o.values))
			return
		case tcell.KeyEnter:
			if !o.cmd.fields[o.index].optional && strings.TrimSpace(o.values[o.index]) == "" {
				o.problem = m.prefs.Language.text("请填写此项", "This field is required")
				return
			}
			if o.index < len(o.values)-1 {
				step(o.index + 1)
				return
			}
			for i, f := range o.cmd.fields {
				o.values[i] = strings.TrimSpace(o.values[i])
				if !f.optional && o.values[i] == "" {
					step(i)
					o.problem = m.prefs.Language.text("请填写此项", "This field is required")
					return
				}
			}
			m.overlay = nil
			m.invoke(o.cmd.name, o.values, true)
			return
		}
	}
	o.problem = ""
	limit := maxInputRunes
	if o.cmd.fields[o.index].longInput {
		limit = 0
	}
	o.values[o.index], o.cursor = edit(o.values[o.index], o.cursor, key, m.pasting, limit)
}

func (m *terminal) handleCommand(o *overlay, key *tcell.EventKey) {
	if !m.pasting {
		matches := o.matches(m.prefs.Language)
		switch key.Key() {
		case tcell.KeyUp:
			o.index = max(0, o.index-1)
			return
		case tcell.KeyDown:
			o.index = max(0, min(len(matches)-1, o.index+1))
			return
		case tcell.KeyTab:
			if len(matches) > 0 {
				o.text = matches[o.index].name
				o.cursor = len(o.text)
				o.index = 0
			}
			return
		case tcell.KeyEnter:
			m.overlay = nil
			if len(matches) > 0 && (strings.TrimSpace(o.text) == "" || lookupCommand(strings.TrimSpace(o.text)) == nil) {
				m.invoke(matches[o.index].name, nil, false)
				return
			}
			if err := m.parseCommand(o.text); err != nil {
				o.problem = rpcMessage(err).render(m.prefs.Language)
				m.overlay = o
			}
			return
		}
	}
	o.problem = ""
	old := o.text
	o.text, o.cursor = edit(o.text, o.cursor, key, m.pasting, maxInputRunes)
	if old != o.text {
		o.index, o.offset = 0, 0
	}
}

func edit(text string, cursor int, key *tcell.EventKey, pasting bool, limit int) (string, int) {
	runes := []rune(text)
	cursor = min(cursor, len(runes))
	if pasting && key.Key() != tcell.KeyRune {
		return text, cursor
	}
	switch key.Key() {
	case tcell.KeyLeft:
		cursor = max(0, cursor-1)
	case tcell.KeyRight:
		cursor = min(len(runes), cursor+1)
	case tcell.KeyHome, tcell.KeyCtrlA:
		cursor = 0
	case tcell.KeyEnd, tcell.KeyCtrlE:
		cursor = len(runes)
	case tcell.KeyBackspace, tcell.KeyBackspace2:
		if cursor > 0 {
			runes = slices.Delete(runes, cursor-1, cursor)
			cursor--
		}
	case tcell.KeyDelete:
		if cursor < len(runes) {
			runes = slices.Delete(runes, cursor, cursor+1)
		}
	case tcell.KeyCtrlU:
		return "", 0
	case tcell.KeyRune:
		r := key.Rune()
		if !unicode.IsControl(r) && (limit == 0 || len(runes) < limit) {
			runes = slices.Insert(runes, cursor, r)
			cursor++
		}
	}
	return string(runes), cursor
}

func maskCommand(text string) string {
	word, rest, hasArg := strings.Cut(strings.TrimLeft(text, " /:"), " ")
	if word == "activate" && hasArg {
		return strings.Repeat(" ", len([]rune(text))-len([]rune(strings.TrimLeft(text, " /:")))) + "activate " + strings.Repeat("•", len([]rune(rest)))
	}
	return text
}

func (o *overlay) draw(c canvas, l language) {
	w := min(c.w-4, 86)
	h := min(c.h-6, 20)
	if o.kind == "filter" || o.kind == "confirm" || o.kind == "form" {
		h = min(h, 10)
	}
	x, y := (c.w-w)/2, (c.h-h)/2
	box := rect{x, y, w, h}
	c.fill(box, c.p.popup)
	c.text(x+2, y+1, w-4, c.p.accent.Bold(true), o.title)
	c.text(x+2, y+2, w-4, c.p.muted, strings.Repeat("─", w-4))
	if o.problem != "" {
		c.text(x+2, y+h-3, w-4, c.p.warning, o.problem)
	}
	footer := l.text("Enter  确认    Esc  返回", "Enter Confirm    Esc Back")
	switch o.kind {
	case "form":
		f := o.cmd.fields[o.index]
		c.paragraphs(rect{x + 2, y + 3, w - 4, 2}, []string{fmt.Sprintf("%d/%d  %s", o.index+1, len(o.cmd.fields), f.label.render(l))}, c.p.popup, 0)
		text := o.values[o.index]
		if f.secret {
			text = strings.Repeat("•", len([]rune(text)))
		}
		c.input(x+2, y+5, w-4, text, o.cursor)
		footer = l.text("Enter  下一项或执行   Tab  切换   Ctrl+U 清空   Esc  返回", "Enter Next or run   Tab Switch   Ctrl+U Clear   Esc Back")
	case "filter":
		c.input(x+2, y+4, w-4, o.text, o.cursor)
	case "command":
		c.input(x+2, y+3, w-4, maskCommand(o.text), o.cursor)
		matches := o.matches(l)
		o.drawChoices(c, rect{x + 2, y + 5, w - 4, h - 8}, len(matches), func(i int) string { return fmt.Sprintf("%-17s %s", matches[i].name, matches[i].title.render(l)) })
		footer = l.text("↑↓  选择   Tab  补全   Enter  打开或执行   Esc  返回", "↑↓ Select   Tab Complete   Enter Open or run   Esc Back")
	case "menu":
		o.drawChoices(c, rect{x + 2, y + 3, w - 4, h - 5}, len(o.choices), func(i int) string { return o.choices[i].label })
	case "confirm":
		c.paragraphs(rect{x + 2, y + 3, w - 4, h - 5}, o.lines, c.p.popup, 0)
	case "text":
		count := c.paragraphs(rect{x + 2, y + 3, w - 4, h - 5}, o.lines, c.p.popup, o.offset)
		if count == 0 {
			o.offset = 0
		}
		o.offset = min(o.offset, max(0, count-(h-5)))
		footer = l.text("↑↓ / PgUp PgDn  滚动   Enter / Esc  返回", "↑↓ / PgUp PgDn Scroll   Enter / Esc Back")
	}
	c.text(x+2, y+h-2, w-4, c.p.muted, footer)
}

func (o *overlay) drawChoices(c canvas, b rect, total int, label func(int) string) {
	if total == 0 || b.h <= 0 {
		return
	}
	o.index = min(o.index, total-1)
	o.offset = min(max(0, total-b.h), min(o.index, max(o.offset, o.index-b.h+1)))
	for i := o.offset; i < min(total, o.offset+b.h); i++ {
		style, prefix := c.p.popup, "  "
		if i == o.index {
			style, prefix = c.p.selected, "› "
		}
		c.fill(rect{b.x, b.y + i - o.offset, b.w, 1}, style)
		c.text(b.x, b.y+i-o.offset, b.w, style, prefix+label(i))
	}
}
