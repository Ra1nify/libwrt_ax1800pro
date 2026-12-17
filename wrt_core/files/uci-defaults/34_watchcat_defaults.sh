#!/bin/sh
# Replace the packaged watchcat default (ping_reboot to 8.8.8.8 every 6h,
# which would reboot the router when ICMP to Google is blocked) with a safe
# restart-iface watchdog: if neither the upstream gateway nor a mainland
# DNS resolver answers for a full 120s window, restart the WAN interface.

GW=$(ip route show default 2>/dev/null | awk '/^default/{print $3; exit}')

if uci -q get watchcat.@watchcat[0] >/dev/null 2>&1; then
	uci set watchcat.@watchcat[0].mode='restart_iface'
	uci set watchcat.@watchcat[0].period='120'
	[ -n "$GW" ] && uci set watchcat.@watchcat[0].pinghosts="$GW 223.5.5.5" || uci set watchcat.@watchcat[0].pinghosts='223.5.5.5'
	uci set watchcat.@watchcat[0].pingperiod='20'
	uci set watchcat.@watchcat[0].interface='wan'
	uci -q delete watchcat.@watchcat[0].forcedelay
	uci commit watchcat
fi
exit 0
