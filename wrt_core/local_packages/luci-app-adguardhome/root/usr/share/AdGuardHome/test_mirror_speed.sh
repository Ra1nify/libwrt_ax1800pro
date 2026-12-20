#!/bin/sh
# Approximate download speed through one GitHub mirror.  The GitHub release
# page is fetched for at most 8 seconds and the average speed is reported.
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
OUT="/tmp/AdGuardHome_mirror_speed"
host="$1"

command -v curl >/dev/null 2>&1 || { echo "curl is required for the speed test" > "$OUT"; exit 1; }
case "$host" in
	''|*[!A-Za-z0-9.-]*) echo "invalid mirror: $host" > "$OUT"; exit 1 ;;
esac

url="https://$host/https://github.com/AdguardTeam/AdGuardHome/releases/latest"
speed=$(curl -k -sL -o /dev/null --connect-timeout 3 --max-time 8 -w '%{speed_download}' "$url" 2>/dev/null)

awk -v h="$host" -v s="$speed" 'BEGIN {
	if (s + 0 <= 0) printf "%s\tfail\n", h;
	else printf "%s\t%d KB/s\n", h, s / 1024;
}' > "$OUT"
