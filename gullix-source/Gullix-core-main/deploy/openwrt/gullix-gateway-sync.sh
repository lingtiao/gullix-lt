#!/bin/sh
# Synchronize UCI (/etc/config/gullix) or gateway.conf settings into
# gateway-settings.json, /etc/nftables.d/gullix-gateway.nft, sysctl and fw4.
# Installed as /usr/sbin/gullix-gateway-sync. POSIX sh/BusyBox ash compatible.
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -f "$SCRIPT_DIR/gateway-common.sh" ]; then
	. "$SCRIPT_DIR/gateway-common.sh"
elif [ -f "$SCRIPT_DIR/../lib/gullix/gateway-common.sh" ]; then
	. "$SCRIPT_DIR/../lib/gullix/gateway-common.sh"
elif [ -f /usr/lib/gullix/gateway-common.sh ]; then
	. /usr/lib/gullix/gateway-common.sh
else
	printf 'gullix-gateway-sync: missing gateway-common.sh\n' >&2
	exit 1
fi

ROOT=/
PLATFORM=auto
TEMPLATE=
MODE=apply
NO_RESTART=0
while [ $# -gt 0 ]; do
	case "$1" in
		--from-conf) MODE=from-conf; shift ;;
		--apply|apply) MODE=apply; shift ;;
		--root) [ $# -ge 2 ] || exit 2; ROOT=$2; shift 2 ;;
		--root=*) ROOT=${1#*=}; shift ;;
		--platform) [ $# -ge 2 ] || exit 2; PLATFORM=$2; shift 2 ;;
		--platform=*) PLATFORM=${1#*=}; shift ;;
		--template) [ $# -ge 2 ] || exit 2; TEMPLATE=$2; shift 2 ;;
		--template=*) TEMPLATE=${1#*=}; shift ;;
		--no-restart) NO_RESTART=1; shift ;;
		-h|--help)
			printf 'Usage: gullix-gateway-sync [--from-conf] [--root DIR] [--platform auto|openwrt|linux] [--template FILE] [--no-restart]\n'
			exit 0 ;;
		*) printf 'gullix-gateway-sync: unknown argument: %s\n' "$1" >&2; exit 2 ;;
	esac
done
[ "$ROOT" = "/" ] || ROOT=${ROOT%/}
tp() { if [ "$ROOT" = "/" ]; then printf '%s' "$1"; else printf '%s%s' "$ROOT" "$1"; fi; }

ensure_fw4_include() {
	[ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ] || return 0
	command -v uci >/dev/null 2>&1 || return 0
	[ -f /etc/config/firewall ] || return 0
	uci -q get firewall.gullix_gateway >/dev/null 2>&1 || uci set firewall.gullix_gateway=include
	uci set firewall.gullix_gateway.type='script'
	uci set firewall.gullix_gateway.path='/usr/share/gullix/gullix-gateway-fw4.sh'
	uci set firewall.gullix_gateway.reload='1'
	uci commit firewall
}

remove_fw4_include() {
	[ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ] || return 1
	command -v uci >/dev/null 2>&1 || return 1
	uci -q get firewall.gullix_gateway >/dev/null 2>&1 || return 1
	uci -q delete firewall.gullix_gateway
	uci commit firewall
}

CONF=$(tp /etc/gullix/gateway.conf)
UCI_FILE=$(tp /etc/config/gullix)
SETTINGS_FILE=$(tp /etc/gullix/data/config/gateway-settings.json)
DATA_DIR=/etc/gullix/data
PREFIX=/opt/gullix
WEB_LISTEN=127.0.0.1:8787
LAN_IF=br-lan
LAN_CIDRS=
LAN_CIDR=
GATEWAY_ENABLED=0
MASQUERADE=0
AUTO_ROUTE=1
WEB_ENABLED=0
GULLIX_SUBNET=10.240.0.0/16

if [ "$MODE" = "from-conf" ]; then
	[ -f "$CONF" ] || { printf 'gullix-gateway-sync: missing %s\n' "$CONF" >&2; exit 1; }
	. "$CONF"
	[ -n "${LAN_CIDRS:-}" ] || LAN_CIDRS=${LAN_CIDR:-}
	if [ -f "$(tp "$DATA_DIR/config/gateway-settings.json")" ]; then
		if grep -q '"auto_route"[[:space:]]*:[[:space:]]*false' "$(tp "$DATA_DIR/config/gateway-settings.json")" 2>/dev/null; then AUTO_ROUTE=0; else AUTO_ROUTE=1; fi
	fi
else
	if [ -f "$UCI_FILE" ]; then
		read_uci_gateway "$UCI_FILE"
		GATEWAY_ENABLED=$UCI_GATEWAY_ENABLED
		LAN_IF=$UCI_LAN_IF
		LAN_CIDRS=$UCI_SHARED_LAN
		MASQUERADE=$UCI_MASQUERADE
		AUTO_ROUTE=$UCI_AUTO_ROUTE
		PREFIX=$UCI_PREFIX
		DATA_DIR=$UCI_DATA_DIR
		WEB_ENABLED=$UCI_WEB_ENABLED
		WEB_LISTEN=$UCI_WEB_LISTEN
	elif [ -f "$CONF" ]; then
		. "$CONF"
		[ -n "${LAN_CIDRS:-}" ] || LAN_CIDRS=${LAN_CIDR:-}
	fi
