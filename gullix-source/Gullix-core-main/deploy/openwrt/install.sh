#!/bin/sh
# Gullix OpenWrt / Linux gateway installer.
# POSIX sh / OpenWrt ash compatible. Requires root for real system installs.
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/gateway-common.sh"

# ---- defaults (overridden by existing /etc/gullix/gateway.conf and CLI) ----
PREFIX=/opt/gullix
DATA_DIR=/etc/gullix/data
WEB_LISTEN=127.0.0.1:8787
LAN_IF=br-lan
LAN_CIDR=
LAN_CIDRS=
AUTO_ROUTE=1
GULLIX_SUBNET=10.240.0.0/16
GATEWAY_ENABLED=0
MASQUERADE=0
WEB_ENABLED=0

ROOT=/
PLATFORM=auto
ARG_ARCH=
ARG_PREFIX=
ARG_DATA_DIR=
ARG_NAME=
ARG_LAN_IF=
ARG_LAN_CIDRS=
ARG_GULLIX_SUBNET=
ARG_GATEWAY=
ARG_MASQ=
ARG_WEB=
ARG_WEB_LISTEN=
ARG_ROOT=
ARG_PLATFORM=
ARG_BUNDLE=
BUNDLE_DIR=
UNINSTALL=0
PURGE_DATA=0
EXPLICIT_NO_GATEWAY=0

die() {
	printf 'gullix-openwrt: error: %s\n' "$*" >&2
	exit 1
}

warn() {
	printf 'gullix-openwrt: warning: %s\n' "$*" >&2
}

info() {
	printf 'gullix-openwrt: %s\n' "$*"
}

usage() {
	cat <<'USAGE'
Gullix OpenWrt / Linux gateway installer (Phase 1)

Usage:
  sh install.sh [options]

Core options:
  --prefix DIR           Binary install directory (default /opt/gullix)
  --data-dir DIR         Device data directory (default /etc/gullix/data)
  --name NAME            Device name used only when initializing a new identity
  --arch ARCH            amd64 | arm64 | armv7 (default: detect uname -m)
  --bundle DIR           Directory containing gullix-core / gullix-init
                         (default: directory containing this script)
  --web                  Also install/enable the optional loopback Web console
                         (127.0.0.1:8787, admin password file mode 600, no echo)
  --no-web               Disable/remove the optional Web service on update
  --web-listen ADDR      Loopback Web listen address (default 127.0.0.1:8787)
  --uninstall            Remove binaries, services, gateway rules and config.
                         Keeps DATA_DIR unless --purge-data is also given.
  --purge-data           With --uninstall: delete DATA_DIR (identity/password/logs)

Gateway firewall options:
  --gateway              Enable IPv4 forwarding and the Gullix gateway nftables
                         rules (recommended: just route gx-* <-> configured LAN)
  --no-gateway           Disable/remove Gullix gateway nft/sysctl rules on update
  --lan-if IFACE         LAN bridge/interface (default br-lan)
  --lan-cidr CIDR        LAN IPv4 subnet, REQUIRED with --gateway (repeatable for
                         up to 8 non-overlapping CIDRs). Example: 192.168.2.0/24
  --lan-cidrs LIST       Comma/space-separated LAN CIDRs (alternative to repeated
                         --lan-cidr; up to 8, non-overlapping).
  --gullix-subnet CIDR   Gullix virtual subnet (default 10.240.0.0/16; pools are /24)
  --masquerade           Optional source NAT for gx-* -> LAN when the gateway is
                         not the LAN default gateway. Off by default. Has security
                         impact; see README.md. Requires --gateway.

Staging/testing options:
  --root DIR             Alternate filesystem root (default /). When not / the
                         installer does not start services or reload fw4/sysctl.
  --platform auto|openwrt|linux
                         Force platform detection (default auto).

Examples:
  sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --name LAN-B-GW
  sh install.sh --gateway --lan-if br-lan --lan-cidr 192.168.2.0/24 --lan-cidr 192.168.10.0/24 --web
  sh install.sh --uninstall
  sh install.sh --uninstall --purge-data

Dependencies:
  OpenWrt: kmod-tun (/dev/net/tun), ip-full or iproute2 (/usr/sbin/ip),
           ca-bundle for HTTPS activation, firewall4 (fw4/nftables).
  Generic Linux: /dev/net/tun, ip (iproute2), nft, and systemd/other service
           manager configured manually (procd is OpenWrt-only).
USAGE
}

