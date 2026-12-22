#!/bin/sh
# Build a self-contained OpenWrt .ipk from prebuilt static Go binaries.
# POSIX sh compatible. Produces an OpenWrt gzip-compressed tar .ipk with
# debian-binary, control.tar.gz and data.tar.gz. Does not require the
# OpenWrt SDK. (OpenWrt's opkg rejects Debian-style ar archives.)
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BIN_DIR=
ARCH=
OPKG_ARCH=
VERSION=0.7.5
RELEASE=1
OUT_DIR=$PWD
die() { printf 'gullix-ipk: error: %s\n' "$*" >&2; exit 1; }
info() { printf 'gullix-ipk: %s\n' "$*"; }
usage() {
	cat <<'USAGE'
Usage: sh build-ipk.sh --bin-dir DIR [--version VER] [--release N] [--arch amd64|arm64|armv7]
                       [--opkg-arch ARCH] [--out-dir DIR]

--bin-dir    Directory containing gullix-core (or gullix-core-linux), gullix-init,
             and optional gullix-web / gullix-tui (static CGO_ENABLED=0 binaries).
--arch       amd64 | arm64 | armv7 (default: detect host)
--opkg-arch  OpenWrt Architecture field (default: x86_64 / aarch64_generic / arm_cortex-a7_neon-vfpv4)
--out-dir    Output directory (default current directory)
USAGE
}
while [ $# -gt 0 ]; do
	case "$1" in
		--bin-dir) BIN_DIR=$2; shift 2 ;;
		--bin-dir=*) BIN_DIR=${1#*=}; shift ;;
		--version) VERSION=$2; shift 2 ;;
		--version=*) VERSION=${1#*=}; shift ;;
		--release) RELEASE=$2; shift 2 ;;
		--release=*) RELEASE=${1#*=}; shift ;;
		--arch) ARCH=$2; shift 2 ;;
		--arch=*) ARCH=${1#*=}; shift ;;
		--opkg-arch) OPKG_ARCH=$2; shift 2 ;;
		--opkg-arch=*) OPKG_ARCH=${1#*=}; shift ;;
		--out-dir) OUT_DIR=$2; shift 2 ;;
		--out-dir=*) OUT_DIR=${1#*=}; shift ;;
		-h|--help) usage; exit 0 ;;
		*) die "unknown option $1" ;;
	esac
done
[ -n "$BIN_DIR" ] || die "--bin-dir is required"
[ -d "$BIN_DIR" ] || die "binary directory not found: $BIN_DIR"
[ -n "$ARCH" ] || case "$(uname -m)" in x86_64|amd64) ARCH=amd64 ;; aarch64|arm64) ARCH=arm64 ;; armv7*) ARCH=armv7 ;; *) die "cannot detect architecture" ;; esac
case "$ARCH" in
	amd64) [ -n "$OPKG_ARCH" ] || OPKG_ARCH=x86_64 ;;
	arm64) [ -n "$OPKG_ARCH" ] || OPKG_ARCH=aarch64_generic ;;
	armv7) [ -n "$OPKG_ARCH" ] || OPKG_ARCH=arm_cortex-a7_neon-vfpv4 ;;
	*) die "unsupported --arch $ARCH" ;;
esac
[ "$(id -u)" -ne 0 ] || true
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
# Reuse the tarball builder for binaries + shared assets, then lay out an ipk rootfs.
mkdir -p "$TMP/pkg"
sh "$SCRIPT_DIR/build-package.sh" --bin-dir "$BIN_DIR" --version "$VERSION" --arch "$ARCH" --out-dir "$TMP/pkg" >/dev/null
TARBALL=$(ls "$TMP/pkg"/Gullix-Gateway-*.tar.gz | head -1)
[ -n "$TARBALL" ] || die "build-package did not produce a tarball"
mkdir -p "$TMP/stage" "$TMP/root"
tar -xzf "$TARBALL" -C "$TMP/stage"
STAGE=$(find "$TMP/stage" -mindepth 1 -maxdepth 1 -type d | head -1)
[ -n "$STAGE" ] || die "empty package stage"
ROOT="$TMP/root"
mkdir -p "$ROOT/opt/gullix" "$ROOT/etc/init.d" "$ROOT/usr/sbin" "$ROOT/usr/lib/gullix" \
	"$ROOT/etc/config" "$ROOT/usr/share/gullix" \
	"$ROOT/www/luci-static/resources/view/gullix" "$ROOT/usr/share/luci/menu.d" "$ROOT/usr/share/rpcd/acl.d"
