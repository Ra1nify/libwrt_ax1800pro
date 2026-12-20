#!/bin/sh
# Measure TCP connect latency to GitHub mirrors and cache the result for the
# LuCI page.  Usage: test_mirror.sh host [host ...]
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
OUT="/tmp/AdGuardHome_mirror_latency"
BATCH=10

command -v curl >/dev/null 2>&1 || exit 1

# Latency is measured directly, not through the update proxy: a proxy would add
# its own latency and hide the mirror's real reachability.
unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY

TMP="$OUT.tmp.$$"
: > "$TMP"

test_host() {
	local host="$1" res ms eff status
	# One request measures both things: the TCP handshake time and whether
	# the mirror can follow the GitHub releases/latest redirect (the exact
	# check update_core.sh performs before downloading).
	res=$(curl -k -sIL -m 4 --connect-timeout 2 -o /dev/null -w '%{time_connect} %{url_effective}' \
		"https://$host/https://github.com/AdguardTeam/AdGuardHome/releases/latest" 2>/dev/null)
	ms="${res%% *}"
	eff="${res#* }"
	case "$eff" in
		*"/tag/"*) status="ok" ;;
		*) status="fail" ;;
	esac
	case "$ms" in
		''|0|0.000000) printf '%s\t-\t%s\n' "$host" "$status" >> "$TMP" ;;
		*) awk -v h="$host" -v t="$ms" -v s="$status" 'BEGIN { printf "%s\t%d\t%s\n", h, t * 1000, s }' >> "$TMP" ;;
	esac
}

i=0
for host in "$@"; do
	case "$host" in
		''|*[!A-Za-z0-9.-]*) continue ;;
	esac
	test_host "$host" &
	i=$((i + 1))
	if [ $((i % BATCH)) -eq 0 ]; then
		wait
	fi
done
wait

mv "$TMP" "$OUT"
