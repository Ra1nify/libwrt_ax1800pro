#!/bin/sh
# Migrate legacy UCI keys to the current format.  Idempotent; safe to run on
# every service start.  Usage: migrate_config.sh [uci-file]
#
# Format changes:
#   enabled + redirect + sub_port  ->  work_mode (off|standalone|redirect|
#                                      upstream|exchange; legacy 'custom'
#                                      ports downgrade to 'standalone', the
#                                      listen port stays whatever the core
#                                      YAML says)
#   crontab list (autohost)        ->  autohost flag
#   removed with the upstream takeover and update UI:
#     downloadlinks, upstream_*, domain_subscription_urls,
#     global_upstreams, domain_upstreams, gfwupstream, *md5
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
. /usr/share/AdGuardHome/libagh.sh
FILE="${1:-/etc/config/AdGuardHome}"
[ -f "$FILE" ] || exit 0

# Point the shared helpers at the file's directory (package name is derived
# from the file name, which is AdGuardHome for both the live config and the
# import staging copy).
AGH_UCI_CMD="uci -c $(dirname "$FILE")"
changed=0

set_opt() { agh_uci_set "$1" "$2" && changed=1; }
del_opt() { agh_uci_del "$1" && changed=1; }

if ! agh_uci_has work_mode; then
	set_opt work_mode "$(agh_mode_from_legacy "$(agh_uci_get enabled 0)" "$(agh_uci_get redirect none)")"
fi
del_opt enabled
del_opt redirect
del_opt sub_port

if ! agh_uci_has autohost; then
	case " $(agh_uci_get crontab) " in
		*" autohost "*) set_opt autohost 1 ;;
		*) set_opt autohost 0 ;;
	esac
fi
del_opt crontab

for key in downloadlinks upstream_enabled upstream_dns_file domain_subscription_urls \
           global_upstreams domain_upstreams upstream_cron \
           gfwupstream gfwlistmd5 ipsetlistmd5 hostsmd5; do
	del_opt "$key"
done

if [ "$changed" = "1" ]; then
	$AGH_UCI_CMD commit AdGuardHome >/dev/null 2>&1
	logger -t AdGuardHome "migrated legacy configuration to the current format"
fi
