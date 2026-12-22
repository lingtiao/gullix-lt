package tun

import (
	"fmt"
	"math/bits"
	"net/netip"
	"runtime"
	"sort"
	"strconv"
	"strings"
)

const (
	// TunDirectOverlayCIDR is the overlay network used by Gullix TUN peers.
	TunDirectOverlayCIDR = "10.240.0.0/16"

	TunDirectRuleNameTCP    = "Gullix-TUN-Direct-TCP"
	TunDirectRuleNameUDP    = "Gullix-TUN-Direct-UDP"
	TunDirectRuleNameICMPv4 = "Gullix-TUN-Direct-ICMPv4"

	TunDirectRuleDisplayTCP    = "Gullix TUN Direct TCP"
	TunDirectRuleDisplayUDP    = "Gullix TUN Direct UDP"
	TunDirectRuleDisplayICMPv4 = "Gullix TUN Direct ICMPv4"

	TunDirectRuleDescription = "Managed by Gullix: allow inbound traffic from Gullix TUN overlay peers (10.240.0.0/16) only. Removed when TUN closes."

	tunDirectRuleLocalPort = "Any"
	tunDirectRuleProfile   = "Any"
	tunDirectRuleDirection = "Inbound"
	tunDirectRuleAction    = "Allow"
	tunDirectRuleProgram   = "Any"
	tunDirectRuleEdgeBlock = "Block"

	tunDirectMaxListeners = 64
)

// TunDirectRuleSpec describes one product-owned Windows Firewall rule.
type TunDirectRuleSpec struct {
	Name                string
	DisplayName         string
	Protocol            string
	LocalPort           string
	RemoteAddress       string
	Profile             string
	Direction           string
	Action              string
	Program             string
	EdgeTraversalPolicy string
	Enabled             bool
}

// TunDirectRuleState is the evaluated state of one owned rule.
type TunDirectRuleState struct {
	Name          string
	DisplayName   string
	Protocol      string
	LocalPort     string
	RemoteAddress string
	State         string
	Detail        string
	Exists        bool
	Enabled       bool
	Matches       bool
}

// TunDirectBlockConflict describes a third-party inbound Block rule that
// overrides our inbound Allow rules for overlay traffic.
type TunDirectBlockConflict struct {
	Name          string
	DisplayName   string
	Program       string
	Protocol      string
	LocalPort     string
	RemoteAddress string
	Profile       string
	Detail        string
	Enabled       bool
}

// TunDirectListener is a grouped local listening socket.
type TunDirectListener struct {
	Protocol     string
	Address      string
	ProcessName  string
	Port         uint32
	ProcessID    uint32
	LoopbackOnly bool
}

// TunDirectDiagnostics is the local OS-side diagnostic snapshot.
type TunDirectDiagnostics struct {
	Platform          string
	Supported         bool
	RuleState         string
	RuleDetail        string
	Rules             []TunDirectRuleState
	BlockConflicts    []TunDirectBlockConflict
	LoopbackListeners []TunDirectListener
	ExposedListeners  []TunDirectListener
}

// TunDirectRepairResult is returned by RepairTunDirect.
type TunDirectRepairResult struct {
	DisabledBlockRules []string
	Diagnostics        TunDirectDiagnostics
}

// TunDirectStatusSummary is the pure overall-state composition of diagnostics.
type TunDirectStatusSummary struct {
	State      string
	RuleState  string
	RuleDetail string
	Summary    string
}

// TunDirectRuleRecord is one parsed RULE line from the diagnose script.
type TunDirectRuleRecord struct {
	Name                string
	Exists              bool
	Enabled             bool
	Direction           string
	Action              string
	Profile             string
	Protocol            string
	LocalPort           string
	RemoteAddress       string
	LocalAddress        string
	Program             string
	EdgeTraversalPolicy string
}

// TunDirectBlockRecord is one parsed BLOCK line from the diagnose script.
type TunDirectBlockRecord struct {
	Name          string
	DisplayName   string
	Enabled       bool
	Program       string
	Protocol      string
	LocalPort     string
	RemoteAddress string
	Profile       string
}

// TunDirectListenerRecord is one parsed LISTEN line from the diagnose script.
type TunDirectListenerRecord struct {
	Protocol    string
	Address     string
	Port        uint32
	PID         uint32
	ProcessName string
}

// TunDirectRuleSpecs returns the three product-owned rule specifications.
func TunDirectRuleSpecs() []TunDirectRuleSpec {
	return []TunDirectRuleSpec{
		{
			Name: TunDirectRuleNameTCP, DisplayName: TunDirectRuleDisplayTCP, Protocol: "TCP",
			LocalPort: tunDirectRuleLocalPort, RemoteAddress: TunDirectOverlayCIDR, Profile: tunDirectRuleProfile,
			Direction: tunDirectRuleDirection, Action: tunDirectRuleAction, Program: tunDirectRuleProgram,
			EdgeTraversalPolicy: tunDirectRuleEdgeBlock, Enabled: true,
		},
		{
			Name: TunDirectRuleNameUDP, DisplayName: TunDirectRuleDisplayUDP, Protocol: "UDP",
			LocalPort: tunDirectRuleLocalPort, RemoteAddress: TunDirectOverlayCIDR, Profile: tunDirectRuleProfile,
			Direction: tunDirectRuleDirection, Action: tunDirectRuleAction, Program: tunDirectRuleProgram,
			EdgeTraversalPolicy: tunDirectRuleEdgeBlock, Enabled: true,
		},
		{
			Name: TunDirectRuleNameICMPv4, DisplayName: TunDirectRuleDisplayICMPv4, Protocol: "ICMPv4",
			LocalPort: tunDirectRuleLocalPort, RemoteAddress: TunDirectOverlayCIDR, Profile: tunDirectRuleProfile,
			Direction: tunDirectRuleDirection, Action: tunDirectRuleAction, Program: tunDirectRuleProgram,
			EdgeTraversalPolicy: tunDirectRuleEdgeBlock, Enabled: true,
		},
	}
}

