#!/bin/sh
# OpenWrt fw4 include script (UCI firewall include, type=script).
# fw4 evaluates its own forward base chain after the priority -10 Gullix base
# chain, so an accept in the Gullix base chain cannot bypass fw4's default
# forward drop/reject. Insert an explicit accept into fw4's forward chain for
# the configured gx-* -> LAN forwarding path. The priority -10 chain keeps MSS
# clamping and the final gx-* drop; return traffic is accepted by fw4's
# established/related rule.
set -eu
[ -r /usr/lib/gullix/gateway-common.sh ] && . /usr/lib/gullix/gateway-common.sh || exit 0
read_uci_gateway /etc/config/gullix || exit 0
[ "$UCI_PRESENT" = "1" ] || exit 0
[ "$UCI_GATEWAY_ENABLED" = "1" ] || exit 0
command -v nft >/dev/null 2>&1 || exit 0

# Drop any prior rule installed by this script (reload-safe/idempotent).
handles=$(nft -a list chain inet fw4 forward 2>/dev/null | awk '/comment "gullix-gateway"/ {for (i=1;i<=NF;i++) if ($i=="handle") print $(i+1)}')
for h in $handles; do
	nft delete rule inet fw4 forward handle "$h" 2>/dev/null || true
done

LAN_IF=$UCI_LAN_IF
case "$LAN_IF" in
	''|*[!A-Za-z0-9_.:-]*) exit 0 ;;
esac
[ -n "$UCI_SHARED_LAN" ] || exit 0
CIDRS=$(normalize_lan_cidrs "$UCI_SHARED_LAN") || exit 0
[ -n "$CIDRS" ] || exit 0
set -- $CIDRS
DADDR="{ $1"
shift
for c in "$@"; do DADDR="$DADDR, $c"; done
DADDR="$DADDR }"
nft insert rule inet fw4 forward iifname "gx-*" oifname "$LAN_IF" ip saddr 10.240.0.0/16 ip daddr $DADDR accept comment "gullix-gateway"
