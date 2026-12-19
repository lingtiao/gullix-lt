#!/bin/sh
# Gullix Linux client (host A) Phase 1 static route helper.
# Adds/removes one LAN subnet route through the Gullix TUN interface toward
# gateway B's virtual IP. No daemon, no automatic route advertisement.
set -eu

ACTION=
LAN_CIDR=
GATEWAY_IP=
TUN_IF=
FORCE=0

die() {
	printf 'gullix-client-route: error: %s\n' "$*" >&2
	exit 1
}

info() {
	printf 'gullix-client-route: %s\n' "$*"
}

usage() {
	cat <<'USAGE'
Gullix Linux client Phase 1 route helper

Usage:
  client-route.sh add --lan-cidr CIDR --gateway-ip IP [--tun-if IFACE] [--force]
  client-route.sh del --lan-cidr CIDR [--gateway-ip IP] [--tun-if IFACE]
  client-route.sh show --lan-cidr CIDR

Actions:
  add    Route LAN_CIDR via gateway B's Gullix virtual IP on the Gullix TUN
         interface. Fails if a different exact route already exists unless
         --force is given; an identical existing route is a no-op.
  del    Remove the exact route for LAN_CIDR. Idempotent (missing route -> 0).
         If --gateway-ip/--tun-if are given, the existing route must match.
  show   Print matching routes; exits non-zero when none exist.

Options:
  --lan-cidr CIDR     LAN subnet behind gateway B (required), e.g. 192.168.2.0/24
  --gateway-ip IP     Gateway B Gullix TUN virtual IP (required for add),
                      e.g. 10.240.0.1 (must be in the TUN interface subnet)
  --tun-if IFACE      Gullix TUN interface. If omitted, the script auto-selects
                      only when exactly one gx-* interface exists. TUN interface
                      names are gx-<12 hex> on Linux (IFNAMSIZ limit); they can
                      be recreated after restarting the core.
  --force             add: replace a conflicting exact route for LAN_CIDR
  -h, --help          Show this help

Notes:
  - Requires root for add/del and the ip command (iproute2 or OpenWrt ip-full).
  - This is a Phase 1 manual route. It is not persistent across reboot and is
    removed automatically when the TUN interface disappears; re-run add after
    the TUN interface/address is recreated.
  - Before adding the route: A and B must be connected and trust each other,
    TUN must be enabled on both sides, B must allow TUN join for A (cross-key
    peers need explicit permission), and B must have gateway forwarding and
    firewall rules configured for its LAN.
USAGE
}

while [ $# -gt 0 ]; do
	case "$1" in
		add|del|show|status)
			[ -z "$ACTION" ] || die "只能指定一个动作"
			ACTION=$1
			[ "$ACTION" = "status" ] && ACTION=show
			shift
			;;
		--lan-cidr) [ $# -ge 2 ] || die "--lan-cidr 需要参数"; LAN_CIDR=$2; shift 2 ;;
		--lan-cidr=*) LAN_CIDR=${1#*=}; shift ;;
		--gateway-ip) [ $# -ge 2 ] || die "--gateway-ip 需要参数"; GATEWAY_IP=$2; shift 2 ;;
		--gateway-ip=*) GATEWAY_IP=${1#*=}; shift ;;
		--tun-if) [ $# -ge 2 ] || die "--tun-if 需要参数"; TUN_IF=$2; shift 2 ;;
		--tun-if=*) TUN_IF=${1#*=}; shift ;;
		--force) FORCE=1; shift ;;
		-h|--help) usage; exit 0 ;;
		*) die "未知参数: $1 (使用 --help 查看用法)" ;;
	esac
done

[ -n "$ACTION" ] || { usage >&2; exit 2; }
[ -n "$LAN_CIDR" ] || die "需要 --lan-cidr CIDR"
[ "$FORCE" = "0" ] || [ "$ACTION" = "add" ] || die "--force 只能用于 add"

is_ipv4() {
	case "$1" in
		''|*[!0-9.]*) return 1 ;;
	esac
	old_ifs=$IFS
	IFS=.
	set -- $1
	IFS=$old_ifs
	[ $# -eq 4 ] || return 1
	for octet in "$@"; do
		case "$octet" in
			''|0?*) [ "$octet" = "0" ] || return 1 ;;
		esac
		[ "$octet" -ge 0 ] 2>/dev/null || return 1
		[ "$octet" -le 255 ] 2>/dev/null || return 1
	done
	return 0
}

is_ipv4_cidr() {
	[ "$1" = "${1%/*}" ] && return 1
	body=${1%/*}
	prefix=${1#*/}
	case "$prefix" in
		''|*[!0-9]*) return 1 ;;
	esac
	[ "$prefix" -ge 0 ] 2>/dev/null || return 1
	[ "$prefix" -le 32 ] 2>/dev/null || return 1
	is_ipv4 "$body"
}

# Normalize host bits? Keep the user's CIDR for route display; require network form to avoid ambiguity.
is_ipv4_cidr "$LAN_CIDR" || die "--lan-cidr 不是有效的 IPv4 CIDR: $LAN_CIDR"
if [ -n "$GATEWAY_IP" ]; then
	is_ipv4 "$GATEWAY_IP" || die "--gateway-ip 不是有效的 IPv4 地址: $GATEWAY_IP"