func psSingleQuoted(value string) string {
	return "'" + strings.ReplaceAll(value, "'", "''") + "'"
}

const tunDirectPSScriptPrologue = `$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$OutputEncoding = [System.Text.Encoding]::UTF8
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { $null = $_ }
$sep = [char]9
`

const tunDirectPSCleanHelpers = `function Clean-Value($v) {
  if ($null -eq $v) { return '' }
  return (([string]$v) -replace '\s+', ' ').Trim()
}
function Join-Values($v) {
  if ($null -eq $v) { return '' }
  $items = @($v | ForEach-Object { Clean-Value $_ })
  return ($items -join ',')
}
`

// BuildTunDirectEnsureScript returns the PowerShell script that creates or
// repairs the three product-owned PersistentStore allow rules.
func BuildTunDirectEnsureScript() string {
	var b strings.Builder
	b.WriteString(tunDirectPSScriptPrologue)
	b.WriteString(tunDirectPSCleanHelpers)
	b.WriteString(`function Test-OverlayRemote($values) {
  $items = @($values | ForEach-Object { ([string]$_).Trim() })
  if ($items.Count -ne 1) { return $false }
  switch ($items[0]) {
    '10.240.0.0/16' { return $true }
    '10.240.0.0/255.255.0.0' { return $true }
    '10.240.0.0-10.240.255.255' { return $true }
  }
  return $false
}
function Test-OwnedRule($r, [string]$protocol) {
  if ([string]$r.Enabled -ne 'True') { return $false }
  if ([string]$r.Direction -ne 'Inbound') { return $false }
  if ([string]$r.Action -ne 'Allow') { return $false }
  if ((Join-Values $r.Profile) -ne 'Any') { return $false }
  if ([string]$r.EdgeTraversalPolicy -ne 'Block') { return $false }
  $pf = $r | Get-NetFirewallPortFilter
  if ((([string]$pf.Protocol).Trim().ToUpperInvariant()) -ne $protocol.ToUpperInvariant()) { return $false }
  if ((Join-Values $pf.LocalPort) -ne 'Any') { return $false }
  $af = $r | Get-NetFirewallAddressFilter
  if (-not (Test-OverlayRemote @($af.RemoteAddress))) { return $false }
  $apf = $r | Get-NetFirewallApplicationFilter
  if ((Join-Values $apf.Program) -ne 'Any') { return $false }
  return $true
}
$description = '`)
	b.WriteString(TunDirectRuleDescription)
	b.WriteString(`'
$specs = @(
  @{ Name = 'Gullix-TUN-Direct-TCP'; DisplayName = 'Gullix TUN Direct TCP'; Protocol = 'TCP' },
  @{ Name = 'Gullix-TUN-Direct-UDP'; DisplayName = 'Gullix TUN Direct UDP'; Protocol = 'UDP' },
  @{ Name = 'Gullix-TUN-Direct-ICMPv4'; DisplayName = 'Gullix TUN Direct ICMPv4'; Protocol = 'ICMPv4' }
)
foreach ($spec in $specs) {
  $name = [string]$spec.Name
  $existing = Get-NetFirewallRule -PolicyStore PersistentStore -Name $name -ErrorAction SilentlyContinue
  if ($null -ne $existing) {
    if (Test-OwnedRule $existing ([string]$spec.Protocol)) {
      Write-Output (@('RULE', $name, 'unchanged') -join $sep)
      continue
    }
    Remove-NetFirewallRule -PolicyStore PersistentStore -Name $name -ErrorAction Stop
    New-NetFirewallRule -PolicyStore PersistentStore -Name $name -DisplayName ([string]$spec.DisplayName) -Description $description -Direction Inbound -Action Allow -Enabled True -Profile Any -Protocol ([string]$spec.Protocol) -LocalPort Any -RemoteAddress 10.240.0.0/16 -LocalAddress Any -Program Any -EdgeTraversalPolicy Block | Out-Null
    Write-Output (@('RULE', $name, 'repaired') -join $sep)
  } else {
    New-NetFirewallRule -PolicyStore PersistentStore -Name $name -DisplayName ([string]$spec.DisplayName) -Description $description -Direction Inbound -Action Allow -Enabled True -Profile Any -Protocol ([string]$spec.Protocol) -LocalPort Any -RemoteAddress 10.240.0.0/16 -LocalAddress Any -Program Any -EdgeTraversalPolicy Block | Out-Null
    Write-Output (@('RULE', $name, 'created') -join $sep)
  }
}
`)
	return b.String()
}