for b in gullix-core gullix-init gullix-web gullix-tui; do
	[ -f "$STAGE/$b" ] && install -m 755 "$STAGE/$b" "$ROOT/opt/gullix/$b"
done
[ -f "$ROOT/opt/gullix/gullix-core" ] || die "gullix-core missing from package stage"
[ -f "$ROOT/opt/gullix/gullix-init" ] || die "gullix-init missing from package stage"
install -m 755 "$SCRIPT_DIR/gullix-core.init" "$ROOT/etc/init.d/gullix-core"
install -m 755 "$SCRIPT_DIR/gullix-web.init" "$ROOT/etc/init.d/gullix-web"
install -m 755 "$SCRIPT_DIR/gullix-gateway-sync.sh" "$ROOT/usr/sbin/gullix-gateway-sync"
install -m 644 "$SCRIPT_DIR/gateway-common.sh" "$ROOT/usr/lib/gullix/gateway-common.sh"
install -m 644 "$SCRIPT_DIR/gullix-gateway.nft" "$ROOT/usr/lib/gullix/gullix-gateway.nft"
install -m 755 "$SCRIPT_DIR/gullix-gateway-fw4.sh" "$ROOT/usr/share/gullix/gullix-gateway-fw4.sh"
install -m 644 "$SCRIPT_DIR/gullix.config.default" "$ROOT/etc/config/gullix"
install -m 755 "$SCRIPT_DIR/client-route.sh" "$ROOT/usr/share/gullix/client-route.sh"
install -m 644 "$SCRIPT_DIR/README.md" "$ROOT/usr/share/gullix/README.md"
install -m 644 "$SCRIPT_DIR/luci/htdocs/luci-static/resources/view/gullix/gateway.js" "$ROOT/www/luci-static/resources/view/gullix/gateway.js"
install -m 644 "$SCRIPT_DIR/luci/usr/share/luci/menu.d/luci-app-gullix.json" "$ROOT/usr/share/luci/menu.d/luci-app-gullix.json"
install -m 644 "$SCRIPT_DIR/luci/usr/share/rpcd/acl.d/luci-app-gullix.json" "$ROOT/usr/share/rpcd/acl.d/luci-app-gullix.json"

mkdir -p "$TMP/control"
cat > "$TMP/control/control" <<CTL
Package: gullix-gateway
Version: $VERSION-$RELEASE
Depends: kmod-tun, ip-full, ca-bundle, firewall4, luci-base
Source: Gullix
SourceName: gullix-gateway
License: AGPL-3.0
Architecture: $OPKG_ARCH
Installed-Size: $(du -sk "$ROOT" | awk '{print $1}')
Maintainer: Gullix
Section: net
Priority: optional
Description: Gullix P2P gateway with procd services, UCI/LuCI configuration and nftables LAN forwarding.
CTL
printf '/etc/config/gullix\n' > "$TMP/control/conffiles"
cat > "$TMP/control/postinst" <<'POST'
#!/bin/sh
[ -n "${IPKG_INSTROOT:-}" ] && exit 0
# Preserve an existing identity/config; never create an identity automatically.
chmod 755 /usr/sbin/gullix-gateway-sync 2>/dev/null || true
chmod 644 /usr/lib/gullix/gateway-common.sh /usr/lib/gullix/gullix-gateway.nft 2>/dev/null || true
chmod 755 /usr/share/gullix/gullix-gateway-fw4.sh 2>/dev/null || true
# OpenWrt /var is tmpfs. Migrate the old default data directory once when
# upgrading an installation whose UCI still points at /var/lib/gullix.
migrate_legacy_data_dir() {
  legacy=/var/lib/gullix
  target=/etc/gullix/data
  [ -f /etc/config/gullix ] || return 0
  grep -Eq "option[[:space:]]+data_dir[[:space:]]+['\"]/var/lib/gullix['\"]" /etc/config/gullix 2>/dev/null || return 0
  if [ -d "$legacy" ] && [ ! -f "$target/config/core.ini" ]; then
    mkdir -p "$target" || return 1
    cp -a "$legacy/." "$target/" || return 1
    chmod 700 "$target" "$target/logs" 2>/dev/null || true
  fi
  command -v uci >/dev/null 2>&1 || return 1
  uci set gullix.service.data_dir='/etc/gullix/data' && uci commit gullix
}
if ! migrate_legacy_data_dir; then
  echo 'gullix-gateway: legacy /var/lib/gullix migration failed; keeping existing configuration' >&2
