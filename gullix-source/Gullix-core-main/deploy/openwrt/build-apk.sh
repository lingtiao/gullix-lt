#!/bin/sh
# Build an OpenWrt 25.12+ .apk (apk-tools v3) from an existing Gullix .ipk.
# Requires an apk binary with mkpkg support, normally the host apk shipped in
# the OpenWrt 25.12 SDK staging_dir/host/bin/apk. POSIX sh compatible.
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
IPK=
ARCH=
OPKG_ARCH=
APK_ARCH=
VERSION=
RELEASE=1
OUT_DIR=$PWD
APK_TOOL=${APK_TOOL:-}
die() { printf 'gullix-apk: error: %s\n' "$*" >&2; exit 1; }
info() { printf 'gullix-apk: %s\n' "$*"; }

usage() {
	cat <<'USAGE'
Usage: sh build-apk.sh --ipk FILE [--version VER] [--release N]
                       [--arch amd64|arm64|armv7] [--out-dir DIR] [--apk-tool FILE]

--ipk       Existing Gullix-Gateway-*.ipk built by build-ipk.sh
--apk-tool  apk-tools v3 binary with mkpkg command (or set APK_TOOL; an
            OpenWrt 25.12 SDK host apk is required)
--out-dir   Output directory (default current directory)
USAGE
}

while [ $# -gt 0 ]; do
	case "$1" in
		--ipk) [ $# -ge 2 ] || die "--ipk needs a value"; IPK=$2; shift 2 ;;
		--ipk=*) IPK=${1#*=}; shift ;;
		--arch) [ $# -ge 2 ] || die "--arch needs a value"; ARCH=$2; shift 2 ;;
		--arch=*) ARCH=${1#*=}; shift ;;
		--version) [ $# -ge 2 ] || die "--version needs a value"; VERSION=$2; shift 2 ;;
		--version=*) VERSION=${1#*=}; shift ;;
		--release) [ $# -ge 2 ] || die "--release needs a value"; RELEASE=$2; shift 2 ;;
		--release=*) RELEASE=${1#*=}; shift ;;
		--out-dir) [ $# -ge 2 ] || die "--out-dir needs a value"; OUT_DIR=$2; shift 2 ;;
		--out-dir=*) OUT_DIR=${1#*=}; shift ;;
		--apk-tool) [ $# -ge 2 ] || die "--apk-tool needs a value"; APK_TOOL=$2; shift 2 ;;
		--apk-tool=*) APK_TOOL=${1#*=}; shift ;;
		-h|--help) usage; exit 0 ;;
		*) die "unknown argument: $1" ;;
	esac
done
[ -n "$IPK" ] && [ -f "$IPK" ] || die "--ipk is required and must exist"
[ -n "$APK_TOOL" ] || die "set --apk-tool or APK_TOOL to an OpenWrt 25.12 SDK host apk"
[ -x "$APK_TOOL" ] || die "apk tool is not executable: $APK_TOOL"
case "$RELEASE" in ''|*[!0-9]*) die "--release must be numeric" ;; esac
case "$ARCH" in
	amd64) APK_ARCH=x86_64 ;;
	arm64) APK_ARCH=aarch64_generic ;;
	armv7) APK_ARCH=arm_cortex-a7_neon-vfpv4 ;;
	'') die "--arch is required (amd64|arm64|armv7)" ;;
	*) die "unsupported --arch $ARCH" ;;
esac
[ -n "$VERSION" ] || die "--version is required"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

mkdir -p "$TMP/ipk" "$TMP/control" "$TMP/root"
tar -xzf "$IPK" -C "$TMP/ipk" ./control.tar.gz ./data.tar.gz
tar -xzf "$TMP/ipk/control.tar.gz" -C "$TMP/control"
tar -xzf "$TMP/ipk/data.tar.gz" -C "$TMP/root"
mkdir -p "$TMP/root/lib/apk/packages"
(cd "$TMP/root" && find . -type f,l -printf '/%P\n' | sort > "$TMP/file-list")
install -m 644 "$TMP/file-list" "$TMP/root/lib/apk/packages/gullix-gateway.list"
if [ -f "$TMP/control/conffiles" ]; then
	cp "$TMP/control/conffiles" "$TMP/root/lib/apk/packages/gullix-gateway.conffiles"
	: > "$TMP/root/lib/apk/packages/gullix-gateway.conffiles_static"
	while IFS= read -r file; do
		[ -n "$file" ] || continue
		[ -f "$TMP/root$file" ] || continue
		sum=$(sha256sum "$TMP/root$file" | awk '{print $1}')
		printf '%s %s\n' "$file" "$sum" >> "$TMP/root/lib/apk/packages/gullix-gateway.conffiles_static"
	done < "$TMP/root/lib/apk/packages/gullix-gateway.conffiles"
fi
cp "$TMP/control/postinst" "$TMP/post-install"
cp "$TMP/control/postinst" "$TMP/post-upgrade"
cp "$TMP/control/prerm" "$TMP/pre-deinstall"
chmod 755 "$TMP/post-install" "$TMP/post-upgrade" "$TMP/pre-deinstall"
mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/Gullix-Gateway-$VERSION-openwrt-$ARCH.apk"
rm -f "$OUT"
"$APK_TOOL" mkpkg \
	--info "name:gullix-gateway" \
	--info "version:$VERSION-r$RELEASE" \
	--info "description:Gullix P2P gateway with procd services, UCI/LuCI and nftables LAN forwarding" \
	--info "arch:$APK_ARCH" \
	--info "license:AGPL-3.0-or-later" \
	--info "origin:package/gullix-gateway" \
	--info "url:https://github.com/lingtiao/gullix-lt" \
	--info "maintainer:Gullix" \
	--info "depends:kmod-tun ip-full ca-bundle firewall4 luci-base" \
	--script "post-install:$TMP/post-install" \
	--script "post-upgrade:$TMP/post-upgrade" \
	--script "pre-deinstall:$TMP/pre-deinstall" \
	--files "$TMP/root" \
	--output "$OUT"
[ -s "$OUT" ] || die "failed to build $OUT"
sha256sum "$OUT" | awk '{print $1}' > "$OUT.sha256"
info "built $OUT"
