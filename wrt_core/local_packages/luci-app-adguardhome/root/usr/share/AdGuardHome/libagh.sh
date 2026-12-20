#!/bin/sh
# Shared helpers for the AdGuard Home shell scripts.  Sourced by init.d,
# update_core.sh and migrate_config.sh; not executed directly.
#
# UCI access goes through $AGH_UCI_CMD (default: uci) so import staging can
# point it at a temporary config directory with "uci -c <dir>".
AGH_UCI_CMD="${AGH_UCI_CMD:-uci}"
AGH_SECTION="AdGuardHome.AdGuardHome"

agh_uci_get() {
	# agh_uci_get <option> [default]
	local value
	value=$($AGH_UCI_CMD -q get "$AGH_SECTION.$1" 2>/dev/null)
	[ -n "$value" ] || value="$2"
	printf '%s\n' "$value"
}

agh_uci_has() {
	$AGH_UCI_CMD -q get "$AGH_SECTION.$1" >/dev/null 2>&1
}

agh_uci_set() {
	$AGH_UCI_CMD set "$AGH_SECTION.$1=$2" >/dev/null 2>&1
}

agh_uci_del() {
	$AGH_UCI_CMD -q delete "$AGH_SECTION.$1" >/dev/null 2>&1
}

agh_mode_from_legacy() {
	# agh_mode_from_legacy <enabled> <redirect> -> work mode value
	if [ "$1" != "1" ]; then
		echo "off"
		return
	fi
	case "$2" in
		redirect) echo "redirect" ;;
		dnsmasq-upstream) echo "upstream" ;;
		exchange) echo "exchange" ;;
		*) echo "standalone" ;;
	esac
}

agh_lock_acquire() {
	# agh_lock_acquire <dir> -> 0 when acquired, 1 when a live owner holds it.
	# The owner pid is stored in <dir>/pid; stale locks are reclaimed.
	local dir="$1" pid
	if mkdir "$dir" 2>/dev/null; then
		echo $$ > "$dir/pid"
		return 0
	fi
	pid=$(cat "$dir/pid" 2>/dev/null)
	case "$pid" in
		''|*[!0-9]*) ;;
		*) kill -0 "$pid" 2>/dev/null && return 1 ;;
	esac
	rm -rf "$dir"
	mkdir "$dir" 2>/dev/null || return 1
	echo $$ > "$dir/pid"
}

agh_lock_release() {
	rm -rf "$1"
}

agh_pkg_manager() {
	if command -v apk >/dev/null 2>&1; then
		echo "apk"
	elif command -v opkg >/dev/null 2>&1; then
		echo "opkg"
	fi
}

agh_pkg_update() {
	case "$(agh_pkg_manager)" in
		apk) apk update ;;
		opkg) opkg update ;;
		*) return 1 ;;
	esac
}

agh_pkg_install() {
	case "$(agh_pkg_manager)" in
		apk) apk add "$@" ;;
		opkg) opkg install "$@" ;;
		*) return 1 ;;
	esac
}

agh_download() {
	# agh_download <url> <outfile>
	if command -v curl >/dev/null 2>&1; then
		curl -L -k --retry 2 --connect-timeout 20 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		# curl-like UA: otherwise GitHub may return JSON without line breaks.
		wget -U curl/8.0.0 --no-check-certificate -T 20 -O "$2" "$1"
	else
		return 1
	fi
}

agh_fetch() {
	# agh_fetch <url> -> stdout
	if command -v curl >/dev/null 2>&1; then
		curl -k -sL --retry 2 --connect-timeout 20 "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U curl/8.0.0 --no-check-certificate -T 20 -O - "$1"
	else
		return 1
	fi
}

agh_rewrite_local_ptr() {
	# agh_rewrite_local_ptr <yaml-file> <entry> <outfile>
	# Prints the YAML with dns.local_ptr_upstreams replaced by the single
	# loopback entry to <outfile>.
	local file="$1" entry="$2" out="$3"
	awk -v entry="$entry" '
		/^dns:[[:space:]]*$/ { in_dns = 1; print; next }
		in_dns && /^[^[:space:]]/ {
			if (!done) {
				print "  local_ptr_upstreams:"
				print "    - " entry
				done = 1
			}
			in_dns = 0
			print
			next
		}
		in_dns && /^[[:space:]]+local_ptr_upstreams[[:space:]]*:/ {
			if (!done) {
				print "  local_ptr_upstreams:"
				print "    - " entry
				done = 1
			}
			skip = 1
			next
		}
		in_dns && skip && /^[[:space:]]+-[[:space:]]/ { next }
		{ skip = 0; print }
		END {
			if (in_dns && !done) {
				print "  local_ptr_upstreams:"
				print "    - " entry
			}
		}
	' "$file" > "$out"
}
