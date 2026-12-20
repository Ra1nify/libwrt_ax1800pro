#!/bin/sh
# Build a small tar.gz with the plugin configuration (format 2).
# The archive uses fixed names so that import_config.sh never has to trust
# paths from the archive.
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
OUT="$1"
[ -n "$OUT" ] || OUT="/tmp/AdGuardHome_export.tar.gz"

STAGE=$(mktemp -d /tmp/AdG_export.XXXXXX) || exit 1
trap 'rm -rf "$STAGE"' EXIT

configpath=$(uci -q get AdGuardHome.AdGuardHome.configpath)
[ -n "$configpath" ] || configpath="/etc/AdGuardHome.yaml"

{
	echo "format=2"
	echo "created=$(date '+%Y-%m-%d %H:%M:%S')"
} > "$STAGE/manifest.txt"

[ -f /etc/config/AdGuardHome ] && cp /etc/config/AdGuardHome "$STAGE/uci-AdGuardHome"
[ -f "$configpath" ] && cp "$configpath" "$STAGE/AdGuardHome.yaml"

tar -czf "$OUT" -C "$STAGE" . || exit 1
echo "$OUT"
