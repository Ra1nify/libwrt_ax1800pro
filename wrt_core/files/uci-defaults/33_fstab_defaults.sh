#!/bin/sh
# Enable the seeded fstab entries for the internal eMMC layout so they
# auto-mount at boot: /app (p18, AdGuardHome data) and /opt (p20, temp
# storage) plus the p19 swap partition. The /overlay and /rom root entries
# stay disabled (handled by preinit/mount_root).

mkdir -p /app /opt

i=0
while uci -q get "fstab.@mount[$i]" >/dev/null 2>&1; do
	t=$(uci -q get "fstab.@mount[$i].target")
	case "$t" in
		/app|/opt) uci set "fstab.@mount[$i].enabled=1" ;;
	esac
	i=$((i + 1))
done

i=0
while uci -q get "fstab.@swap[$i]" >/dev/null 2>&1; do
	d=$(uci -q get "fstab.@swap[$i].device")
	case "$d" in
		*mmcblk0p19) uci set "fstab.@swap[$i].enabled=1" ;;
	esac
	i=$((i + 1))
done

uci commit fstab
exit 0
