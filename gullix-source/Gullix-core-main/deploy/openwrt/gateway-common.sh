# Shared POSIX-shell helpers for Gullix OpenWrt/Linux gateway scripts.
# Sourced by install.sh and gullix-gateway-sync.sh. No external dependencies
# beyond standard shell/awk/busybox utilities.

gullix_cidr_error=0

# Normalize and validate a space-separated list of IPv4 LAN CIDRs.
# Prints the normalized canonical list (space-separated) and returns 0.
# Rejects invalid IPv4, /0 default routes, loopback/link-local/multicast/
# reserved/Gullix TUN overlaps, duplicates/overlaps, and more than 8 entries.
normalize_lan_cidrs() {
	_cidrs=$1
	awk -v list="$_cidrs" '
	function ipnum(ip, a, n, i) {
		n = split(ip, a, ".")
		if (n != 4) return -1
		for (i = 1; i <= 4; i++) {
			if (a[i] !~ /^[0-9]+$/) return -1
			if (a[i] + 0 > 255 || a[i] + 0 < 0) return -1
			if (length(a[i]) > 1 && substr(a[i], 1, 1) == "0") return -1
		}
		return a[1] * 16777216 + a[2] * 65536 + a[3] * 256 + a[4]
	}
	function addrstr(n, a) {
		a[1] = int(n / 16777216); n = n - a[1] * 16777216
		a[2] = int(n / 65536); n = n - a[2] * 65536
		a[3] = int(n / 256); a[4] = n - a[3] * 256
		return a[1] "." a[2] "." a[3] "." a[4]
	}
	function range(c, out, p, a, ip, bits, size, start, end) {
		if (split(c, p, "/") != 2) return 0
		if (p[2] !~ /^[0-9]+$/) return 0
		bits = p[2] + 0
		if (bits < 0 || bits > 32) return 0
		ip = ipnum(p[1]); if (ip < 0) return 0
		size = 2 ^ (32 - bits)
		start = int(ip / size) * size
		end = start + size - 1
		out["start"] = start; out["end"] = end; out["bits"] = bits
		out["norm"] = addrstr(start) "/" bits
		return 1
	}
	BEGIN {
		nf = split("0.0.0.0/8 127.0.0.0/8 169.254.0.0/16 224.0.0.0/4 240.0.0.0/4 10.240.0.0/16", forb, " ")
		for (i = 1; i <= nf; i++) {
			f = forb[i]; split(f, q, "/"); fstart[i] = int(ipnum(q[1]) / (2 ^ (32 - q[2]))) * (2 ^ (32 - q[2])); fend[i] = fstart[i] + 2 ^ (32 - q[2]) - 1
		}
		n = split(list, tok, " ")
		if (n > 8) { print "最多共享 8 个局域网网段" > "/dev/stderr"; exit 1 }
		outtext = ""
		for (i = 1; i <= n; i++) {
			c = tok[i]
			if (c == "") continue
			delete out
			if (!range(c, out)) { print "无效的 IPv4 局域网 CIDR: " c > "/dev/stderr"; exit 1 }
			if (out["bits"] == 0) { print "不能共享默认路由 0.0.0.0/0" > "/dev/stderr"; exit 1 }
			for (j = 1; j <= nf; j++) {
				if (!(out["end"] < fstart[j] || out["start"] > fend[j])) {
					print "局域网网段 " out["norm"] " 与保留网段 " forb[j] " 重叠" > "/dev/stderr"; exit 1
				}
			}
			for (j = 1; j <= used; j++) {
				if (!(out["end"] < ustart[j] || out["start"] > uend[j])) {
					print "共享局域网网段 " out["norm"] " 与 " unorm[j] " 重叠" > "/dev/stderr"; exit 1
				}
			}
			used++
			ustart[used] = out["start"]; uend[used] = out["end"]; unorm[used] = out["norm"]
			outtext = outtext (outtext == "" ? "" : " ") out["norm"]
		}
		print outtext
		exit 0
	}'
}