# ---- argument parsing ----
while [ $# -gt 0 ]; do
	case "$1" in
		--prefix) [ $# -ge 2 ] || die "--prefix 需要参数"; ARG_PREFIX=$2; shift 2 ;;
		--prefix=*) ARG_PREFIX=${1#*=}; shift ;;
		--data-dir) [ $# -ge 2 ] || die "--data-dir 需要参数"; ARG_DATA_DIR=$2; shift 2 ;;
		--data-dir=*) ARG_DATA_DIR=${1#*=}; shift ;;
		--name) [ $# -ge 2 ] || die "--name 需要参数"; ARG_NAME=$2; shift 2 ;;
		--name=*) ARG_NAME=${1#*=}; shift ;;
		--arch) [ $# -ge 2 ] || die "--arch 需要参数"; ARG_ARCH=$2; shift 2 ;;
		--arch=*) ARG_ARCH=${1#*=}; shift ;;
		--bundle) [ $# -ge 2 ] || die "--bundle 需要参数"; ARG_BUNDLE=$2; shift 2 ;;
		--bundle=*) ARG_BUNDLE=${1#*=}; shift ;;
		--lan-if) [ $# -ge 2 ] || die "--lan-if 需要参数"; ARG_LAN_IF=$2; shift 2 ;;
		--lan-if=*) ARG_LAN_IF=${1#*=}; shift ;;
		--lan-cidr) [ $# -ge 2 ] || die "--lan-cidr 需要参数"; ARG_LAN_CIDRS="$ARG_LAN_CIDRS $2"; shift 2 ;;
		--lan-cidr=*) ARG_LAN_CIDRS="$ARG_LAN_CIDRS ${1#*=}"; shift ;;
		--lan-cidrs) [ $# -ge 2 ] || die "--lan-cidrs 需要参数"; ARG_LAN_CIDRS="$ARG_LAN_CIDRS $(printf '%s' "$2" | tr ',' ' ')"; shift 2 ;;
		--lan-cidrs=*) ARG_LAN_CIDRS="$ARG_LAN_CIDRS $(printf '%s' "${1#*=}" | tr ',' ' ')"; shift ;;
		--gullix-subnet) [ $# -ge 2 ] || die "--gullix-subnet 需要参数"; ARG_GULLIX_SUBNET=$2; shift 2 ;;
		--gullix-subnet=*) ARG_GULLIX_SUBNET=${1#*=}; shift ;;
		--gateway) ARG_GATEWAY=1; shift ;;
		--no-gateway) ARG_GATEWAY=0; EXPLICIT_NO_GATEWAY=1; shift ;;
		--masquerade) ARG_MASQ=1; shift ;;
		--no-masquerade) ARG_MASQ=0; shift ;;
		--web) ARG_WEB=1; shift ;;
		--web-listen) [ $# -ge 2 ] || die "--web-listen 需要参数"; ARG_WEB_LISTEN=$2; shift 2 ;;
		--web-listen=*) ARG_WEB_LISTEN=${1#*=}; shift ;;
		--no-web) ARG_WEB=0; shift ;;
		--root) [ $# -ge 2 ] || die "--root 需要参数"; ARG_ROOT=$2; shift 2 ;;
		--root=*) ARG_ROOT=${1#*=}; shift ;;
		--platform) [ $# -ge 2 ] || die "--platform 需要参数"; ARG_PLATFORM=$2; shift 2 ;;
		--platform=*) ARG_PLATFORM=${1#*=}; shift ;;
		--uninstall) UNINSTALL=1; shift ;;
		--purge-data) PURGE_DATA=1; shift ;;
		-h|--help) usage; exit 0 ;;
		*) die "未知参数: $1 (使用 --help 查看用法)" ;;
	esac
done

if [ -n "$ARG_ROOT" ]; then
	ROOT=$ARG_ROOT
