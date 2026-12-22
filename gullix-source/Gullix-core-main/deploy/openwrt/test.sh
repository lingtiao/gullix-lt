#!/bin/sh
# Local staging tests for the OpenWrt/Linux gateway deployment (no real OpenWrt
# system modification; run as root on Linux with Go static binaries available).
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BIN_DIR=${GULLIX_TEST_BIN_DIR:-/opt/build/out}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
ok() { printf 'PASS: %s\n' "$*"; }
for f in "$BIN_DIR/gullix-core-linux" "$BIN_DIR/gullix-init-linux" "$BIN_DIR/gullix-web-linux" "$BIN_DIR/gullix-tui-linux"; do
	[ -f "$f" ] || fail "missing binary $f"
done
mkdir -p "$TMP/bin" "$TMP/root" "$TMP/out"
cp "$BIN_DIR/gullix-core-linux" "$TMP/bin/gullix-core"
cp "$BIN_DIR/gullix-init-linux" "$TMP/bin/gullix-init"
cp "$BIN_DIR/gullix-web-linux" "$TMP/bin/gullix-web"
cp "$BIN_DIR/gullix-tui-linux" "$TMP/bin/gullix-tui"
sh -n "$SCRIPT_DIR/install.sh"; sh -n "$SCRIPT_DIR/gullix-gateway-sync.sh"; sh -n "$SCRIPT_DIR/build-ipk.sh"; sh -n "$SCRIPT_DIR/build-apk.sh"; sh -n "$SCRIPT_DIR/gullix-gateway-fw4.sh"; sh -n "$SCRIPT_DIR/client-route.sh"
if command -v busybox >/dev/null 2>&1; then
	for f in install.sh gullix-gateway-sync.sh build-ipk.sh build-package.sh client-route.sh gateway-common.sh; do busybox sh -n "$SCRIPT_DIR/$f"; done
fi
ok "shell syntax"

sh "$SCRIPT_DIR/install.sh" --root "$TMP/root" --platform openwrt --arch amd64 --bundle "$TMP/bin" \
	--gateway --lan-cidr 192.168.2.0/24 --lan-cidr 192.168.10.0/24 --name P6Test >/dev/null
[ -f "$TMP/root/etc/config/gullix" ] || fail "UCI config missing"
[ -x "$TMP/root/usr/share/gullix/gullix-gateway-fw4.sh" ] || fail "fw4 include script missing"
[ "$(grep -c "list shared_lan" "$TMP/root/etc/config/gullix")" -eq 2 ] || fail "UCI list count"
grep -q '"192.168.2.0/24", "192.168.10.0/24"' "$TMP/root/etc/gullix/data/config/gateway-settings.json" || fail "gateway settings multiple LAN"
grep -q 'ip daddr { 192.168.2.0/24, 192.168.10.0/24 }' "$TMP/root/etc/nftables.d/gullix-gateway.nft" || fail "nft multi LAN set"
grep -q 'ip daddr { 192.168.2.0/24, 192.168.10.0/24 }' "$TMP/root/etc/nftables.d/gullix-gateway.nft" || fail "nft multi LAN"
ok "staging multi-LAN install"

# Invalid overlapping CIDR must fail before writing config.
if sh "$SCRIPT_DIR/install.sh" --root "$TMP/badroot" --platform openwrt --arch amd64 --bundle "$TMP/bin" --gateway --lan-cidr 192.168.2.0/24 --lan-cidr 192.168.2.128/25 >/dev/null 2>&1; then
	fail "overlapping CIDRs accepted"
fi
[ ! -e "$TMP/badroot/etc/config/gullix" ] || fail "failed install wrote config"
ok "reject overlapping CIDRs"

# UCI auto_route=false must be preserved on update.
sed -i "s/option auto_route '1'/option auto_route '0'/" "$TMP/root/etc/config/gullix"
sh "$SCRIPT_DIR/install.sh" --root "$TMP/root" --platform openwrt --arch amd64 --bundle "$TMP/bin" >/dev/null
grep -q "option auto_route '0'" "$TMP/root/etc/config/gullix" || fail "auto_route not preserved"
grep -q '"auto_route":false' "$TMP/root/etc/gullix/data/config/gateway-settings.json" || fail "settings auto_route not preserved"
ok "update preserves UCI auto_route"

# Installed sync helper works using its installed relative library/template.
sh "$TMP/root/usr/sbin/gullix-gateway-sync" --root "$TMP/root" --platform openwrt --no-restart >/dev/null
grep -q '"shared_lans":\[ "192.168.2.0/24", "192.168.10.0/24"\]' "$TMP/root/etc/gullix/data/config/gateway-settings.json" || fail "installed sync helper settings"
if command -v nft >/dev/null 2>&1; then
	{ printf 'table inet fw4_probe {\n'; cat "$TMP/root/etc/nftables.d/gullix-gateway.nft"; printf '}\n'; } > "$TMP/check.nft"
	nft -c -f "$TMP/check.nft" || fail "nft syntax"
	ok "nft syntax (fw4 snippet)"