// BuildTunDirectRemoveScript returns the PowerShell script that removes only
// the product-owned PersistentStore rules, ignoring missing ones.
func BuildTunDirectRemoveScript() string {
	var b strings.Builder
	b.WriteString(tunDirectPSScriptPrologue)
	b.WriteString(`$owned = @('Gullix-TUN-Direct-TCP', 'Gullix-TUN-Direct-UDP', 'Gullix-TUN-Direct-ICMPv4')
foreach ($name in $owned) {
  $existing = Get-NetFirewallRule -PolicyStore PersistentStore -Name $name -ErrorAction SilentlyContinue
  if ($null -eq $existing) {
    Write-Output (@('REMOVE', $name, 'absent') -join $sep)
    continue
  }
  Remove-NetFirewallRule -PolicyStore PersistentStore -Name $name -ErrorAction Stop
  Write-Output (@('REMOVE', $name, 'removed') -join $sep)
}
`)
	return b.String()
}

// BuildTunDirectDiagnoseScript returns the PowerShell script that emits RULE,
// BLOCK and LISTEN TSV records for local diagnostics.
func BuildTunDirectDiagnoseScript() string {
	var b strings.Builder
	b.WriteString(tunDirectPSScriptPrologue)
	b.WriteString(tunDirectPSCleanHelpers)
	b.WriteString(`$owned = @('Gullix-TUN-Direct-TCP', 'Gullix-TUN-Direct-UDP', 'Gullix-TUN-Direct-ICMPv4')
foreach ($name in $owned) {
  $r = Get-NetFirewallRule -PolicyStore PersistentStore -Name $name -ErrorAction SilentlyContinue
  if ($null -eq $r) {
    $fields = @('RULE', $name, 'False', '', '', '', '', '', '', '', '', '', '')
    Write-Output (($fields | ForEach-Object { Clean-Value $_ }) -join $sep)
    continue
  }
  $pf = $r | Get-NetFirewallPortFilter
  $af = $r | Get-NetFirewallAddressFilter
  $apf = $r | Get-NetFirewallApplicationFilter
  $fields = @('RULE', $name, 'True', [string]$r.Enabled, [string]$r.Direction, [string]$r.Action, (Join-Values $r.Profile), (Join-Values $pf.Protocol), (Join-Values $pf.LocalPort), (Join-Values $af.RemoteAddress), (Join-Values $af.LocalAddress), (Join-Values $apf.Program), [string]$r.EdgeTraversalPolicy)
  Write-Output (($fields | ForEach-Object { Clean-Value $_ }) -join $sep)
}
$blockRules = @(Get-NetFirewallRule -PolicyStore PersistentStore -Direction Inbound -Action Block -Enabled True -ErrorAction Stop)
foreach ($r in $blockRules) {
  $pf = $r | Get-NetFirewallPortFilter
  $af = $r | Get-NetFirewallAddressFilter
  $apf = $r | Get-NetFirewallApplicationFilter
  $fields = @('BLOCK', [string]$r.Name, [string]$r.DisplayName, [string]$r.Enabled, (Join-Values $apf.Program), (Join-Values $pf.Protocol), (Join-Values $pf.LocalPort), (Join-Values $af.RemoteAddress), (Join-Values $r.Profile))
  Write-Output (($fields | ForEach-Object { Clean-Value $_ }) -join $sep)
}
$procs = @{}
Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
  try { $procs[[int]$_.Id] = [string]$_.ProcessName } catch { $null = $_ }
}
foreach ($conn in @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue)) {
  $ownerPid = 0
  [void][int]::TryParse([string]$conn.OwningProcess, [ref]$ownerPid)
  $procName = ''
  if ($procs.ContainsKey($ownerPid)) { $procName = [string]$procs[$ownerPid] }
  $fields = @('LISTEN', 'TCP', [string]$conn.LocalAddress, [string]$conn.LocalPort, [string]$conn.OwningProcess, $procName)
  Write-Output (($fields | ForEach-Object { Clean-Value $_ }) -join $sep)
}
foreach ($ep in @(Get-NetUDPEndpoint -ErrorAction SilentlyContinue)) {
  $ownerPid = 0
  [void][int]::TryParse([string]$ep.OwningProcess, [ref]$ownerPid)
  $procName = ''
  if ($procs.ContainsKey($ownerPid)) { $procName = [string]$procs[$ownerPid] }
  $fields = @('LISTEN', 'UDP', [string]$ep.LocalAddress, [string]$ep.LocalPort, [string]$ep.OwningProcess, $procName)
  Write-Output (($fields | ForEach-Object { Clean-Value $_ }) -join $sep)
}
`)
	return b.String()
}

