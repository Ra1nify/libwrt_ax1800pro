#!/bin/sh
# AdGuardHome: disable verbose debug logging. The official service passes
# --verbose when this is 1, which floods syslog with per-query dnsproxy
# debug lines and drowns out other services' logs (e.g. Leigod status).

if uci -q get adguardhome.config >/dev/null 2>&1; then
	uci set adguardhome.config.verbose='0'
	uci commit adguardhome
fi
exit 0
