#!/bin/sh
# Build the Gullix OpenWrt/Linux gateway deployment tarball (Phase 1).
# POSIX sh compatible. Packages static binaries plus deploy/openwrt assets.
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BIN_DIR=
ARCH=
VERSION=dev
OUT_DIR=$PWD

die() {
	printf 'gullix-openwrt-package: error: %s\n' "$*" >&2
	exit 1
}

info() {
	printf 'gullix-openwrt-package: %s\n' "$*"
}

usage() {
	cat <<'USAGE'
Build Gullix OpenWrt/Linux gateway package

Usage:
  sh build-package.sh --bin-dir DIR [--version VER] [--arch amd64|arm64|armv7] [--out-dir DIR]

Options:
  --bin-dir DIR     Directory with static Go binaries. Looks for gullix-core
                    (or gullix-core-linux), gullix-init (or gullix-init-linux),
                    and optional gullix-web/gullix-tui (-linux suffix accepted).
  --version VER     Version string used in package name (default dev)
  --arch ARCH       amd64 | arm64 | armv7 (default: detect uname -m)
  --out-dir DIR     Output directory (default current directory)
  -h, --help        Show this help

Output:
  DIR/Gullix-Gateway-VER-openwrt-ARCH.tar.gz containing a top-level directory
  with binaries renamed to gullix-core/gullix-init/(optional gullix-web/gullix-tui),
  install.sh, gullix-gateway-sync.sh, gateway-common.sh, gullix-core.init,
  gullix-web.init, gullix-gateway.nft, client-route.sh and README.md.
USAGE
}

while [ $# -gt 0 ]; do
	case "$1" in
		--bin-dir) [ $# -ge 2 ] || die "--bin-dir 需要参数"; BIN_DIR=$2; shift 2 ;;
		--bin-dir=*) BIN_DIR=${1#*=}; shift ;;
		--version) [ $# -ge 2 ] || die "--version 需要参数"; VERSION=$2; shift 2 ;;
		--version=*) VERSION=${1#*=}; shift ;;
		--arch) [ $# -ge 2 ] || die "--arch 需要参数"; ARCH=$2; shift 2 ;;
		--arch=*) ARCH=${1#*=}; shift ;;
		--out-dir) [ $# -ge 2 ] || die "--out-dir 需要参数"; OUT_DIR=$2; shift 2 ;;
		--out-dir=*) OUT_DIR=${1#*=}; shift ;;
		-h|--help) usage; exit 0 ;;
		*) die "未知参数: $1 (使用 --help 查看用法)" ;;
	esac
done

[ -n "$BIN_DIR" ] || die "需要 --bin-dir DIR"
[ -d "$BIN_DIR" ] || die "--bin-dir 不存在: $BIN_DIR"
if [ -z "$ARCH" ]; then
	case "$(uname -m)" in
		x86_64|amd64) ARCH=amd64 ;;
		aarch64|arm64) ARCH=arm64 ;;
		armv7l|armv7|armv7*) ARCH=armv7 ;;
		*) die "无法识别架构；请指定 --arch amd64|arm64|armv7" ;;
	esac
fi
case "$ARCH" in
	amd64|arm64|armv7) ;;
	*) die "不支持的架构: $ARCH" ;;
esac
case "$VERSION" in
	''|*/*|*..*) die "--version 不能为空或包含路径分隔符/.." ;;
esac
mkdir -p "$OUT_DIR"
OUT_DIR=$(CDPATH= cd -- "$OUT_DIR" && pwd)

find_bin() {
	for name in "$1" "$1-linux"; do
		if [ -f "$BIN_DIR/$name" ]; then
			printf '%s' "$BIN_DIR/$name"
			return 0
		fi
	done
	return 1
}

core_src=$(find_bin gullix-core) || die "缺少 gullix-core 或 gullix-core-linux: $BIN_DIR"
init_src=$(find_bin gullix-init) || die "缺少 gullix-init 或 gullix-init-linux: $BIN_DIR"
web_src=$(find_bin gullix-web || true)
tui_src=$(find_bin gullix-tui || true)

pkg_name="Gullix-Gateway-$VERSION-openwrt-$ARCH"
stage="$OUT_DIR/$pkg_name"
if [ -e "$stage" ]; then
	rm -rf "$stage"
fi
mkdir -p "$stage"
trap 'rm -rf "$stage"' EXIT INT TERM

for f in install.sh client-route.sh build-package.sh build-ipk.sh build-apk.sh gullix-gateway-sync.sh gateway-common.sh gullix-gateway-fw4.sh; do
	[ -f "$SCRIPT_DIR/$f" ] || die "缺少部署文件: $SCRIPT_DIR/$f"
	cp "$SCRIPT_DIR/$f" "$stage/$f"
done
chmod 755 "$stage/install.sh" "$stage/client-route.sh" "$stage/build-package.sh" "$stage/build-ipk.sh" "$stage/build-apk.sh" "$stage/gullix-gateway-sync.sh" "$stage/gullix-gateway-fw4.sh"
chmod 644 "$stage/gateway-common.sh"
for f in gullix-core.init gullix-web.init gullix-gateway.nft gullix.config.default README.md; do
	[ -f "$SCRIPT_DIR/$f" ] || die "缺少部署文件: $SCRIPT_DIR/$f"
	cp "$SCRIPT_DIR/$f" "$stage/$f"
done
chmod 755 "$stage/gullix-core.init" "$stage/gullix-web.init"
chmod 644 "$stage/gullix-gateway.nft" "$stage/gullix.config.default" "$stage/README.md"
cp -R "$SCRIPT_DIR/luci" "$stage/luci"
cp "$SCRIPT_DIR/Makefile" "$stage/"
cp "$core_src" "$stage/gullix-core"
cp "$init_src" "$stage/gullix-init"
chmod 755 "$stage/gullix-core" "$stage/gullix-init"
if [ -n "$web_src" ]; then
	cp "$web_src" "$stage/gullix-web"
	chmod 755 "$stage/gullix-web"
fi
if [ -n "$tui_src" ]; then
	cp "$tui_src" "$stage/gullix-tui"
	chmod 755 "$stage/gullix-tui"
fi

# Validate the shell install script syntax when a POSIX sh is available.
if command -v sh >/dev/null 2>&1; then
	sh -n "$stage/install.sh" || die "install.sh 语法检查失败"
	sh -n "$stage/client-route.sh" || die "client-route.sh 语法检查失败"
	sh -n "$stage/gullix-gateway-fw4.sh" || die "gullix-gateway-fw4.sh 语法检查失败"
fi

archive="$OUT_DIR/$pkg_name.tar.gz"
rm -f "$archive"
tar -C "$OUT_DIR" -czf "$archive" "$pkg_name" || die "无法创建归档: $archive"
if [ ! -f "$archive" ]; then
	die "无法创建归档: $archive"
fi
info "已生成: $archive"
ls -l "$archive"