// BuildTunDirectDisableBlockScript returns a PowerShell script that disables
// exactly the validated user Block rules and never deletes them.
func BuildTunDirectDisableBlockScript(names []string) string {
	var b strings.Builder
	b.WriteString(tunDirectPSScriptPrologue)
	for _, name := range names {
		quoted := psSingleQuoted(name)
		b.WriteString("$rule = Get-NetFirewallRule -PolicyStore PersistentStore -Name ")
		b.WriteString(quoted)
		b.WriteString(" -ErrorAction SilentlyContinue\n")
		b.WriteString("if ($null -ne $rule) {\n")
		b.WriteString("  Set-NetFirewallRule -PolicyStore PersistentStore -Name ")
		b.WriteString(quoted)
		b.WriteString(" -Enabled False -ErrorAction Stop\n")
		b.WriteString("  Write-Output (@('DISABLED', ")
		b.WriteString(quoted)
		b.WriteString(") -join $sep)\n")
		b.WriteString("}\n")
	}
	return b.String()
}

func splitCommaTokens(raw string) []string {
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, part := range parts {
		if token := strings.TrimSpace(part); token != "" {
			out = append(out, token)
		}
	}
	return out
}

func parseTunDirectBool(raw string) bool {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "true", "1", "yes", "enabled":
		return true
	}
	return false
}

func parseTunDirectUint32(raw string) uint32 {
	v, err := strconv.ParseUint(strings.TrimSpace(raw), 10, 32)
	if err != nil {
		return 0
	}
	return uint32(v)
}

func tsvField(fields []string, index int) string {
	if index < 0 || index >= len(fields) {
		return ""
	}
	return fields[index]
}

// ParseTunDirectDiagnoseOutput parses the TSV output of the diagnose script.
// It tolerates CRLF line endings, blank fields and missing trailing columns.
func ParseTunDirectDiagnoseOutput(output string) ([]TunDirectRuleRecord, []TunDirectBlockRecord, []TunDirectListenerRecord) {
	var rules []TunDirectRuleRecord
	var blocks []TunDirectBlockRecord
	var listeners []TunDirectListenerRecord

	normalized := strings.ReplaceAll(output, "\r\n", "\n")
	normalized = strings.ReplaceAll(normalized, "\r", "\n")
	for _, rawLine := range strings.Split(normalized, "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		fields := strings.Split(line, "\t")
		for i := range fields {
			fields[i] = strings.TrimSpace(fields[i])
		}
		switch fields[0] {
		case "RULE":
			name := tsvField(fields, 1)
			if name == "" {
				continue
			}
			rules = append(rules, TunDirectRuleRecord{
				Name:                name,
				Exists:              parseTunDirectBool(tsvField(fields, 2)),
				Enabled:             parseTunDirectBool(tsvField(fields, 3)),
				Direction:           tsvField(fields, 4),
				Action:              tsvField(fields, 5),
				Profile:             tsvField(fields, 6),
				Protocol:            tsvField(fields, 7),
				LocalPort:           tsvField(fields, 8),
				RemoteAddress:       tsvField(fields, 9),
				LocalAddress:        tsvField(fields, 10),
				Program:             tsvField(fields, 11),
				EdgeTraversalPolicy: tsvField(fields, 12),
			})
		case "BLOCK":
			name := tsvField(fields, 1)
			if name == "" {
				continue
			}
			blocks = append(blocks, TunDirectBlockRecord{
				Name:          name,
				DisplayName:   tsvField(fields, 2),
				Enabled:       parseTunDirectBool(tsvField(fields, 3)),
				Program:       tsvField(fields, 4),
				Protocol:      tsvField(fields, 5),
				LocalPort:     tsvField(fields, 6),
				RemoteAddress: tsvField(fields, 7),
				Profile:       tsvField(fields, 8),
			})
		case "LISTEN":
			address := tsvField(fields, 2)
			port := parseTunDirectUint32(tsvField(fields, 3))
			if address == "" && port == 0 {
				continue
			}
			listeners = append(listeners, TunDirectListenerRecord{
				Protocol:    strings.ToUpper(tsvField(fields, 1)),
				Address:     address,
				Port:        port,
				PID:         parseTunDirectUint32(tsvField(fields, 4)),
				ProcessName: tsvField(fields, 5),
			})
		}
	}
	return rules, blocks, listeners
}

func parseIPv4Uint32(raw string) (uint32, bool) {
	addr, err := netip.ParseAddr(strings.TrimSpace(raw))
	if err != nil || !addr.Is4() {
		return 0, false
	}
	b := addr.As4()
	return uint32(b[0])<<24 | uint32(b[1])<<16 | uint32(b[2])<<8 | uint32(b[3]), true
}

func parseAddressPrefix(raw string) (netip.Prefix, bool) {
	t := strings.TrimSpace(raw)
	slash := strings.LastIndex(t, "/")
	if slash <= 0 || slash == len(t)-1 {
		return netip.Prefix{}, false
	}
	addrPart := strings.TrimSpace(t[:slash])
	maskPart := strings.TrimSpace(t[slash+1:])
	addr, err := netip.ParseAddr(addrPart)
	if err != nil {
		return netip.Prefix{}, false
	}
	if strings.Contains(maskPart, ".") {
		if !addr.Is4() {
			return netip.Prefix{}, false
		}
		maskAddr, err := netip.ParseAddr(maskPart)
		if err != nil || !maskAddr.Is4() {
			return netip.Prefix{}, false
		}
		b := maskAddr.As4()
		mask := uint32(b[0])<<24 | uint32(b[1])<<16 | uint32(b[2])<<8 | uint32(b[3])
		inverted := ^mask
		if inverted != 0 && inverted&(inverted+1) != 0 {
			return netip.Prefix{}, false
		}
		prefixLen := bits.LeadingZeros32(inverted)
		prefix, err := addr.Prefix(prefixLen)
		if err != nil {
			return netip.Prefix{}, false
		}
		return prefix.Masked(), true
	}
	prefixLen, err := strconv.Atoi(maskPart)
	if err != nil {
		return netip.Prefix{}, false
	}
	prefix, err := addr.Prefix(prefixLen)
	if err != nil {
		return netip.Prefix{}, false
	}
	return prefix.Masked(), true
}

