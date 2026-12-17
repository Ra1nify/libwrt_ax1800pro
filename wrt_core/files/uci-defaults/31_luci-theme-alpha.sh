#!/bin/sh
# Make the Alpha theme the default LuCI theme.
uci -q get luci.themes.Alpha >/dev/null 2>&1 || uci set luci.themes.Alpha='/luci-static/alpha'
uci set luci.main.mediaurlbase='/luci-static/alpha'
uci commit luci
exit 0