fi

[ -n "${LAN_CIDRS:-}" ] || LAN_CIDRS=${LAN_CIDR:-}
if [ -n "${LAN_CIDRS:-}" ]; then
	if ! LAN_CIDRS=$(normalize_lan_cidrs "$LAN_CIDRS"); then
		printf 'gullix-gateway-sync: invalid shared LAN CIDR list\n' >&2
		exit 1
	fi
fi
if [ "$GATEWAY_ENABLED" = "1" ] && [ -z "$LAN_CIDRS" ]; then
	printf 'gullix-gateway-sync: gateway enabled but no shared LAN CIDR\n' >&2
	exit 1
fi
set -- $LAN_CIDRS
if [ $# -gt 0 ]; then LAN_CIDR=$1; else LAN_CIDR=; fi

# Validation of boolean/enum values from UCI.
case "$GATEWAY_ENABLED" in 0|1) ;; *) printf 'gullix-gateway-sync: invalid enabled value\n' >&2; exit 1 ;; esac
case "$MASQUERADE" in 0|1) ;; *) printf 'gullix-gateway-sync: invalid masquerade value\n' >&2; exit 1 ;; esac
case "$AUTO_ROUTE" in 0|1) ;; *) printf 'gullix-gateway-sync: invalid auto_route value\n' >&2; exit 1 ;; esac
case "$WEB_ENABLED" in 0|1) ;; *) printf 'gullix-gateway-sync: invalid web_enabled value\n' >&2; exit 1 ;; esac
if [ -n "$LAN_IF" ]; then
	case "$LAN_IF" in
		*[!A-Za-z0-9_.:-]*|'') printf 'gullix-gateway-sync: invalid lan_if\n' >&2; exit 1 ;;
	esac
