#!/bin/sh
# Map link-local IPv6 clients to their DHCP hostnames in /etc/hosts.
#
# Clients that query via their fe80 address appear in AdGuard Home under
# that address with no name: they use SLAAC (no DHCPv6 lease), so neither
# dnsmasq PTR answers nor the core's rDNS lookup can name them.  The fe80
# address is EUI-64 based and stable, and the neighbor table ties it to a
# MAC, while /tmp/dhcp.leases ties the MAC to a hostname.  This script
# bridges the two into a managed block in /etc/hosts; dnsmasq (expand-hosts)
# then answers PTR for them and the core's hosts source names them too.
#
# Usage: sync_hosts6.sh [--clean]
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
HOSTS_FILE="${AGH_HOSTS_FILE:-/etc/hosts}"
LEASES_FILE="${AGH_LEASES_FILE:-/tmp/dhcp.leases}"
MARK_BEGIN="# BEGIN agh-hosts6 (managed by sync_hosts6.sh)"
MARK_END="# END agh-hosts6"

domain=$(uci -q get dhcp.@dnsmasq[0].domain 2>/dev/null)
[ -n "$domain" ] || domain="lan"

reload_all() {
	# dnsmasq re-reads /etc/hosts and leases on SIGHUP; the core re-reads
	# its runtime client sources (hosts file) on service reload.
	killall -HUP dnsmasq 2>/dev/null
	/etc/init.d/AdGuardHome reload >/dev/null 2>&1
}

strip_block() {
	awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
		$0 == b { skip = 1; next }
		$0 == e { skip = 0; next }
		!skip
	' "$HOSTS_FILE" > "$1"
}

apply_hosts() {
	# $1 = path to the generated entries file (may be empty)
	local tmp changed=0
	tmp=$(mktemp /tmp/agh_hosts6.XXXXXX) || return 1
	strip_block "$tmp"
	{
		echo "$MARK_BEGIN"
		cat "$1" 2>/dev/null
		echo "$MARK_END"
	} >> "$tmp"
	if ! cmp -s "$tmp" "$HOSTS_FILE"; then
		cat "$tmp" > "$HOSTS_FILE"
		changed=1
	fi
	rm -f "$tmp"
	[ "$changed" = "1" ] && reload_all
	return 0
}

if [ "$1" = "--clean" ]; then
	tmp=$(mktemp /tmp/agh_hosts6_clean.XXXXXX) || exit 1
	strip_block "$tmp"
	if ! cmp -s "$tmp" "$HOSTS_FILE"; then
		cat "$tmp" > "$HOSTS_FILE"
		reload_all
	fi
	rm -f "$tmp"
	exit 0
fi

NEIGH=""
if [ -n "$AGH_NEIGH_FILE" ]; then
	NEIGH=$(cat "$AGH_NEIGH_FILE")
else
	NEIGH=$(ip -6 neigh show 2>/dev/null)
fi

GENERATED=$(mktemp /tmp/agh_hosts6_gen.XXXXXX) || exit 1
OLD_ENTRIES=$(mktemp /tmp/agh_hosts6_old.XXXXXX) || exit 1
MERGED=$(mktemp /tmp/agh_hosts6_merged.XXXXXX) || exit 1
trap 'rm -f "$GENERATED" "$OLD_ENTRIES" "$MERGED"' EXIT

# Join neighbor fe80 addresses (with lladdr, still present states) to lease
# hostnames by MAC.
printf '%s\n' "$NEIGH" | awk -v leases="$LEASES_FILE" -v domain="$domain" '
	BEGIN {
		while ((getline line < leases) > 0) {
			n = split(line, f, /[ \t]+/)
			if (n >= 4 && f[4] != "" && f[4] != "*") {
				name[f[2]] = f[4]
			}
		}
	}
	$1 ~ /^fe80:/ {
		mac = ""
		for (i = 1; i <= NF; i++) {
			if ($i == "lladdr" && i < NF) mac = tolower($(i + 1))
		}
		state = $NF
		if (mac != "" && state != "FAILED" && state != "INCOMPLETE" && (mac in name)) {
			host = name[mac]
			if (host !~ /\./) host = host "." domain
			print $1, host
		}
	}
' | sort -u > "$GENERATED"

# Sticky merge: keep mappings learned earlier even when a device drops out
# of the neighbor table for a while, otherwise its name flaps in and out
# of /etc/hosts (and each flap reloads dnsmasq and the core).  Newly
# discovered entries win on conflicts.
awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
	$0 == b { in_block = 1; next }
	$0 == e { in_block = 0; next }
	in_block && $1 ~ /^fe80:/ { print $1, $2 }
' "$HOSTS_FILE" > "$OLD_ENTRIES"

# The router's own link-local address gets the system hostname too, unless
# a manual entry for it already exists anywhere in the hosts file.
OWN_ADDR=$(ip -6 addr show dev br-lan scope link 2>/dev/null | awk '/inet6 fe80/{print $2; exit}' | cut -d/ -f1)
if [ -n "$OWN_ADDR" ] && ! grep -q "^$OWN_ADDR[[:space:]]" "$HOSTS_FILE" 2>/dev/null; then
	OWN_HOSTNAME=$(uci -q get system.@system[0].hostname 2>/dev/null)
	[ -n "$OWN_HOSTNAME" ] || OWN_HOSTNAME="router"
	case "$OWN_HOSTNAME" in
		*.*) OWN_NAME="$OWN_HOSTNAME" ;;
		*) OWN_NAME="$OWN_HOSTNAME.$domain" ;;
	esac
	echo "$OWN_ADDR $OWN_NAME" >> "$OLD_ENTRIES"
fi

awk '{ name[$1] = $2 } END { for (addr in name) print addr, name[addr] }' \
	"$OLD_ENTRIES" "$GENERATED" | sort -u > "$MERGED"

apply_hosts "$MERGED"