# Read the gateway/service sections of an OpenWrt UCI file into UCI_* vars.
# Missing file leaves UCI_PRESENT=0 and defaults.
read_uci_gateway() {
	UCI_FILE=${1:-/etc/config/gullix}
	UCI_PRESENT=0
	[ -f "$UCI_FILE" ] && UCI_PRESENT=1
	UCI_GATEWAY_ENABLED=1
	UCI_LAN_IF=br-lan
	UCI_MASQUERADE=0
	UCI_AUTO_ROUTE=1
	UCI_SHARED_LAN=''
	UCI_PREFIX=/opt/gullix
	UCI_DATA_DIR=/etc/gullix/data
	UCI_WEB_ENABLED=0
	UCI_WEB_LISTEN=127.0.0.1:8787
	[ "$UCI_PRESENT" = "1" ] || return 0
	eval "$(awk '
		function unq(s) {
			sub(/^["\047]/, "", s); sub(/["\047]$/, "", s); return s
		}
		function q(s) {
			gsub(/\047/, "\047\\\047\047", s)
			return "\047" s "\047"
		}
		BEGIN { type = ""; enabled = "1"; lanif = "br-lan"; masq = "0"; auto = "1"; shared = ""; prefix = "/opt/gullix"; data = "/etc/gullix/data"; web = "0"; listen = "127.0.0.1:8787" }
		$1 == "config" {
			type = $2; next
		}
		type == "gateway" && $1 == "option" {
			if ($2 == "enabled") enabled = unq($3)
			else if ($2 == "lan_if") lanif = unq($3)
			else if ($2 == "masquerade") masq = unq($3)
			else if ($2 == "auto_route") auto = unq($3)
		}
		type == "gateway" && $1 == "list" && $2 == "shared_lan" {
			shared = shared (shared == "" ? "" : " ") unq($3)
		}
		type == "service" && $1 == "option" {
			if ($2 == "prefix") prefix = unq($3)
			else if ($2 == "data_dir") data = unq($3)
			else if ($2 == "web_enabled") web = unq($3)
			else if ($2 == "web_listen") listen = unq($3)
		}
		END {
			print "UCI_GATEWAY_ENABLED=" q(enabled)
			print "UCI_LAN_IF=" q(lanif)
			print "UCI_MASQUERADE=" q(masq)
			print "UCI_AUTO_ROUTE=" q(auto)
			print "UCI_SHARED_LAN=" q(shared)
			print "UCI_PREFIX=" q(prefix)
			print "UCI_DATA_DIR=" q(data)
			print "UCI_WEB_ENABLED=" q(web)
			print "UCI_WEB_LISTEN=" q(listen)
		}
	' "$UCI_FILE")"
}

# Write the canonical UCI gateway/service sections. Values are expected to be
# validated by the caller; paths cannot contain single quotes/newlines.
write_uci_gateway() {
	_uci_target=$1
	_uci_dir=$(dirname "$_uci_target")
	mkdir -p "$_uci_dir"
	_tmp="$_uci_target.tmp.$$"
	{
		printf '# Managed by Gullix gateway installer/sync (UCI schema; safe to edit with uci/LuCI).\n'
		printf 'config gateway '\''gateway'\''\n'
		printf "\toption enabled '%s'\n" "${GATEWAY_ENABLED:-0}"
		printf "\toption lan_if '%s'\n" "${LAN_IF:-br-lan}"
		for _cidr in ${LAN_CIDRS:-}; do
			printf "\tlist shared_lan '%s'\n" "$_cidr"
		done
		printf "\toption masquerade '%s'\n" "${MASQUERADE:-0}"
		printf "\toption auto_route '%s'\n" "${AUTO_ROUTE:-1}"
		printf '\nconfig service '\''service'\''\n'
		printf "\toption prefix '%s'\n" "${PREFIX:-/opt/gullix}"
		printf "\toption data_dir '%s'\n" "${DATA_DIR:-/etc/gullix/data}"
		printf "\toption web_enabled '%s'\n" "${WEB_ENABLED:-0}"
		printf "\toption web_listen '%s'\n" "${WEB_LISTEN:-127.0.0.1:8787}"
	} > "$_tmp"
	chmod 644 "$_tmp"
	mv -f "$_tmp" "$_uci_target"
}

# JSON array literal for validated CIDR list.
lan_cidrs_json_array() {
	_out=""
	for _c in ${1:-}; do
		_out="$_out${_out:+,} \"$_c\""
	done
	printf '[%s]' "$_out"
}