func parseIPv4RangeSpan(raw string) (uint32, uint32, bool) {
	parts := strings.Split(strings.TrimSpace(raw), "-")
	if len(parts) != 2 {
		return 0, 0, false
	}
	start, okStart := parseIPv4Uint32(parts[0])
	end, okEnd := parseIPv4Uint32(parts[1])
	if !okStart || !okEnd || end < start {
		return 0, 0, false
	}
	return start, end, true
}

func ipv4SpanToPrefix(start, end uint32) (netip.Prefix, bool) {
	size := uint64(end) - uint64(start) + 1
	if size == 0 || size&(size-1) != 0 || uint64(start)%size != 0 {
		return netip.Prefix{}, false
	}
	hostBits := bits.TrailingZeros64(size)
	if hostBits > 32 {
		return netip.Prefix{}, false
	}
	addr := netip.AddrFrom4([4]byte{byte(start >> 24), byte(start >> 16), byte(start >> 8), byte(start)})
	return netip.PrefixFrom(addr, 32-hostBits).Masked(), true
}

func uint32ToIPv4(v uint32) netip.Addr {
	return netip.AddrFrom4([4]byte{byte(v >> 24), byte(v >> 16), byte(v >> 8), byte(v)})
}

// normalizeAddressToken converts one Windows firewall RemoteAddress token to a
// canonical form, accepting dotted masks, single IPs and address ranges.
func normalizeAddressToken(raw string) (string, bool) {
	token := strings.TrimSpace(raw)
	if token == "" {
		return "", false
	}
	switch strings.ToLower(token) {
	case "any", "localsubnet":
		return strings.ToLower(token), true
	}
	if strings.Contains(token, "/") {
		prefix, ok := parseAddressPrefix(token)
		if !ok {
			return "", false
		}
		return prefix.String(), true
	}
	if strings.Contains(token, "-") {
		start, end, ok := parseIPv4RangeSpan(token)
		if !ok {
			return "", false
		}
		if prefix, ok := ipv4SpanToPrefix(start, end); ok {
			return prefix.String(), true
		}
		return fmt.Sprintf("range:%s-%s", uint32ToIPv4(start), uint32ToIPv4(end)), true
	}
	addr, err := netip.ParseAddr(token)
	if err != nil {
		return "", false
	}
	if addr.Is4() {
		return netip.PrefixFrom(addr, 32).Masked().String(), true
	}
	return netip.PrefixFrom(addr, 128).Masked().String(), true
}

func remoteAddressMatchesOverlay(raw string) bool {
	tokens := splitCommaTokens(raw)
	if len(tokens) == 0 {
		return false
	}
	canonical := map[string]bool{}
	for _, token := range tokens {
		normalized, ok := normalizeAddressToken(token)
		if !ok {
			return false
		}
		canonical[normalized] = true
	}
	if len(canonical) != 1 {
		return false
	}
	return canonical[TunDirectOverlayCIDR]
}

func overlaySpan() (uint32, uint32, bool) {
	prefix, err := netip.ParsePrefix(TunDirectOverlayCIDR)
	if err != nil {
		return 0, 0, false
	}
	start, end, ok := prefixToIPv4Span(prefix.Masked())
	return start, end, ok
}

func prefixToIPv4Span(prefix netip.Prefix) (uint32, uint32, bool) {
	if !prefix.Addr().Is4() {
		return 0, 0, false
	}
	prefixLen := prefix.Bits()
	if prefixLen < 0 || prefixLen > 32 {
		return 0, 0, false
	}
	b := prefix.Masked().Addr().As4()
	start := uint32(b[0])<<24 | uint32(b[1])<<16 | uint32(b[2])<<8 | uint32(b[3])
	size := uint64(1) << uint(32-prefixLen)
	end := uint64(start) + size - 1
	if end > 0xFFFFFFFF {
		end = 0xFFFFFFFF
	}
	return start, uint32(end), true
}

func tokenOverlapsOverlay(raw string) bool {
	token := strings.TrimSpace(raw)
	if token == "" {
		return false
	}
	switch strings.ToLower(token) {
	case "any", "localsubnet":
		return true
	}
	overlayStart, overlayEnd, ok := overlaySpan()
	if !ok {
		return false
	}
	if strings.Contains(token, "/") {
		prefix, ok := parseAddressPrefix(token)
		if !ok {
			return false
		}
		start, end, ok := prefixToIPv4Span(prefix)
		if !ok {
			return false
		}
		return start <= overlayEnd && end >= overlayStart
	}
	if strings.Contains(token, "-") {
		start, end, ok := parseIPv4RangeSpan(token)
		if !ok {
			return false
		}
		return start <= overlayEnd && end >= overlayStart
	}
	addr, ok := parseIPv4Uint32(token)
	if !ok {
		return false
	}
	return addr >= overlayStart && addr <= overlayEnd
}