fi

# Web-style --from-conf sync must update UCI and settings from gateway.conf.
sed -i "s/^LAN_CIDRS=.*/LAN_CIDRS='192.168.2.0\/24'/" "$TMP/root/etc/gullix/gateway.conf"
sed -i "s/^LAN_CIDR=.*/LAN_CIDR='192.168.2.0\/24'/" "$TMP/root/etc/gullix/gateway.conf"
sh "$TMP/root/usr/sbin/gullix-gateway-sync" --root "$TMP/root" --platform openwrt --from-conf --no-restart >/dev/null
grep -q "list shared_lan '192.168.2.0/24'" "$TMP/root/etc/config/gullix" || fail "from-conf did not update UCI"
grep -q '"shared_lans":\[ "192.168.2.0/24"\]' "$TMP/root/etc/gullix/data/config/gateway-settings.json" || fail "from-conf settings not updated"
ok "from-conf sync updates UCI/settings"

sh "$SCRIPT_DIR/install.sh" --root "$TMP/root" --platform openwrt --arch amd64 --bundle "$TMP/bin" --no-gateway >/dev/null
grep -q '"shared_lans":\[\]' "$TMP/root/etc/gullix/data/config/gateway-settings.json" || fail "no-gateway did not clear shared_lans"
[ ! -e "$TMP/root/etc/nftables.d/gullix-gateway.nft" ] || fail "no-gateway left nft"
ok "no-gateway clears rules"

sh "$SCRIPT_DIR/build-ipk.sh" --bin-dir "$TMP/bin" --version 0.7.5 --arch amd64 --out-dir "$TMP/out" >/dev/null
IPK="$TMP/out/Gullix-Gateway-0.7.5-openwrt-amd64.ipk"
[ -f "$IPK" ] || fail "ipk missing"
tar -tzf "$IPK" | grep -qx './control.tar.gz' || fail "ipk control missing"
tar -tzf "$IPK" | grep -qx './data.tar.gz' || fail "ipk data missing"
tar -tzf "$IPK" | grep -qx './debian-binary' || fail "ipk debian-binary missing"
gzip -t "$IPK" || fail "ipk is not a gzip archive"
ok "ipk gzip-tar archive"

# Simulate a pre-persistence OpenWrt install with UCI data_dir=/var/lib/gullix.
mkdir -p "$TMP/legacyroot"
sh "$SCRIPT_DIR/install.sh" --root "$TMP/legacyroot" --platform openwrt --arch amd64 --bundle "$TMP/bin" \
	--data-dir /var/lib/gullix --gateway --lan-cidr 192.168.2.0/24 >/dev/null
echo legacy-marker > "$TMP/legacyroot/var/lib/gullix/legacy-marker"
sh "$SCRIPT_DIR/install.sh" --root "$TMP/legacyroot" --platform openwrt --arch amd64 --bundle "$TMP/bin" \
	--gateway --lan-cidr 192.168.2.0/24 >/dev/null
[ -f "$TMP/legacyroot/etc/gullix/data/config/core.ini" ] || fail "legacy OpenWrt data not migrated"
[ -f "$TMP/legacyroot/etc/gullix/data/legacy-marker" ] || fail "legacy marker not migrated"
grep -q "option data_dir '/etc/gullix/data'" "$TMP/legacyroot/etc/config/gullix" || fail "legacy UCI data_dir not updated"
ok "legacy /var/lib/gullix migrated to /etc/gullix/data"

sh "$SCRIPT_DIR/install.sh" --root "$TMP/root" --platform openwrt --arch amd64 --bundle "$TMP/bin" --uninstall >/dev/null
[ -d "$TMP/root/etc/gullix/data" ] || fail "uninstall removed data"
[ ! -e "$TMP/root/etc/config/gullix" ] || fail "uninstall left UCI config"
ok "uninstall preserves data"

if command -v node >/dev/null 2>&1; then node --check "$SCRIPT_DIR/luci/htdocs/luci-static/resources/view/gullix/gateway.js"; fi
python3 -m json.tool "$SCRIPT_DIR/luci/usr/share/luci/menu.d/luci-app-gullix.json" >/dev/null
python3 -m json.tool "$SCRIPT_DIR/luci/usr/share/rpcd/acl.d/luci-app-gullix.json" >/dev/null
ok "LuCI JS/JSON syntax"
printf 'ALL OPENWRT STAGING TESTS PASSED\n'