fi
case "$DATA_DIR" in /*) ;; *) printf 'gullix-gateway-sync: data_dir must be absolute\n' >&2; exit 1 ;; esac

if [ "$PLATFORM" = "auto" ]; then
	if [ -f "$(tp /etc/openwrt_release)" ] || { [ -x "$(tp /sbin/procd)" ] && [ -f "$(tp /etc/rc.common)" ]; }; then
		PLATFORM=openwrt
	else
		PLATFORM=linux
	fi
fi
case "$PLATFORM" in openwrt|linux) ;; *) printf 'gullix-gateway-sync: invalid platform\n' >&2; exit 1 ;; esac
if [ -z "$TEMPLATE" ]; then
	if [ -f "$SCRIPT_DIR/gullix-gateway.nft" ]; then
		TEMPLATE="$SCRIPT_DIR/gullix-gateway.nft"
	elif [ -f "$SCRIPT_DIR/../lib/gullix/gullix-gateway.nft" ]; then
		TEMPLATE="$SCRIPT_DIR/../lib/gullix/gullix-gateway.nft"
	else
		TEMPLATE=$(tp /usr/lib/gullix/gullix-gateway.nft)
	fi
fi
[ -f "$TEMPLATE" ] || { printf 'gullix-gateway-sync: missing nft template %s\n' "$TEMPLATE" >&2; exit 1; }

# Write compatibility gateway.conf (shell-safe).
mkdir -p "$(dirname "$CONF")"
tmp_conf="$CONF.tmp.$$"
cat > "$tmp_conf" <<CONFEOF
# Managed by Gullix gateway sync/installer. Shell-safe assignments.
PREFIX='$PREFIX'
DATA_DIR='$DATA_DIR'
WEB_LISTEN='$WEB_LISTEN'
LAN_IF='$LAN_IF'
LAN_CIDR='$LAN_CIDR'
LAN_CIDRS='$LAN_CIDRS'
AUTO_ROUTE='$AUTO_ROUTE'
GULLIX_SUBNET='$GULLIX_SUBNET'
GATEWAY_ENABLED='$GATEWAY_ENABLED'
MASQUERADE='$MASQUERADE'
WEB_ENABLED='$WEB_ENABLED'
CONFEOF
chmod 644 "$tmp_conf"
mv -f "$tmp_conf" "$CONF"

# Write core gateway-settings.json (preserve auto_route, sync shared_lans).
settings_dir="$(tp "$DATA_DIR/config")"
mkdir -p "$settings_dir"
chmod 700 "$settings_dir" 2>/dev/null || true
settings_file="$settings_dir/gateway-settings.json"
auto_json=false
[ "$AUTO_ROUTE" = "1" ] && auto_json=true
tmp_settings="$settings_file.tmp.$$"
printf '{"shared_lans":%s,"auto_route":%s}\n' "$(lan_cidrs_json_array "$LAN_CIDRS")" "$auto_json" > "$tmp_settings"
chmod 600 "$tmp_settings"
mv -f "$tmp_settings" "$settings_file"

# If coming from Web/legacy gateway.conf, mirror values into UCI as well.
if [ "$MODE" = "from-conf" ]; then
	write_uci_gateway "$UCI_FILE"
fi

nft_target=$(tp /etc/nftables.d/gullix-gateway.nft)
sysctl_target=$(tp /etc/sysctl.d/99-gullix-gateway.conf)
mkdir -p "$(dirname "$nft_target")" "$(dirname "$sysctl_target")"

validate_nft_file() {
	f=$1; wrap=$2
	if ! command -v nft >/dev/null 2>&1; then
		return 0
	fi
	if [ "$wrap" = "1" ]; then
		nft -c -f "$f" >/dev/null 2>&1 || { printf 'gullix-gateway-sync: nft syntax check failed: %s\n' "$f" >&2; return 1; }
		return 0
	fi
	probe="$f.probe.$$"
	{ printf 'table inet fw4_probe {\n'; cat "$f"; printf '}\n'; } > "$probe"
	if ! nft -c -f "$probe" >/dev/null 2>&1; then rm -f "$probe"; printf 'gullix-gateway-sync: fw4 nft syntax check failed: %s\n' "$f" >&2; return 1; fi
	rm -f "$probe"
}

if [ "$GATEWAY_ENABLED" = "1" ]; then
	wrap=1
	[ "$PLATFORM" = "openwrt" ] && wrap=0
	lan_set="{ "
	for _c in $LAN_CIDRS; do lan_set="$lan_set$_c, "; done
	lan_set="${lan_set%, } }"
	masq="$MASQUERADE"
	tmp_nft="$nft_target.tmp.$$"
	awk -v wrap="$wrap" -v masq="$masq" -v lan_set="$lan_set" -v lan_if="$LAN_IF" -v gullix_subnet="$GULLIX_SUBNET" '
		/#@TABLE_WRAP_BEGIN@/ { if (wrap == 1) print "table inet gullix_gateway {"; next }
		/#@TABLE_WRAP_END@/ { next }
		/#@TABLE_WRAP_CLOSE_BEGIN@/ { if (wrap == 1) print "}"; next }
		/#@TABLE_WRAP_CLOSE_END@/ { next }
		/#@MASQUERADE_BEGIN@/ { skip = (masq == 0); next }
		/#@MASQUERADE_END@/ { skip = 0; next }
		skip { next }
		{ gsub(/@LAN_IF@/, lan_if); gsub(/@LAN_CIDRS@/, lan_set); gsub(/@GULLIX_SUBNET@/, gullix_subnet); print }
	' "$TEMPLATE" > "$tmp_nft"
	chmod 644 "$tmp_nft"
	validate_nft_file "$tmp_nft" "$wrap" || { rm -f "$tmp_nft"; exit 1; }
	tmp_sys="$sysctl_target.tmp.$$"
	printf '# Managed by Gullix gateway sync.\nnet.ipv4.ip_forward=1\n' > "$tmp_sys"
	chmod 644 "$tmp_sys"
	mv -f "$tmp_nft" "$nft_target"
	mv -f "$tmp_sys" "$sysctl_target"
	if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ]; then
		sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || { printf 'gullix-gateway-sync: sysctl ip_forward failed\n' >&2; exit 1; }
		ensure_fw4_include || { printf 'gullix-gateway-sync: firewall include setup failed\n' >&2; exit 1; }
		if command -v fw4 >/dev/null 2>&1; then
			fw4 reload >/dev/null 2>&1 || { printf 'gullix-gateway-sync: fw4 reload failed\n' >&2; exit 1; }
		elif [ -x /etc/init.d/firewall ]; then
			/etc/init.d/firewall reload >/dev/null 2>&1 || { printf 'gullix-gateway-sync: firewall reload failed\n' >&2; exit 1; }
		fi
	fi
else
	rm -f "$nft_target" "$sysctl_target"
	if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ]; then
		remove_fw4_include || true
		if command -v fw4 >/dev/null 2>&1; then fw4 reload >/dev/null 2>&1 || true; elif [ -x /etc/init.d/firewall ]; then /etc/init.d/firewall reload >/dev/null 2>&1 || true; fi
	fi
fi

# UCI changes should take effect in the core (shared_lans/auto_route). Web uses
# --from-conf after already applying settings over gRPC, so do not restart in
# that mode unless explicitly requested by the caller.
if [ "$MODE" = "apply" ] && [ "$ROOT" = "/" ] && [ "$NO_RESTART" = "0" ] && [ "$PLATFORM" = "openwrt" ]; then
	if pidof gullix-core >/dev/null 2>&1 && [ -x /etc/init.d/gullix-core ]; then
		/etc/init.d/gullix-core restart >/dev/null 2>&1 || printf 'gullix-gateway-sync: core restart failed; apply manually\n' >&2
	fi
fi
printf 'gullix-gateway-sync: applied gateway=%s lan_if=%s shared_lan=[%s] auto_route=%s masquerade=%s\n' "$GATEWAY_ENABLED" "$LAN_IF" "$LAN_CIDRS" "$AUTO_ROUTE" "$MASQUERADE"