fi
if [ -n "$TUN_IF" ]; then
	case "$TUN_IF" in
		*[!A-Za-z0-9_.:-]*|'') die "--tun-if 名称无效: $TUN_IF" ;;
	esac
fi

command -v ip >/dev/null 2>&1 || die "缺少 ip 命令；请安装 iproute2/ip-full"

find_tun_if() {
	if [ -n "$TUN_IF" ]; then
		ip link show dev "$TUN_IF" >/dev/null 2>&1 || die "TUN 接口不存在: $TUN_IF"
		printf '%s' "$TUN_IF"
		return 0
	fi
	candidates=$(ip -o link show 2>/dev/null | awk '{n=$2; sub(/:$/, "", n); sub(/@.*/, "", n); print n}' | grep '^gx-' || true)
	count=$(printf '%s\n' "$candidates" | grep -c . || true)
	if [ "$count" = "0" ]; then
		die "未找到 gx-* TUN 接口；请先建立连接并开启 TUN，或显式传入 --tun-if"
	fi
	if [ "$count" != "1" ]; then
		die "找到多个 gx-* TUN 接口，请用 --tun-if 指定: $(printf '%s ' $candidates)"
	fi
	printf '%s' "$candidates"
}

exact_route() {
	ip -4 route show "$LAN_CIDR" 2>/dev/null | awk -v c="$LAN_CIDR" '$1 == c { print; exit }' || true
}

route_field() {
	printf '%s\n' "$1" | awk -v key="$2" '{ for (i = 1; i <= NF; i++) if ($i == key) { print $(i + 1); exit } }'
}

case "$ACTION" in
	add)
		[ "$(id -u)" = "0" ] || die "add 需要 root 权限（修改系统路由表）"
		[ -n "$GATEWAY_IP" ] || die "add 需要 --gateway-ip（网关 B 的 Gullix 虚拟 IP）"
		iface=$(find_tun_if)
		existing=$(exact_route)
		if [ -n "$existing" ]; then
			line="$existing "
			matched=0
			case "$line" in
				*" via $GATEWAY_IP "*)
					case "$line" in
						*" dev $iface "*) matched=1 ;;
					esac
					;;
			esac
			if [ "$matched" = "1" ]; then
				info "路由已存在（无需修改）: $existing"
				exit 0
			fi
			if [ "$FORCE" != "1" ]; then
				die "已存在不同的精确路由，未修改: $existing (如需覆盖请加 --force)"
			fi
			ip -4 route replace "$LAN_CIDR" via "$GATEWAY_IP" dev "$iface" || die "替换路由失败"
			info "已替换路由: $LAN_CIDR via $GATEWAY_IP dev $iface"
			exit 0
		fi
		via_route=$(ip -4 route get "$GATEWAY_IP" 2>/dev/null || true)
		case "$via_route" in
			*" dev $iface "*) ;;
			'') ;;
			*) printf 'gullix-client-route: warning: 到网关虚拟 IP %s 的路由未显示 dev %s: %s\n' "$GATEWAY_IP" "$iface" "$via_route" >&2 ;;
		esac
		ip -4 route add "$LAN_CIDR" via "$GATEWAY_IP" dev "$iface" || die "添加路由失败"
		info "已添加路由: $LAN_CIDR via $GATEWAY_IP dev $iface"
	;;
	del)
		[ "$(id -u)" = "0" ] || die "del 需要 root 权限（修改系统路由表）"
		existing=$(exact_route)
		if [ -z "$existing" ]; then
			info "未找到精确路由（无需删除）: $LAN_CIDR"
			exit 0
		fi
		line="$existing "
		if [ -n "$GATEWAY_IP" ]; then
			route_via=$(route_field "$existing" via)
			[ "$route_via" = "$GATEWAY_IP" ] || die "精确路由的 via=$route_via 与 --gateway-ip=$GATEWAY_IP 不一致，未删除: $existing"
		fi
		route_dev=$(route_field "$existing" dev)
		if [ -n "$TUN_IF" ]; then
			[ "$route_dev" = "$TUN_IF" ] || die "精确路由的 dev=$route_dev 与 --tun-if=$TUN_IF 不一致，未删除: $existing"
		fi
		route_via=$(route_field "$existing" via)
		if [ -n "$route_via" ] && [ -n "$route_dev" ]; then
			ip -4 route del "$LAN_CIDR" via "$route_via" dev "$route_dev" || die "删除路由失败"
		elif [ -n "$route_dev" ]; then
			ip -4 route del "$LAN_CIDR" dev "$route_dev" || die "删除路由失败"
		elif [ -n "$route_via" ]; then
			ip -4 route del "$LAN_CIDR" via "$route_via" || die "删除路由失败"
		else
			ip -4 route del "$LAN_CIDR" || die "删除路由失败"
		fi
		info "已删除路由: $existing"
	;;
	show)
		routes=$(exact_route)
		if [ -z "$routes" ]; then
			printf '未找到精确路由: %s\n' "$LAN_CIDR"
			exit 1
		fi
		printf '%s\n' "$routes"
	;;
esac
