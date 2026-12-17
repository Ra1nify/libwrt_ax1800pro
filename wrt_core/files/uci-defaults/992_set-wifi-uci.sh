#!/bin/sh

hotplug_mode=0
wifi_config_changed=0
created_radios=""
WIFI_SSID_24G='LiBwrt_2.4G'
WIFI_SSID_5G='LiBwrt_5G'
WIFI_PASSWORD='Qualcomm'
if [ "${1:-}" = "--hotplug" ]; then
	hotplug_mode=1
	shift
	created_radios="$*"
fi
board_name=$(cat "${BOARD_NAME_FILE:-/tmp/sysinfo/board_name}" 2>/dev/null || true)
[ "$hotplug_mode" != "1" ] || [ -n "$board_name" ] || board_name=$(jsonfilter -i "${BOARD_JSON_FILE:-/etc/board.json}" -e '@.model.id' 2>/dev/null || true)

radio_in_created() {
	local target="radio$1"
	local item
	for item in $created_radios; do
		[ "$item" = "$target" ] && return 0
	done
	return 1
}

wifi_radio_ready() {
	local radio=$1
	[ "$(uci -q get wireless.radio${radio}.type)" = "mac80211" ] &&
		[ "$(uci -q get wireless.default_radio${radio}.device)" = "radio${radio}" ]
}

configure_wifi() {
	local radio=$1
	local channel=$2
	local htmode=$3
	local txpower=$4
	local ssid=$5
	local key=$6
	local encryption=${7:-"psk2+ccmp"} # 新增 encryption 参数，如果为空则默认为 psk2+ccmp
	if [ "$hotplug_mode" = "1" ]; then
		if ! radio_in_created "$radio" || ! wifi_radio_ready "$radio"; then
			return 0
		fi
		uci -q delete wireless.radio${radio}.auto_htmode
		uci -q delete wireless.radio${radio}.channels
	else
		local now_encryption=$(uci -q get wireless.default_radio${radio}.encryption)
		if [ -n "$now_encryption" ] && [ "$now_encryption" != "none" ]; then
			local now_ssid=$(uci -q get wireless.default_radio${radio}.ssid)
			local now_key=$(uci -q get wireless.default_radio${radio}.key)
			local use_local_defaults=0

			if [ "$now_encryption" = "$encryption" ] && [ "$now_key" = "$key" ]; then
				if [ "$now_ssid" = "OWRT" ]; then
					use_local_defaults=1
				elif [ "$(uci -q get router-tool.radio${radio}.defaults_done)" = "1" ]; then
					local default_hostname=$(uci -q get system.@system[0].hostname)
					local board_vendor=$(printf '%s\n' "${board_name%%,*}" | awk '{ print toupper(substr($0, 1, 1)) substr($0, 2) }')
					default_hostname=${default_hostname:-"OWRT"}
					case "$now_ssid" in
						"$default_hostname-$board_vendor-2.4G"|\
						"$default_hostname-$board_vendor-5.2G"|\
						"$default_hostname-$board_vendor-5.8G"|\
						"$default_hostname-$board_vendor-6G")
							use_local_defaults=1
							;;
					esac
				fi
			fi

			[ "$use_local_defaults" = "1" ] || return 0
		fi
	fi
	uci -q batch <<EOF
set wireless.radio${radio}.channel="${channel}"
set wireless.radio${radio}.htmode="${htmode}"
set wireless.radio${radio}.mu_beamformer='1'
set wireless.radio${radio}.country='US'
set wireless.radio${radio}.txpower="${txpower}"
set wireless.radio${radio}.cell_density='0'
set wireless.radio${radio}.disabled='0'
set wireless.default_radio${radio}.ssid="${ssid}"
set wireless.default_radio${radio}.encryption="${encryption}"
set wireless.default_radio${radio}.key="${key}"
set wireless.default_radio${radio}.ieee80211k='1'
set wireless.default_radio${radio}.time_advertisement='2'
set wireless.default_radio${radio}.time_zone='CST-8'
set wireless.default_radio${radio}.bss_transition='1'
set wireless.default_radio${radio}.wnm_sleep_mode='1'
set wireless.default_radio${radio}.wnm_sleep_mode_no_keys='1'
EOF
	wifi_config_changed=1
}

jdc_ax1800_pro_wifi_cfg() {
	configure_wifi 0 149 HE80 20 "$WIFI_SSID_5G" "$WIFI_PASSWORD"
	configure_wifi 1 1 HE20 20 "$WIFI_SSID_24G" "$WIFI_PASSWORD"
}

case "${board_name}" in
jdcloud,ax1800-pro | jdcloud,re-ss-01)
	jdc_ax1800_pro_wifi_cfg

	;;
*)
	exit 0
	;;
esac

if [ "$hotplug_mode" = "1" ]; then
	if [ "$wifi_config_changed" = "1" ]; then
		if ! uci commit wireless; then
			uci -q revert wireless
			exit 1
		fi
	fi
else
	uci commit wireless
	/etc/init.d/network restart
fi
