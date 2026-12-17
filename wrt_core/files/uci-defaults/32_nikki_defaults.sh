#!/bin/sh
# Nikki resident defaults: explicit mixed proxy port only.
# LAN/router transparent hijack catch-all rules ship disabled so enabling
# the core never hijacks traffic until the user adds per-device rules.
# Leigod-marked traffic (fwmark 0x102) is always bypassed.

uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.mixed_port='2085'
uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.authentication='1'
uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.http_port='0'
uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.socks_port='0'
uci -q get nikki.config >/dev/null 2>&1 && uci set nikki.config.scheduled_restart='1'
uci -q get nikki.config >/dev/null 2>&1 && uci set nikki.config.scheduled_restart_cron='0 5 * * *'
uci -q get nikki.proxy >/dev/null 2>&1 && uci set nikki.proxy.bypass_china_mainland_ip='1'
uci -q get nikki.proxy >/dev/null 2>&1 && uci set nikki.proxy.bypass_china_mainland_ip6='1'

i=0
while uci -q get "nikki.@lan_access_control[$i]" >/dev/null 2>&1; do
	uci set "nikki.@lan_access_control[$i].enabled=0"
	i=$((i + 1))
done

i=0
while uci -q get "nikki.@router_access_control[$i]" >/dev/null 2>&1; do
	if [ -z "$(uci -q get "nikki.@router_access_control[$i].user")" ] && \
	   [ -z "$(uci -q get "nikki.@router_access_control[$i].group")" ] && \
	   [ -z "$(uci -q get "nikki.@router_access_control[$i].cgroup")" ]; then
		uci set "nikki.@router_access_control[$i].proxy=0"
		uci set "nikki.@router_access_control[$i].dns=0"
	fi
	i=$((i + 1))
done

uci -q get nikki.proxy >/dev/null 2>&1 && uci add_list nikki.proxy.bypass_fwmark='0x102'
uci -q get nikki.proxy >/dev/null 2>&1 && uci add_list nikki.proxy.bypass_fwmark='0x99'

# GFW matching (MetaCubeX geosite) as a prepended RULE-SET, mirroring
# FlClash's built-in gfw behavior, plus the same DNS fallback-filter.
uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.rule_provider='1'
uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.rule='1'
if ! uci show nikki 2>/dev/null | grep -q "name='gfw'"; then
	SEC=$(uci add nikki rule_provider)
	uci set nikki.$SEC.enabled='1'
	uci set nikki.$SEC.name='gfw'
	uci set nikki.$SEC.type='http'
	uci set nikki.$SEC.url='https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/gfw.mrs'
	uci set nikki.$SEC.node='DIRECT'
	uci set nikki.$SEC.file_format='mrs'
	uci set nikki.$SEC.behavior='domain'
	uci set nikki.$SEC.update_interval='86400'
fi
if ! uci show nikki 2>/dev/null | grep -q "matcher='gfw'"; then
	RSEC=$(uci add nikki rule)
	uci set nikki.$RSEC.enabled='1'
	uci set nikki.$RSEC.type='RULE-SET'
	uci set nikki.$RSEC.matcher='gfw'
	uci set nikki.$RSEC.node='节点选择'
fi
if [ -d /etc/nikki ]; then
	cat > /etc/nikki/mixin.yaml <<'EOF'
# Custom mixin additions
dns:
  fallback-filter:
    geoip: true
    geoip-code: CN
    geosite:
      - gfw
    ipcidr:
      - 240.0.0.0/4
    domain:
      - +.google.com
      - +.facebook.com
      - +.youtube.com
geox-url:
  geoip: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geoip.dat
  geosite: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geosite.dat
EOF
	uci -q get nikki.mixin >/dev/null 2>&1 && uci set nikki.mixin.mixin_file_content='1'
fi

uci commit nikki
exit 0