func remoteListOverlapsOverlay(raw string) bool {
	for _, token := range splitCommaTokens(raw) {
		if tokenOverlapsOverlay(token) {
			return true
		}
	}
	return false
}

func profileIntersectsTun(raw string) bool {
	for _, token := range splitCommaTokens(raw) {
		switch strings.ToLower(token) {
		case "any", "public":
			return true
		}
	}
	return false
}

func blockProtocolConflicts(raw string) bool {
	for _, token := range splitCommaTokens(raw) {
		switch strings.ToLower(token) {
		case "any", "tcp", "udp", "icmpv4":
			return true
		}
	}
	return false
}

func profileIsAny(raw string) bool {
	tokens := splitCommaTokens(raw)
	if len(tokens) == 0 {
		return false
	}
	for _, token := range tokens {
		if !strings.EqualFold(token, "Any") {
			return false
		}
	}
	return true
}

func displayValue(raw string) string {
	value := strings.TrimSpace(raw)
	if value == "" {
		return "（空）"
	}
	return value
}

func findRuleRecord(records []TunDirectRuleRecord, name string) (TunDirectRuleRecord, bool) {
	for _, record := range records {
		if strings.EqualFold(strings.TrimSpace(record.Name), name) {
			return record, true
		}
	}
	return TunDirectRuleRecord{}, false
}

func ruleMismatchDetails(record TunDirectRuleRecord, spec TunDirectRuleSpec) []string {
	var mismatches []string
	if !strings.EqualFold(strings.TrimSpace(record.Protocol), spec.Protocol) {
		mismatches = append(mismatches, fmt.Sprintf("Protocol=%s（应为 %s）", displayValue(record.Protocol), spec.Protocol))
	}
	if !strings.EqualFold(strings.TrimSpace(record.LocalPort), "Any") {
		mismatches = append(mismatches, fmt.Sprintf("LocalPort=%s（应为 Any）", displayValue(record.LocalPort)))
	}
	if !strings.EqualFold(strings.TrimSpace(record.Direction), "Inbound") {
		mismatches = append(mismatches, fmt.Sprintf("Direction=%s（应为 Inbound）", displayValue(record.Direction)))
	}
	if !strings.EqualFold(strings.TrimSpace(record.Action), "Allow") {
		mismatches = append(mismatches, fmt.Sprintf("Action=%s（应为 Allow）", displayValue(record.Action)))
	}
	if !profileIsAny(record.Profile) {
		mismatches = append(mismatches, fmt.Sprintf("Profile=%s（应为 Any）", displayValue(record.Profile)))
	}
	if !remoteAddressMatchesOverlay(record.RemoteAddress) {
		mismatches = append(mismatches, fmt.Sprintf("RemoteAddress=%s（仅应为 %s）", displayValue(record.RemoteAddress), spec.RemoteAddress))
	}
	if !strings.EqualFold(strings.TrimSpace(record.Program), "Any") {
		mismatches = append(mismatches, fmt.Sprintf("Program=%s（应为 Any）", displayValue(record.Program)))
	}
	if edge := strings.TrimSpace(record.EdgeTraversalPolicy); edge != "" && !strings.EqualFold(edge, "Block") {
		mismatches = append(mismatches, fmt.Sprintf("EdgeTraversalPolicy=%s（应为 Block）", edge))
	}
	return mismatches
}

// EvaluateTunDirectRules evaluates the three product-owned rules against their
// specs and returns one TunDirectRuleState per spec.
func EvaluateTunDirectRules(records []TunDirectRuleRecord) []TunDirectRuleState {
	specs := TunDirectRuleSpecs()
	states := make([]TunDirectRuleState, 0, len(specs))
	for _, spec := range specs {
		state := TunDirectRuleState{
			Name:          spec.Name,
			DisplayName:   spec.DisplayName,
			Protocol:      spec.Protocol,
			LocalPort:     spec.LocalPort,
			RemoteAddress: spec.RemoteAddress,
		}
		record, found := findRuleRecord(records, spec.Name)
		if !found || !record.Exists {
			state.State = "missing"
			state.Detail = fmt.Sprintf("未找到入站允许规则 %s（仅允许来自 %s 的入站流量）", spec.Name, TunDirectOverlayCIDR)
			states = append(states, state)
			continue
		}
		state.Exists = true
		state.Enabled = record.Enabled
		if !record.Enabled {
			state.State = "disabled"
			state.Detail = fmt.Sprintf("规则 %s 存在但已被禁用", spec.Name)
			states = append(states, state)
			continue
		}
		if mismatches := ruleMismatchDetails(record, spec); len(mismatches) > 0 {
			state.State = "mismatch"
			state.Detail = fmt.Sprintf("规则属性不符合仅允许 %s 入站的规格：%s", TunDirectOverlayCIDR, strings.Join(mismatches, "；"))
			states = append(states, state)
			continue
		}
		state.State = "ok"
		state.Detail = fmt.Sprintf("规则已启用且仅允许 %s 入站", TunDirectOverlayCIDR)
		state.Matches = true
		states = append(states, state)
	}
	return states
}