fi
case "$ROOT" in
	/*) ;;
	*) die "--root 必须是绝对路径" ;;
esac
if [ "$ROOT" != "/" ]; then
	ROOT=${ROOT%/}
	[ -n "$ROOT" ] || ROOT=/
fi

tp() {
	if [ "$ROOT" = "/" ]; then
		printf '%s' "$1"
	else
		printf '%s%s' "${ROOT%/}" "$1"
	fi
}

CONF=$(tp /etc/gullix/gateway.conf)
# Load previous installer settings so updates keep the existing layout.
if [ -f "$CONF" ]; then
	. "$CONF"
fi

# Backward compatibility with old single-LAN gateway.conf.
if [ -z "${LAN_CIDRS:-}" ] && [ -n "${LAN_CIDR:-}" ]; then
	LAN_CIDRS=$LAN_CIDR
fi
# UCI is the canonical OpenWrt config source when present. CLI flags below
# override it for this install; values are written back to UCI.
UCI_FILE=$(tp /etc/config/gullix)
read_uci_gateway "$UCI_FILE" || true
if [ "${UCI_PRESENT:-0}" = "1" ]; then
	GATEWAY_ENABLED=$UCI_GATEWAY_ENABLED
	LAN_IF=$UCI_LAN_IF
	MASQUERADE=$UCI_MASQUERADE
	LAN_CIDRS=$UCI_SHARED_LAN
	AUTO_ROUTE=$UCI_AUTO_ROUTE
	PREFIX=$UCI_PREFIX
	DATA_DIR=$UCI_DATA_DIR
	WEB_ENABLED=$UCI_WEB_ENABLED
	WEB_LISTEN=$UCI_WEB_LISTEN
fi
# CLI overrides.
[ -n "$ARG_PREFIX" ] && PREFIX=$ARG_PREFIX
[ -n "$ARG_DATA_DIR" ] && DATA_DIR=$ARG_DATA_DIR
[ -n "$ARG_LAN_IF" ] && LAN_IF=$ARG_LAN_IF
[ -n "$ARG_LAN_CIDRS" ] && LAN_CIDRS=$ARG_LAN_CIDRS
[ -n "$ARG_GULLIX_SUBNET" ] && GULLIX_SUBNET=$ARG_GULLIX_SUBNET
[ -n "$ARG_GATEWAY" ] && GATEWAY_ENABLED=$ARG_GATEWAY
if [ "$EXPLICIT_NO_GATEWAY" = "1" ]; then LAN_CIDRS=; fi
if [ "$ARG_GATEWAY" = "0" ] && [ -z "$ARG_MASQ" ]; then
	MASQUERADE=0
fi
[ -n "$ARG_MASQ" ] && MASQUERADE=$ARG_MASQ
[ -n "$ARG_WEB" ] && WEB_ENABLED=$ARG_WEB
[ -n "$ARG_WEB_LISTEN" ] && WEB_LISTEN=$ARG_WEB_LISTEN
if [ "${UCI_PRESENT:-0}" != "1" ] && [ -f "$(tp "$DATA_DIR/config/gateway-settings.json")" ]; then
	if grep -q '"auto_route"[[:space:]]*:[[:space:]]*false' "$(tp "$DATA_DIR/config/gateway-settings.json")" 2>/dev/null; then AUTO_ROUTE=0; else AUTO_ROUTE=1; fi
fi

case "$PREFIX" in
	/*) ;;
	*) die "--prefix 必须是绝对路径" ;;
esac
[ "$PREFIX" != "/" ] || die "--prefix 不能是 /"
case "$DATA_DIR" in
	/*) ;;
	*) die "--data-dir 必须是绝对路径" ;;
esac
[ "$DATA_DIR" != "/" ] || die "--data-dir 不能是 /"
case "$PREFIX$DATA_DIR" in
	*"'"*) die "路径不能包含单引号" ;;
	*"
"*) die "路径不能包含换行" ;;
esac

detect_arch() {
	case "$(uname -m)" in
		x86_64|amd64) printf 'amd64' ;;
		aarch64|arm64) printf 'arm64' ;;
		armv7l|armv7|armv7*) printf 'armv7' ;;
		*) return 1 ;;
	esac
}

HOST_ARCH=$(detect_arch 2>/dev/null || true)
if [ -n "$ARG_ARCH" ]; then
	ARCH=$ARG_ARCH
else
	ARCH=$HOST_ARCH
fi
[ -n "$ARCH" ] || die "无法识别 CPU 架构 $(uname -m)；请使用 --arch amd64|arm64|armv7"
case "$ARCH" in
	amd64|arm64|armv7) ;;
	*) die "不支持的架构: $ARCH (支持 amd64|arm64|armv7)" ;;
esac
if [ "$ROOT" = "/" ] && [ -n "$HOST_ARCH" ] && [ "$ARG_ARCH" != "" ] && [ "$ARCH" != "$HOST_ARCH" ]; then
	die "目标架构 $ARCH 与本机架构 $HOST_ARCH 不一致"
fi

if [ -n "$ARG_PLATFORM" ]; then
	PLATFORM=$ARG_PLATFORM
else
	if [ -f "$(tp /etc/openwrt_release)" ] || { [ -x "$(tp /sbin/procd)" ] && [ -f "$(tp /etc/rc.common)" ]; }; then
		PLATFORM=openwrt
	else
		PLATFORM=linux
	fi
fi
case "$PLATFORM" in
	openwrt|linux) ;;
	*) die "--platform 只能是 auto|openwrt|linux" ;;
esac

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

valid_iface_name() {
	[ -n "$1" ] || return 1
	[ "${#1}" -le 15 ] || return 1
	case "$1" in
		*[!A-Za-z0-9_.:-]*) return 1 ;;
	esac
	return 0
}

case "$GATEWAY_ENABLED" in 0|1) ;; *) die "GATEWAY_ENABLED 配置无效: $GATEWAY_ENABLED" ;; esac
case "$MASQUERADE" in 0|1) ;; *) die "MASQUERADE 配置无效: $MASQUERADE" ;; esac
case "$WEB_ENABLED" in 0|1) ;; *) die "WEB_ENABLED 配置无效: $WEB_ENABLED" ;; esac
if [ -n "${LAN_CIDRS:-}" ]; then
	if ! LAN_CIDRS=$(normalize_lan_cidrs "$LAN_CIDRS"); then
		die "局域网共享网段配置无效（检查 CIDR、保留/TUN 网段重叠、重复或超过 8 条）"
	fi
fi
set -- $LAN_CIDRS
if [ $# -gt 0 ]; then LAN_CIDR=$1; else LAN_CIDR=; fi
if [ "$GATEWAY_ENABLED" = "1" ]; then
	valid_iface_name "$LAN_IF" || die "--lan-if 无效: $LAN_IF"
	[ -n "$LAN_CIDRS" ] || die "启用 --gateway 必须显式指定至少一个 --lan-cidr <LAN IPv4 CIDR>（或 --lan-cidrs）"
	is_ipv4_cidr "$GULLIX_SUBNET" || die "--gullix-subnet 不是有效的 IPv4 CIDR: $GULLIX_SUBNET"
fi
if [ "$MASQUERADE" = "1" ] && [ "$GATEWAY_ENABLED" != "1" ]; then
	die "--masquerade 必须与 --gateway 一起使用"
fi
if [ "$WEB_ENABLED" = "1" ]; then
	case "$WEB_LISTEN" in
		127.0.0.1:*|"[::1]:"*) ;;
		*) die "Web 监听地址必须为回环地址: $WEB_LISTEN" ;;
	esac
fi

remove_file() {
	[ -e "$1" ] && rm -f "$1"
	return 0
}

install_file() {
	src=$1
	dst=$2
	mode=$3
	tmp="$dst.new.$$"
	cp "$src" "$tmp"
	chmod "$mode" "$tmp"
	mv -f "$tmp" "$dst"
}

random_hex() {
	if command -v openssl >/dev/null 2>&1; then
		openssl rand -hex 32
		return 0
	fi
	dd if=/dev/urandom bs=32 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n'
}

# ---- ELF validation (architecture + static, no PT_INTERP) ----
elf_bytes() {
	dd if="$1" bs=1 skip="$2" count="$3" 2>/dev/null | od -An -tu1
}

elf_u8() {
	set -- $(elf_bytes "$1" "$2" 1)
	[ $# -eq 1 ] || return 1
	printf '%s\n' "$1"
}

elf_u16() {
	set -- $(elf_bytes "$1" "$2" 2)
	[ $# -eq 2 ] || return 1
	printf '%s\n' $(( $1 + $2 * 256 ))
}

elf_u32() {
	set -- $(elf_bytes "$1" "$2" 4)
	[ $# -eq 4 ] || return 1
	printf '%s\n' $(( $1 + $2 * 256 + $3 * 65536 + $4 * 16777216 ))
}

validate_elf() {
	file=$1
	target_arch=$2
	[ -f "$file" ] || die "缺少二进制文件: $file"
	[ -s "$file" ] || die "二进制文件为空: $file"
	if ! command -v od >/dev/null 2>&1 || ! command -v dd >/dev/null 2>&1; then
		die "缺少 od/dd，无法校验二进制: $file"
	fi
	set -- $(elf_bytes "$file" 0 6)
	[ $# -eq 6 ] || die "无法读取 ELF 头: $file"
	[ "$1" = "127" ] && [ "$2" = "69" ] && [ "$3" = "76" ] && [ "$4" = "70" ] || die "不是 ELF 二进制: $file"
	class=$5
	data=$6
	[ "$data" = "1" ] || die "只支持小端 ELF 二进制: $file"
	machine=$(elf_u16 "$file" 18) || die "无法读取 ELF machine: $file"
	case "$target_arch" in
		amd64) exp_class=2; exp_machine=62 ;;
		arm64) exp_class=2; exp_machine=183 ;;
		armv7) exp_class=1; exp_machine=40 ;;
		*) die "内部错误: 未知目标架构 $target_arch" ;;
	esac
	if [ "$class" != "$exp_class" ] || [ "$machine" != "$exp_machine" ]; then
		die "$file 的 ELF 架构与目标 $target_arch 不匹配 (class=$class machine=$machine)"
	fi
	if [ "$class" = "2" ]; then
		phoff=$(elf_u32 "$file" 32) || die "无法读取 ELF e_phoff: $file"
		phoff_hi=$(elf_u32 "$file" 36) || die "无法读取 ELF e_phoff: $file"
		[ "$phoff_hi" = "0" ] || die "ELF 程序头偏移过大: $file"
		phentsize=$(elf_u16 "$file" 54) || die "无法读取 ELF e_phentsize: $file"
		phnum=$(elf_u16 "$file" 56) || die "无法读取 ELF e_phnum: $file"
	else
		phoff=$(elf_u32 "$file" 28) || die "无法读取 ELF e_phoff: $file"
		phentsize=$(elf_u16 "$file" 42) || die "无法读取 ELF e_phentsize: $file"
		phnum=$(elf_u16 "$file" 44) || die "无法读取 ELF e_phnum: $file"
	fi
	[ "$phnum" -gt 0 ] 2>/dev/null || die "ELF 缺少程序头: $file"
	[ "$phnum" -le 64 ] 2>/dev/null || die "ELF 程序头数量异常: $file"
	[ "$phentsize" -ge 4 ] 2>/dev/null || die "ELF 程序头大小异常: $file"
	i=0
	while [ "$i" -lt "$phnum" ]; do
		off=$((phoff + i * phentsize))
		ptype=$(elf_u32 "$file" "$off") || die "无法读取 ELF 程序头: $file"
		if [ "$ptype" = "3" ]; then
			die "$file 是动态链接 ELF（含 PT_INTERP）；OpenWrt 网关包要求 CGO_ENABLED=0 静态二进制"
		fi
		i=$((i + 1))
	done
}

# ---- Firewall helpers ----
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

reload_fw4() {
	if command -v fw4 >/dev/null 2>&1; then
		fw4 reload >/dev/null 2>&1
		return $?
	fi
	if [ -x /etc/init.d/firewall ]; then
		/etc/init.d/firewall reload >/dev/null 2>&1
		return $?
	fi
	return 1
}

render_nft() {
	out=$1
	wrap=$2
	masq=$3
	tmpl="$SCRIPT_DIR/gullix-gateway.nft"
	[ -f "$tmpl" ] || die "缺少 nft 模板: $tmpl"
	lan_set="{ "
	for _c in $LAN_CIDRS; do lan_set="$lan_set$_c, "; done
	lan_set="${lan_set%, } }"
	awk -v wrap="$wrap" -v masq="$masq" -v lan_set="$lan_set" -v lan_if="$LAN_IF" -v gullix_subnet="$GULLIX_SUBNET" '
		/#@TABLE_WRAP_BEGIN@/ { if (wrap == 1) print "table inet gullix_gateway {"; next }
		/#@TABLE_WRAP_END@/ { next }
		/#@TABLE_WRAP_CLOSE_BEGIN@/ { if (wrap == 1) print "}"; next }
		/#@TABLE_WRAP_CLOSE_END@/ { next }
		/#@MASQUERADE_BEGIN@/ { skip = (masq == 0); next }
		/#@MASQUERADE_END@/ { skip = 0; next }
		skip { next }
		{ gsub(/@LAN_IF@/, lan_if); gsub(/@LAN_CIDRS@/, lan_set); gsub(/@GULLIX_SUBNET@/, gullix_subnet); print }
	' "$tmpl" > "$out"
}

validate_nft() {
	file=$1
	wrap=$2
	if ! command -v nft >/dev/null 2>&1; then
		if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ]; then
			die "缺少 nft 命令；OpenWrt 网关需要 firewall4/nftables"
		fi
		warn "未找到 nft，跳过规则语法校验: $file"
		return 0
	fi
	if [ "$wrap" = "1" ]; then
		if ! nft -c -f "$file" >/dev/null 2>&1; then
			die "nft 规则语法校验失败: $file"
		fi
		return 0
	fi
	probe="$file.probe.$$"
	{
		printf 'table inet fw4_probe {\n'
		cat "$file"
		printf '}\n'
	} > "$probe"
	if ! nft -c -f "$probe" >/dev/null 2>&1; then
		rm -f "$probe"
		die "fw4 nft 规则语法校验失败: $file"
	fi
	rm -f "$probe"
}

install_gateway_files() {
	wrap=1
	[ "$PLATFORM" = "openwrt" ] && wrap=0
	nft_target=$(tp /etc/nftables.d/gullix-gateway.nft)
	sysctl_target=$(tp /etc/sysctl.d/99-gullix-gateway.conf)
	mkdir -p "$(dirname "$nft_target")" "$(dirname "$sysctl_target")"
	backup_dir=$(tp "/etc/gullix/backup-p4-$(date +%Y%m%d-%H%M%S)-$$")
	mkdir -p "$backup_dir"
	chmod 700 "$backup_dir"
	had_nft=0
	had_sys=0
	if [ -f "$nft_target" ]; then
		cp "$nft_target" "$backup_dir/gullix-gateway.nft"
		had_nft=1
	fi
	if [ -f "$sysctl_target" ]; then
		cp "$sysctl_target" "$backup_dir/99-gullix-gateway.conf"
		had_sys=1
	fi
	if [ -f "$(tp /etc/config/firewall)" ]; then
		cp "$(tp /etc/config/firewall)" "$backup_dir/firewall.config"
	fi
	info "已备份现有网关相关配置到 $backup_dir（将注册 firewall include 以接入 fw4 forward）"
	tmp_nft="$nft_target.tmp.$$"
	render_nft "$tmp_nft" "$wrap" "$MASQUERADE"
	validate_nft "$tmp_nft" "$wrap"
	chmod 644 "$tmp_nft"
	tmp_sys="$sysctl_target.tmp.$$"
	printf '# Managed by Gullix OpenWrt gateway installer.\nnet.ipv4.ip_forward=1\n' > "$tmp_sys"
	chmod 644 "$tmp_sys"
	mv -f "$tmp_nft" "$nft_target"
	mv -f "$tmp_sys" "$sysctl_target"
	if [ "$ROOT" != "/" ]; then
		info "staging root: 已生成 $nft_target 与 $sysctl_target（未执行 sysctl/fw4 reload）"
		return 0
	fi
	if [ "$PLATFORM" = "openwrt" ]; then
		orig_fwd=0
		if [ -r /proc/sys/net/ipv4/ip_forward ]; then
			orig_fwd=$(cat /proc/sys/net/ipv4/ip_forward)
		fi
		if ! sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1; then
			rollback_gateway_files "$backup_dir" "$nft_target" "$sysctl_target" "$had_nft" "$had_sys" "$orig_fwd"
			die "开启 net.ipv4.ip_forward 失败，已回滚网关规则"
		fi
		if ! ensure_fw4_include; then
			rollback_gateway_files "$backup_dir" "$nft_target" "$sysctl_target" "$had_nft" "$had_sys" "$orig_fwd"
			die "配置 fw4 include 失败，已回滚网关规则"
		fi
		if ! reload_fw4; then
			rollback_gateway_files "$backup_dir" "$nft_target" "$sysctl_target" "$had_nft" "$had_sys" "$orig_fwd"
			die "fw4 reload 失败，已回滚网关规则"
		fi
		info "已启用网关规则并 reload fw4: $nft_target"
		info "IPv4 forwarding 已写入 $sysctl_target 并立即生效"
	else
		info "非 OpenWrt Linux：已生成 $nft_target 与 $sysctl_target，但未自动加载。"
		info "请手工执行: sysctl --system && nft -f $nft_target (并配置开机加载与 systemd/服务管理)"
	fi
}

rollback_gateway_files() {
	rb_backup=$1
	rb_nft=$2
	rb_sys=$3
	rb_had_nft=$4
	rb_had_sys=$5
	rb_orig_fwd=$6
	if [ "$rb_had_nft" = "1" ]; then
		cp "$rb_backup/gullix-gateway.nft" "$rb_nft"
	else
		rm -f "$rb_nft"
	fi
	if [ "$rb_had_sys" = "1" ]; then
		cp "$rb_backup/99-gullix-gateway.conf" "$rb_sys"
	else
		rm -f "$rb_sys"
	fi
	if [ -n "$rb_orig_fwd" ]; then
		sysctl -w "net.ipv4.ip_forward=$rb_orig_fwd" >/dev/null 2>&1 || true
	fi
	if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ]; then
		if [ -f "$rb_backup/firewall.config" ]; then
			cp "$rb_backup/firewall.config" /etc/config/firewall 2>/dev/null || true
		else
			remove_fw4_include || true
		fi
	fi
	reload_fw4 || true
}

remove_gateway_files() {
	nft_target=$(tp /etc/nftables.d/gullix-gateway.nft)
	sysctl_target=$(tp /etc/sysctl.d/99-gullix-gateway.conf)
	removed=0
	if [ -f "$nft_target" ]; then
		rm -f "$nft_target"
		removed=1
	fi
	if [ -f "$sysctl_target" ]; then
		rm -f "$sysctl_target"
		removed=1
	fi
	if remove_fw4_include; then
		removed=1
	fi
	if [ "$removed" = "1" ]; then
		info "已移除 Gullix 网关 nft/sysctl 文件（net.ipv4.ip_forward 运行值不回退）"
		if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ] && command -v fw4 >/dev/null 2>&1; then
			if ! reload_fw4; then
				warn "fw4 reload 失败；请在下次 reload 时确认规则已移除"
			fi
		fi
	fi
}

# Keep the core's gateway-settings.json in sync with --lan-cidr while
# preserving a user's auto_route preference (default true).
sync_gateway_settings() {
	action=$1
	cidrs=${2:-}
	cfgdir="$(tp "$DATA_DIR/config")"
	target="$cfgdir/gateway-settings.json"
	mkdir -p "$cfgdir"
	chmod 700 "$cfgdir" 2>/dev/null || true
	auto_route=true
	if [ "$AUTO_ROUTE" = "0" ]; then auto_route=false; fi
	if [ "$action" = "set" ]; then
		body="{\"shared_lans\":$(lan_cidrs_json_array "$cidrs"),\"auto_route\":$auto_route}"
	else
		body="{\"shared_lans\":[],\"auto_route\":$auto_route}"
	fi
	tmp="$target.tmp.$$"
	printf '%s\n' "$body" > "$tmp"
	chmod 600 "$tmp"
	mv -f "$tmp" "$target"
	info "已同步核心网关共享网段配置: $DATA_DIR/config/gateway-settings.json"
}

# ---- uninstall flow ----
if [ "$UNINSTALL" = "1" ]; then
	if [ "$ROOT" = "/" ] && [ "$(id -u)" != "0" ]; then
		die "--uninstall 需要 root 权限"
	fi
	if [ "$PLATFORM" = "openwrt" ]; then
		if [ "$ROOT" = "/" ]; then
			if [ -x /etc/init.d/gullix-web ]; then
				/etc/init.d/gullix-web stop >/dev/null 2>&1 || true
				/etc/init.d/gullix-web disable >/dev/null 2>&1 || true
			fi
			if [ -x /etc/init.d/gullix-core ]; then
				/etc/init.d/gullix-core stop >/dev/null 2>&1 || true
				/etc/init.d/gullix-core disable >/dev/null 2>&1 || true
			fi
		fi
		remove_file "$(tp /etc/init.d/gullix-web)"
		remove_file "$(tp /etc/init.d/gullix-core)"
		for rc in "$(tp /etc/rc.d)"/[SK]*gullix-core "$(tp /etc/rc.d)"/[SK]*gullix-web; do
			[ -e "$rc" ] && rm -f "$rc"
		done
	fi
	remove_file "$(tp /etc/gullix/procd/gullix-core.init)"
	remove_file "$(tp /etc/gullix/procd/gullix-web.init)"
	remove_gateway_files
	if [ -f "$(tp "$DATA_DIR/config/gateway-settings.json")" ]; then
		sync_gateway_settings clear
	fi
	for bin in gullix-core gullix-init gullix-web gullix-tui; do
		remove_file "$(tp "$PREFIX/$bin")"
	done
	rmdir "$(tp "$PREFIX")" 2>/dev/null || true
	remove_file "$(tp /etc/gullix/gateway.conf)"
	remove_file "$(tp /etc/config/gullix)"
	remove_file "$(tp /usr/sbin/gullix-gateway-sync)"
	remove_file "$(tp /usr/lib/gullix/gateway-common.sh)"
	remove_file "$(tp /usr/lib/gullix/gullix-gateway.nft)"
	rmdir "$(tp /usr/lib/gullix)" 2>/dev/null || true
	remove_file "$(tp /usr/share/gullix/gullix-gateway-fw4.sh)"
	if [ "$PURGE_DATA" = "1" ]; then
		case "$DATA_DIR" in
			/?*) rm -rf "$(tp "$DATA_DIR")" ;;
			*) die "拒绝删除不安全的 DATA_DIR: $DATA_DIR" ;;
		esac
		info "已删除数据目录 $DATA_DIR"
	else
		info "已保留数据目录 $DATA_DIR（如需删除请显式加 --purge-data）"
	fi
	info "卸载完成。备份目录（若有）保留在 $(tp /etc/gullix)/backup-p4-*，未删除。"
	exit 0
fi

# ---- install flow: preflight checks ----
if [ "$ROOT" = "/" ] && [ "$(id -u)" != "0" ]; then
	die "安装需要 root 权限（TUN、转发与防火墙配置）"
fi

if [ "$ROOT" = "/" ]; then
	if [ ! -e /dev/net/tun ]; then
		if [ "$PLATFORM" = "openwrt" ]; then
			die "缺少 /dev/net/tun；请先执行: opkg update && opkg install kmod-tun ip-full ca-bundle"
		else
			die "缺少 /dev/net/tun；请加载 tun 内核模块（modprobe tun）并确认设备存在"
		fi
	fi
	if ! command -v ip >/dev/null 2>&1; then
		if [ "$PLATFORM" = "openwrt" ]; then
			die "缺少 ip 命令；请执行: opkg update && opkg install ip-full"
		else
			die "缺少 ip 命令；请安装 iproute2"
		fi
	fi
	if [ ! -e /etc/ssl/certs/ca-certificates.crt ] && [ ! -e /etc/ssl/cert.pem ] && [ ! -e /etc/ca-certificates/cacert.pem ]; then
		if [ "$PLATFORM" = "openwrt" ]; then
			warn "未找到系统 CA 证书；使用 HTTPS 自建激活服务前请执行: opkg update && opkg install ca-bundle"
		else
			warn "未找到系统 CA 证书；HTTPS 激活可能需要安装 ca-certificates"
		fi
	fi
	if [ "$GATEWAY_ENABLED" = "1" ]; then
		if [ "$PLATFORM" = "openwrt" ]; then
			if ! command -v fw4 >/dev/null 2>&1 && [ ! -x /sbin/fw4 ] && [ ! -x /usr/sbin/fw4 ]; then
				die "OpenWrt 网关需要 firewall4 (fw4/nftables)；未找到 fw4"
			fi
			if ! command -v nft >/dev/null 2>&1; then
				die "缺少 nft 命令；OpenWrt 网关需要 firewall4 (nftables)"
			fi
		elif ! command -v nft >/dev/null 2>&1; then
			warn "未找到 nft 命令；已生成规则文件，但需安装 nftables 后才能加载"
		fi
		if ! ip link show dev "$LAN_IF" >/dev/null 2>&1; then
			warn "未找到局域网接口 $LAN_IF；请确认 --lan-if 配置（规则仍会写入）"
		fi
	fi
fi

# ---- binary validation ----
if [ -z "$BUNDLE_DIR" ]; then
	BUNDLE_DIR=${ARG_BUNDLE:-$SCRIPT_DIR}
fi
[ -d "$BUNDLE_DIR" ] || die "二进制目录不存在: $BUNDLE_DIR"
for required_bin in gullix-core gullix-init; do
	[ -f "$BUNDLE_DIR/$required_bin" ] || die "缺少必需二进制: $BUNDLE_DIR/$required_bin"
	[ -s "$BUNDLE_DIR/$required_bin" ] || die "二进制为空: $BUNDLE_DIR/$required_bin"
	validate_elf "$BUNDLE_DIR/$required_bin" "$ARCH"
done
if [ "$WEB_ENABLED" = "1" ] && [ ! -f "$BUNDLE_DIR/gullix-web" ]; then
	die "--web 需要 $BUNDLE_DIR/gullix-web"
fi
for optional_bin in gullix-web gullix-tui; do
	if [ -f "$BUNDLE_DIR/$optional_bin" ]; then
		[ -s "$BUNDLE_DIR/$optional_bin" ] || die "二进制为空: $BUNDLE_DIR/$optional_bin"
		validate_elf "$BUNDLE_DIR/$optional_bin" "$ARCH"
	fi
done
info "二进制校验通过: 架构 $ARCH（静态 ELF，无 PT_INTERP）"

# ---- stop existing procd services before replacing binaries ----
if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ]; then
	if [ -x /etc/init.d/gullix-web ]; then
		/etc/init.d/gullix-web stop >/dev/null 2>&1 || true
	fi
	if [ -x /etc/init.d/gullix-core ]; then
		/etc/init.d/gullix-core stop >/dev/null 2>&1 || true
	fi
fi

# OpenWrt /var is tmpfs: migrate the old default data directory to the
# persistent /etc/gullix/data when no explicit --data-dir was requested.
if [ "$PLATFORM" = "openwrt" ] && [ -z "$ARG_DATA_DIR" ] && [ "$DATA_DIR" = "/var/lib/gullix" ]; then
	legacy_dir="$(tp /var/lib/gullix)"
	new_dir="$(tp /etc/gullix/data)"
	if [ -d "$legacy_dir" ] && [ ! -f "$new_dir/config/core.ini" ]; then
		mkdir -p "$new_dir" || die "无法创建持久数据目录: $new_dir"
		cp -a "$legacy_dir/." "$new_dir/" || die "无法迁移旧数据目录 $legacy_dir"
		chmod 700 "$new_dir" "$new_dir/logs" 2>/dev/null || true
	fi
	DATA_DIR=/etc/gullix/data
	info "已迁移 OpenWrt 数据目录: /var/lib/gullix -> /etc/gullix/data"
fi

# ---- directories and binaries ----
mkdir -p "$(tp "$PREFIX")" "$(tp "$DATA_DIR")" "$(tp "$DATA_DIR/config")" "$(tp "$DATA_DIR/logs")"
chmod 700 "$(tp "$DATA_DIR")" "$(tp "$DATA_DIR/logs")"
mkdir -p "$(tp /etc/gullix)"

for bin in gullix-core gullix-init gullix-web gullix-tui; do
	if [ -f "$BUNDLE_DIR/$bin" ]; then
		install_file "$BUNDLE_DIR/$bin" "$(tp "$PREFIX/$bin")" 755
		info "已安装 $PREFIX/$bin"
	fi
done
# Gateway sync helper and nft template (used by UCI/LuCI and Web sync).
mkdir -p "$(tp /usr/sbin)" "$(tp /usr/lib/gullix)"
install_file "$SCRIPT_DIR/gullix-gateway-sync.sh" "$(tp /usr/sbin/gullix-gateway-sync)" 755
mkdir -p "$(tp /usr/lib/gullix)"
install_file "$SCRIPT_DIR/gateway-common.sh" "$(tp /usr/lib/gullix/gateway-common.sh)" 644
install_file "$SCRIPT_DIR/gullix-gateway.nft" "$(tp /usr/lib/gullix/gullix-gateway.nft)" 644
mkdir -p "$(tp /usr/share/gullix)"
install_file "$SCRIPT_DIR/gullix-gateway-fw4.sh" "$(tp /usr/share/gullix/gullix-gateway-fw4.sh)" 755
info "已安装网关同步助手 /usr/sbin/gullix-gateway-sync 与 nft 模板"

# ---- identity: initialize only when missing; never overwrite ----
if [ -f "$(tp "$DATA_DIR/config/core.ini")" ]; then
	info "已存在设备身份配置，保持不变: $DATA_DIR/config/core.ini"
else
	if [ "$ARCH" != "$HOST_ARCH" ]; then
		die "数据目录尚无身份，且目标架构 $ARCH 与本机 $HOST_ARCH 不同，无法执行 gullix-init 初始化"
	fi
	if [ -n "$ARG_NAME" ]; then
		if ! "$(tp "$PREFIX/gullix-init")" --dir "$(tp "$DATA_DIR")" --name "$ARG_NAME" >/dev/null; then
			die "gullix-init 初始化身份失败"
		fi
	else
		if ! "$(tp "$PREFIX/gullix-init")" --dir "$(tp "$DATA_DIR")" >/dev/null; then
			die "gullix-init 初始化身份失败"
		fi
	fi
	info "已初始化设备身份: $DATA_DIR/config/core.ini"
fi

# ---- optional Web password (mode 600, never echo the secret) ----
if [ "$WEB_ENABLED" = "1" ]; then
	pw_file="$(tp "$DATA_DIR/config/web-admin-password")"
	if [ ! -s "$pw_file" ]; then
		umask 077
		random_hex > "$pw_file"
		chmod 600 "$pw_file"
		umask 022
	fi
	[ -s "$pw_file" ] || die "无法生成 Web 管理员口令文件: $pw_file"
	chmod 600 "$pw_file"
	info "Web 管理员口令文件: $DATA_DIR/config/web-admin-password（权限 600；不会回显口令）"
fi

# ---- write gateway.conf ----
conf_tmp="$CONF.tmp.$$"
cat > "$conf_tmp" <<EOF
# Managed by Gullix OpenWrt/Linux gateway installer. Shell-safe assignments.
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
EOF
chmod 644 "$conf_tmp"
mv -f "$conf_tmp" "$CONF"
# Write canonical UCI config on OpenWrt/staging-OpenWrt installs.
if [ "$PLATFORM" = "openwrt" ] || [ -f "$UCI_FILE" ]; then
	write_uci_gateway "$UCI_FILE"
	info "已写入 UCI 配置: /etc/config/gullix"
fi
if [ "$GATEWAY_ENABLED" = "1" ]; then
	sync_gateway_settings set "$LAN_CIDRS"
elif [ "$EXPLICIT_NO_GATEWAY" = "1" ] && [ -f "$(tp "$DATA_DIR/config/gateway-settings.json")" ]; then
	sync_gateway_settings clear
fi

# ---- init scripts ----
if [ "$PLATFORM" = "openwrt" ]; then
	mkdir -p "$(tp /etc/init.d)"
	install_file "$SCRIPT_DIR/gullix-core.init" "$(tp /etc/init.d/gullix-core)" 755
	info "已安装 procd 服务: /etc/init.d/gullix-core"
	if [ "$WEB_ENABLED" = "1" ]; then
		install_file "$SCRIPT_DIR/gullix-web.init" "$(tp /etc/init.d/gullix-web)" 755
		info "已安装可选 procd 服务: /etc/init.d/gullix-web"
	else
		if [ "$ROOT" = "/" ] && [ -x /etc/init.d/gullix-web ]; then
			/etc/init.d/gullix-web stop >/dev/null 2>&1 || true
			/etc/init.d/gullix-web disable >/dev/null 2>&1 || true
		fi
		remove_file "$(tp /etc/init.d/gullix-web)"
		remove_file "$(tp /etc/gullix/procd/gullix-web.init)"
		for rc in "$(tp /etc/rc.d)"/[SK]*gullix-web; do
			[ -e "$rc" ] && rm -f "$rc"
		done
	fi
else
	mkdir -p "$(tp /etc/gullix/procd)"
	install_file "$SCRIPT_DIR/gullix-core.init" "$(tp /etc/gullix/procd/gullix-core.init)" 644
	if [ "$WEB_ENABLED" = "1" ]; then
		install_file "$SCRIPT_DIR/gullix-web.init" "$(tp /etc/gullix/procd/gullix-web.init)" 644
	fi
	info "检测到非 OpenWrt Linux：procd 脚本仅写入 /etc/gullix/procd/ 供参考，未安装到 /etc/init.d；核心/Web 服务需手工用 systemd 或其他方式管理"
fi

# ---- gateway forwarding / firewall / sysctl ----
if [ "$GATEWAY_ENABLED" = "1" ]; then
	install_gateway_files
elif [ "$EXPLICIT_NO_GATEWAY" = "1" ]; then
	remove_gateway_files
fi

# ---- enable/start services (only real OpenWrt) ----
if [ "$ROOT" = "/" ] && [ "$PLATFORM" = "openwrt" ]; then
	if [ ! -f /etc/rc.common ]; then
		die "未找到 /etc/rc.common；当前系统不像 OpenWrt，请使用 --platform linux 或检查系统"
	fi
	/etc/init.d/gullix-core enable >/dev/null
	/etc/init.d/gullix-core restart >/dev/null
	info "已启用并启动 procd 服务 gullix-core"
	if [ "$WEB_ENABLED" = "1" ]; then
		/etc/init.d/gullix-web enable >/dev/null
		/etc/init.d/gullix-web restart >/dev/null
		info "已启用并启动可选服务 gullix-web (127.0.0.1:8787)"
	elif [ -x /etc/init.d/gullix-web ]; then
		/etc/init.d/gullix-web stop >/dev/null 2>&1 || true
		/etc/init.d/gullix-web disable >/dev/null 2>&1 || true
	fi
	info "核心为 procd 独立服务；Web 使用 --no-core-autostart，关闭/重启 Web 不会停止核心"
elif [ "$ROOT" = "/" ]; then
	info "非 OpenWrt 环境：未自动启用/启动服务；请按 /etc/gullix/procd/ 模板自行配置 systemd 或其他服务管理器"
fi

if [ "$GATEWAY_ENABLED" = "1" ]; then
	if [ "$MASQUERADE" = "1" ]; then
		info "已启用可选 --masquerade（仅 gx 虚拟子网 -> LAN 网段）；C 将看到网关 LAN 地址，请确认安全影响"
	else
		info "默认未启用 NAT/出口：仅 gx-* <-> $LAN_IF ($LAN_CIDRS) 转发；WAN 转发被拒绝"
	fi
fi
info "安装完成。PREFIX=$PREFIX DATA_DIR=$DATA_DIR PLATFORM=$PLATFORM"
if [ "$PLATFORM" = "openwrt" ] && [ "$ROOT" = "/" ]; then
	info "查看服务: /etc/init.d/gullix-core status; 日志: logread -e gullix-core"
else
	info "服务管理/防火墙加载说明见 deploy/openwrt/README.md"
fi