fi
if [ -f /etc/gullix/data/config/core.ini ] || [ -f /var/lib/gullix/config/core.ini ]; then
  [ -x /etc/init.d/gullix-core ] && /etc/init.d/gullix-core enable >/dev/null 2>&1 || true
fi
# Preserve legacy P4 gateway.conf installs: if the UCI file is still the
# shipped disabled default but gateway.conf enables a gateway, migrate from it.
# Otherwise apply the existing UCI (never overwriting a configured UCI file).
if [ -x /usr/sbin/gullix-gateway-sync ] && [ -f /etc/config/gullix ]; then
  if [ -f /etc/gullix/gateway.conf ] && grep -q "option enabled '0'" /etc/config/gullix 2>/dev/null && ! grep -q "list shared_lan" /etc/config/gullix 2>/dev/null && grep -q "^GATEWAY_ENABLED='1'" /etc/gullix/gateway.conf 2>/dev/null; then
    /usr/sbin/gullix-gateway-sync --from-conf --no-restart >/dev/null 2>&1 || true
  else
    /usr/sbin/gullix-gateway-sync apply --no-restart >/dev/null 2>&1 || true
  fi
fi
exit 0
POST
cat > "$TMP/control/prerm" <<'PRERM'
#!/bin/sh
[ -n "${IPKG_INSTROOT:-}" ] && exit 0
for svc in gullix-web gullix-core; do
  if [ -x "/etc/init.d/$svc" ]; then
    "/etc/init.d/$svc" stop >/dev/null 2>&1 || true
    "/etc/init.d/$svc" disable >/dev/null 2>&1 || true
  fi
done
rm -f /etc/nftables.d/gullix-gateway.nft /etc/sysctl.d/99-gullix-gateway.conf 2>/dev/null || true
if command -v uci >/dev/null 2>&1 && uci -q get firewall.gullix_gateway >/dev/null 2>&1; then
  uci -q delete firewall.gullix_gateway
  uci commit firewall
fi
if command -v fw4 >/dev/null 2>&1; then fw4 reload >/dev/null 2>&1 || true; elif [ -x /etc/init.d/firewall ]; then /etc/init.d/firewall reload >/dev/null 2>&1 || true; fi
exit 0
PRERM
chmod 755 "$TMP/control/postinst" "$TMP/control/prerm"
chmod 644 "$TMP/control/control" "$TMP/control/conffiles"
printf '2.0\n' > "$TMP/debian-binary"
# Build archives with ./ paths (opkg expects that).
( cd "$TMP/control" && tar -czf "$TMP/control.tar.gz" ./control ./conffiles ./postinst ./prerm )
( cd "$ROOT" && tar -czf "$TMP/data.tar.gz" ./ )
IPK="$OUT_DIR/Gullix-Gateway-${VERSION}-openwrt-${ARCH}.ipk"
mkdir -p "$OUT_DIR"
rm -f "$IPK"
# OpenWrt .ipk packages are gzip-compressed tar archives (not ar/deb).
( cd "$TMP" && tar -czf "$IPK" ./debian-binary ./data.tar.gz ./control.tar.gz )
[ -f "$IPK" ] || die "failed to build $IPK"
sha256sum "$IPK" 2>/dev/null | awk '{print $1}' > "$IPK.sha256" || true
info "built $IPK"