// SelectTunDirectBlockConflicts picks the enabled inbound Block rules that can
// override our Allow rules for the TUN overlay, sorted by Name.
func SelectTunDirectBlockConflicts(records []TunDirectBlockRecord) []TunDirectBlockConflict {
	conflicts := make([]TunDirectBlockConflict, 0)
	for _, record := range records {
		if !record.Enabled {
			continue
		}
		if !blockProtocolConflicts(record.Protocol) {
			continue
		}
		if !profileIntersectsTun(record.Profile) {
			continue
		}
		if !remoteListOverlapsOverlay(record.RemoteAddress) {
			continue
		}
		detail := fmt.Sprintf("阻止规则优先于允许规则；来源 %s 与 TUN 网段 %s 重叠，会拦截 TUN 对端", displayValue(record.RemoteAddress), TunDirectOverlayCIDR)
		for _, token := range splitCommaTokens(record.RemoteAddress) {
			if strings.EqualFold(token, "Any") {
				detail = fmt.Sprintf("阻止规则优先于允许规则；来源 Any 的程控阻止会拦截 TUN 对端（%s）", TunDirectOverlayCIDR)
				break
			}
		}
		conflicts = append(conflicts, TunDirectBlockConflict{
			Name:          record.Name,
			DisplayName:   record.DisplayName,
			Program:       record.Program,
			Protocol:      record.Protocol,
			LocalPort:     record.LocalPort,
			RemoteAddress: record.RemoteAddress,
			Profile:       record.Profile,
			Detail:        detail,
			Enabled:       record.Enabled,
		})
	}
	sort.SliceStable(conflicts, func(i, j int) bool {
		if conflicts[i].Name != conflicts[j].Name {
			return conflicts[i].Name < conflicts[j].Name
		}
		return conflicts[i].DisplayName < conflicts[j].DisplayName
	})
	return conflicts
}

func isOwnControlProcess(name string) bool {
	switch strings.ToLower(strings.TrimSpace(name)) {
	case "gullix-core", "gullix-core.exe", "gullix_desktop", "gullix_desktop.exe":
		return true
	}
	return false
}

func isLoopbackAddress(raw string) bool {
	value := strings.TrimSpace(raw)
	value = strings.TrimPrefix(value, "[")
	value = strings.TrimSuffix(value, "]")
	if idx := strings.LastIndex(value, "%"); idx >= 0 {
		value = value[:idx]
	}
	addr, err := netip.ParseAddr(value)
	if err != nil {
		return false
	}
	return addr.IsLoopback()
}

// ClassifyTunDirectListenerRecords groups listeners by (protocol, pid, port),
// skips Gullix's own control listeners and splits loopback-only from exposed
// entries. Both lists are sorted by (port, pid, protocol) and capped at 64.
func ClassifyTunDirectListenerRecords(records []TunDirectListenerRecord) ([]TunDirectListener, []TunDirectListener) {
	type listenerKey struct {
		protocol string
		pid      uint32
		port     uint32
	}
	type listenerGroup struct {
		key       listenerKey
		addresses map[string]bool
		process   string
	}
	groups := make(map[listenerKey]*listenerGroup)
	order := make([]listenerKey, 0)
	for _, record := range records {
		processName := strings.TrimSpace(record.ProcessName)
		if isOwnControlProcess(processName) {
			continue
		}
		key := listenerKey{
			protocol: strings.ToUpper(strings.TrimSpace(record.Protocol)),
			pid:      record.PID,
			port:     record.Port,
		}
		group := groups[key]
		if group == nil {
			group = &listenerGroup{key: key, addresses: make(map[string]bool)}
			groups[key] = group
			order = append(order, key)
		}
		if address := strings.TrimSpace(record.Address); address != "" {
			group.addresses[address] = true
		}
		if group.process == "" && processName != "" {
			group.process = processName
		}
	}

	built := make([]TunDirectListener, 0, len(order))
	for _, key := range order {
		group := groups[key]
		addresses := make([]string, 0, len(group.addresses))
		loopbackOnly := len(group.addresses) > 0
		for address := range group.addresses {
			addresses = append(addresses, address)
			if !isLoopbackAddress(address) {
				loopbackOnly = false
			}
		}
		sort.Strings(addresses)
		built = append(built, TunDirectListener{
			Protocol:     key.protocol,
			Address:      strings.Join(addresses, ", "),
			ProcessName:  group.process,
			Port:         key.port,
			ProcessID:    key.pid,
			LoopbackOnly: loopbackOnly,
		})
	}
	sort.SliceStable(built, func(i, j int) bool {
		a, b := built[i], built[j]
		if a.Port != b.Port {
			return a.Port < b.Port
		}
		if a.ProcessID != b.ProcessID {
			return a.ProcessID < b.ProcessID
		}
		if a.Protocol != b.Protocol {
			return a.Protocol < b.Protocol
		}
		return a.Address < b.Address
	})

	loopback := make([]TunDirectListener, 0)
	exposed := make([]TunDirectListener, 0)
	for _, listener := range built {
		if listener.LoopbackOnly {
			if len(loopback) < tunDirectMaxListeners {
				loopback = append(loopback, listener)
			}
			continue
		}
		if len(exposed) < tunDirectMaxListeners {
			exposed = append(exposed, listener)
		}
	}
	return loopback, exposed
}

func tunDirectAllRulesOK(rules []TunDirectRuleState) bool {
	specs := TunDirectRuleSpecs()
	if len(rules) != len(specs) {
		return false
	}
	okByName := make(map[string]bool, len(rules))
	for _, rule := range rules {
		if rule.State == "ok" {
			okByName[rule.Name] = true
		}
	}
	for _, spec := range specs {
		if !okByName[spec.Name] {
			return false
		}
	}
	return true
}

func tunDirectOKRuleCount(rules []TunDirectRuleState) int {
	count := 0
	for _, spec := range TunDirectRuleSpecs() {
		for _, rule := range rules {
			if rule.Name == spec.Name && rule.State == "ok" {
				count++
				break
			}
		}
	}
	return count
}

func tunDirectAnyRuleExists(rules []TunDirectRuleState) bool {
	for _, rule := range rules {
		if rule.Exists {
			return true
		}
	}
	return false
}

func unsupportedTunDirectRuleDetail(platform string) string {
	if platform == "" {
		platform = runtime.GOOS
	}
	return fmt.Sprintf("当前平台（%s）不支持自动配置 TUN 直连防火墙规则；Linux/macOS 未自动配置，请手动放行 Gullix TUN 覆盖网段 %s 的入站 TCP/UDP/ICMPv4 流量", platform, TunDirectOverlayCIDR)
}

func defaultTunDirectRuleDetail(ruleState string) string {
	switch ruleState {
	case "unsupported":
		return "当前平台不支持自动配置 TUN 直连防火墙规则，请手动放行 TUN 覆盖网段的入站流量"
	case "active":
		return fmt.Sprintf("%d 条入站允许规则已全部生效", len(TunDirectRuleSpecs()))
	case "degraded":
		return "部分 Gullix 入站允许规则缺失、被禁用或属性不匹配"
	case "stale":
		return "TUN 未开启但检测到残留的 Gullix 入站允许规则"
	case "inactive":
		return "TUN 未开启，未检测到 Gullix 入站允许规则"
	case "error":
		return "检测 Gullix 入站允许规则失败"
	}
	return ""
}

func normalizeTunDirectRuleState(diag TunDirectDiagnostics, peerCount int) string {
	if !diag.Supported {
		return "unsupported"
	}
	switch diag.RuleState {
	case "active", "degraded", "inactive", "stale", "error", "unsupported":
		return diag.RuleState
	}
	anyError := false
	for _, rule := range diag.Rules {
		if rule.State == "error" {
			anyError = true
			break
		}
	}
	if anyError {
		return "error"
	}
	allOK := tunDirectAllRulesOK(diag.Rules)
	if peerCount > 0 {
		if allOK {
			return "active"
		}
		return "degraded"
	}
	if tunDirectAnyRuleExists(diag.Rules) {
		return "stale"
	}
	return "inactive"
}

// ComposeTunDirectStatus normalizes the rule state, derives the overall UI
// state and builds the Chinese one-line summary.
func ComposeTunDirectStatus(diag TunDirectDiagnostics, peerCount int, tunEnabled bool) TunDirectStatusSummary {
	ruleState := normalizeTunDirectRuleState(diag, peerCount)
	state := "inactive"
	switch ruleState {
	case "unsupported":
		state = "unsupported"
	case "error":
		state = "error"
	case "active":
		if len(diag.BlockConflicts) > 0 {
			state = "warning"
		} else {
			state = "ok"
		}
	case "degraded", "stale":
		state = "warning"
	case "inactive":
		if len(diag.BlockConflicts) > 0 {
			state = "warning"
		} else {
			state = "inactive"
		}
	default:
		state = "error"
	}

	ruleDetail := strings.TrimSpace(diag.RuleDetail)
	if ruleDetail == "" {
		ruleDetail = defaultTunDirectRuleDetail(ruleState)
	}

	prefix := "TUN 直连规则未启用"
	switch state {
	case "ok":
		prefix = "TUN 直连状态正常"
	case "warning":
		prefix = "TUN 直连状态需注意"
	case "error":
		prefix = "TUN 直连检测失败"
	case "unsupported":
		prefix = "当前平台不支持自动配置 TUN 直连规则"
	}
	modeText := "已关闭"
	if tunEnabled {
		modeText = "已开启"
	}
	summary := fmt.Sprintf("%s（TUN 模式%s）：%d 个活跃 TUN 对端，%d/%d 条入站允许规则正常，%d 条阻止规则冲突。",
		prefix, modeText, peerCount, tunDirectOKRuleCount(diag.Rules), len(TunDirectRuleSpecs()), len(diag.BlockConflicts))

	return TunDirectStatusSummary{
		State:      state,
		RuleState:  ruleState,
		RuleDetail: ruleDetail,
		Summary:    summary,
	}
}
