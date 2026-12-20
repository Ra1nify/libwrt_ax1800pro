#!/bin/sh
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
. /usr/share/AdGuardHome/update_env.sh
. /usr/share/AdGuardHome/libagh.sh
binpath=$(uci get AdGuardHome.AdGuardHome.binpath)
if [ -z "$binpath" ]; then
uci set AdGuardHome.AdGuardHome.binpath="/tmp/AdGuardHome/AdGuardHome"
binpath="/tmp/AdGuardHome/AdGuardHome"
fi
mkdir -p ${binpath%/*}
upxflag=$(uci get AdGuardHome.AdGuardHome.upxflag 2>/dev/null)

# Optional proxy for update checks and downloads.  Empty or invalid values
# are ignored so a typo cannot break the update.
update_proxy=$(normalize_update_proxy "$(uci get AdGuardHome.AdGuardHome.update_proxy 2>/dev/null)")
if [ -n "$update_proxy" ]; then
	export http_proxy="$update_proxy"
	export https_proxy="$update_proxy"
	export all_proxy="$update_proxy"
fi

# Optional GitHub mirror prefix, e.g. ghproxy.com.  Mirrors are used as
# https://<mirror>/https://github.com/... which is the common proxy layout.
update_mirror=$(normalize_update_mirror "$(uci get AdGuardHome.AdGuardHome.update_mirror 2>/dev/null)")
if [ -n "$update_mirror" ]; then
	GITHUB_BASES="$(github_base_url "$update_mirror") https://github.com"
	GITHUB_API_BASES="$(github_api_base_url "$update_mirror") https://api.github.com"
else
	GITHUB_BASES="$(github_base_url "")"
	GITHUB_API_BASES="$(github_api_base_url "")"
fi

ensure_downloader(){
	echo "Checking for wget or curl..."
	command -v curl >/dev/null 2>&1 && return 0
	command -v wget >/dev/null 2>&1 && return 0
	agh_pkg_update || { echo "Failed to update package index"; EXIT 1; }
	if [ "$(agh_pkg_manager)" = "apk" ]; then
		agh_pkg_install wget-ssl || agh_pkg_install wget || true
	else
		opkg remove wget wget-nossl --force-depends >/dev/null 2>&1
		agh_pkg_install wget || true
	fi
	command -v curl >/dev/null 2>&1 && return 0
	command -v wget >/dev/null 2>&1 && return 0
	agh_pkg_install curl || true
	command -v curl >/dev/null 2>&1 && return 0
	command -v wget >/dev/null 2>&1 && return 0
	echo "Error: curl and wget not found"
	EXIT 1
}

# Resolve the tag of the newest stable release from a GitHub repository
# ("owner/repo").  The API is only a last resort here: api.github.com allows
# 60 unauthenticated requests per hour per source IP, which a shared proxy exit
# (OpenClash, mihomo, ...) exhausts quickly, and the update then aborts with
# "Failed to check latest version".  Following the releases/latest redirect is
# unlimited and, unlike releases.atom, it skips pre-releases.
latest_release_tag(){
	local repo="$1" tag="" base
	# Try the mirror first and fall back to GitHub (and its API) so a broken
	# mirror cannot block updates.
	for base in $GITHUB_BASES; do
		if which curl >/dev/null 2>&1; then
			tag="$(curl -k -sIL -m 20 --retry 2 -o /dev/null -w '%{url_effective}' "$base/$repo/releases/latest" 2>/dev/null | sed -n 's#.*/tag/##p')"
		fi
		if [ -z "$tag" ] && which wget >/dev/null 2>&1; then
			tag="$(wget -nv --no-check-certificate -T 20 --spider --server-response "$base/$repo/releases/latest" 2>&1 | awk 'tolower($1)=="location:"{print $NF}' | sed -n 's#.*/tag/##p' | tail -n 1)"
		fi
		[ -n "$tag" ] && break
	done
	if [ -z "$tag" ]; then
		for base in $GITHUB_API_BASES; do
			tag="$(agh_fetch "$base/repos/$repo/releases/latest" 2>/dev/null | grep -E 'tag_name' | head -n 1 | cut -d '"' -f4)"
			[ -n "$tag" ] && break
		done
	fi
	echo "$tag" | tr -d '[:space:]'
}

# Fetch the SHA256 published in the GitHub release metadata for one asset.
fetch_asset_digest(){
	local name="$1" base json digest
	for base in $GITHUB_API_BASES; do
		json=$(agh_fetch "$base/repos/AdguardTeam/AdGuardHome/releases/tags/$latest_ver" 2>/dev/null)
		[ -n "$json" ] || continue
		digest=""
		if command -v jsonfilter >/dev/null 2>&1; then
			digest=$(printf '%s' "$json" | jsonfilter -e "@.assets[?(@.name=='$name')].digest" 2>/dev/null | sed 's/^sha256://' | head -n 1)
		fi
		if [ -z "$digest" ]; then
		digest=$(printf '%s\n' "$json" | awk -v name="$name" '
			BEGIN { want = "\"name\": \"" name "\"" }
			index($0, want) { found = 1; next }
			found && /^    }/ { exit }
			found && match($0, /sha256:[0-9a-f]+/) { print substr($0, RSTART + 7, RLENGTH - 7); exit }
		')
		fi
		[ -n "$digest" ] && { echo "$digest"; return 0; }
	done
	return 1
}

check_latest_version(){
	ensure_downloader
	echo "Check for update..."
	latest_ver="$(latest_release_tag AdguardTeam/AdGuardHome)"

	if [ -z "${latest_ver}" ]; then
		echo "Failed to check latest version, please try again later." && EXIT 1
	fi
	local_ver="$($binpath --version 2>/dev/null | grep -m 1 -oE '[v]{0,1}[0-9]+[.][Bbeta0-9\.\-]+')"
	echo "Local version: ${local_ver}. Latest version: ${latest_ver}."
	if [ "${latest_ver}"x != "${local_ver}"x ] || [ "$1" == "force" ]; then
		doupdate_core
	else
		echo "You're already using the latest version."
		if [ ! -z "$upxflag" ]; then
			filesize=$(ls -l $binpath | awk '{ print $5 }')
			if [ $filesize -gt 8000000 ]; then
				doupx
				mkdir -p "/tmp/AdGuardHomeupdate/AdGuardHome" >/dev/null 2>&1
				rm -fr /tmp/AdGuardHomeupdate/AdGuardHome/${binpath##*/}
				/tmp/upx-${upx_latest_ver}-${Arch}_linux/upx $upxflag $binpath -o /tmp/AdGuardHomeupdate/AdGuardHome/${binpath##*/}
				rm -rf /tmp/upx-${upx_latest_ver}-${Arch}_linux
				/etc/init.d/AdGuardHome stop nobackup
				rm $binpath
				mv -f /tmp/AdGuardHomeupdate/AdGuardHome/${binpath##*/} $binpath
				/etc/init.d/AdGuardHome start
				echo "Finished"
			fi
		fi
		EXIT 0
	fi
}

# Sets um (uname -m) and OPENWRT_ARCH (its base flavour from os-release).
detect_arch(){
	um="$(uname -m)"
	OPENWRT_ARCH="$(awk -F'=' '/^OPENWRT_ARCH=/{gsub(/"/,"",$2); split($2,a,"_"); print a[1]}' /etc/os-release 2>/dev/null)"
}

doupx(){
	echo "Start running upx. It may take some time..."

	detect_arch
	case "$um" in
		i386)    Arch="i386" ;;
		i686)    Arch="i386"; echo "i686 use $Arch may have bug" ;;
		x86_64)  Arch="amd64" ;;
		aarch64) Arch="arm64" ;;
		arm*)    Arch="arm" ;;
		mips*)
			case "$OPENWRT_ARCH" in
				mips64el) Arch="mipsel"; echo "mips64el use $Arch may have bug" ;;   # 64‑bit little‑endian
				mips64)   Arch="mips"; echo "mips64 use $Arch may have bug"   ;;   # 64‑bit big‑endian
				mipsel)   Arch="mipsel"   ;;   # 32‑bit little‑endian
				mips)     Arch="mips"     ;;   # 32‑bit big‑endian
				*) echo "Error: unknown OpenWrt MIPS flavour '$OPENWRT_ARCH'"; exit 1 ;;
			esac
			;;
		ppc*) Arch="powerpc64le" ;;
		*) echo "Error: $um is not supported"; exit 1 ;;
	esac
	upx_ver="$(latest_release_tag upx/upx)"
	upx_latest_ver="${upx_ver#v}"
	upx_url="https://github.com/upx/upx/releases/download/v${upx_latest_ver}/upx-${upx_latest_ver}-${Arch}_linux.tar.xz"
	if [ -n "$update_mirror" ]; then
		agh_download "https://$update_mirror/$upx_url" /tmp/upx-${upx_latest_ver}-${Arch}_linux.tar.xz 2>&1 ||
			agh_download "$upx_url" /tmp/upx-${upx_latest_ver}-${Arch}_linux.tar.xz 2>&1
	else
		agh_download "$upx_url" /tmp/upx-${upx_latest_ver}-${Arch}_linux.tar.xz 2>&1
	fi
	#tar xvJf
	which xz || (
		agh_pkg_update >/dev/null 2>&1
		if [ "$(agh_pkg_manager)" = "apk" ]; then
			agh_pkg_install xz-utils || agh_agh_pkg_install xz
		else
			agh_pkg_install xz
		fi
	) || (echo "Failed to install xz, it's required for installing upx." && EXIT 1)
	mkdir -p /tmp/upx-${upx_latest_ver}-${Arch}_linux
	xz -d -c /tmp/upx-${upx_latest_ver}-${Arch}_linux.tar.xz| tar -x -C "/tmp" >/dev/null 2>&1
	if [ ! -e "/tmp/upx-${upx_latest_ver}-${Arch}_linux/upx" ]; then
		echo "Failed to download upx."
		EXIT 1
	fi
	rm /tmp/upx-${upx_latest_ver}-${Arch}_linux.tar.xz
}

doupdate_core(){
	echo "Updating core..."
	mkdir -p "/tmp/AdGuardHomeupdate"
	rm -rf /tmp/AdGuardHomeupdate/* >/dev/null 2>&1
	Arch=$(uci -q get AdGuardHome.AdGuardHome.arch)
	if [ -z "$Arch" ]; then
	detect_arch
	case "$um" in
		i386|i686)     Arch="386" ;;
		x86_64)        Arch="amd64" ;;
		aarch64)       Arch="arm64" ;;
		armv5*)        Arch="armv5" ;;
		armv6*)        Arch="armv6" ;;
		armv7*|armv8l) Arch="armv7" ;;
		mips*)
			case "$OPENWRT_ARCH" in
				mips64el) Arch="mips64le_softfloat" ;;   # 64‑bit little‑endian
				mips64)   Arch="mips64_softfloat"   ;;   # 64‑bit big‑endian
				mipsel)   Arch="mipsle_softfloat"   ;;   # 32‑bit little‑endian
				mips)     Arch="mips_softfloat"     ;;   # 32‑bit big‑endian
				*) echo "Error: unknown OpenWrt MIPS flavour '$OPENWRT_ARCH'"; exit 1 ;;
			esac
			;;
		ppc*)          Arch="ppc64le" ;;
		riscv|riscv64) Arch="riscv64" ;;
		*) echo "Error: $um is not supported"; exit 1 ;;
	esac
	fi
	echo "Start download..."
	# The download URL is built from the resolved latest version and the
	# detected architecture; the mirror prefix (if any) is added below and
	# GitHub direct is the fallback.
	link="https://github.com/AdguardTeam/AdGuardHome/releases/download/${latest_ver}/AdGuardHome_linux_${Arch}.tar.gz"
	urls="$link"
	if [ -n "$update_mirror" ]; then
		urls="https://$update_mirror/$link $link"
	fi
	for url in $urls; do
		echo "Trying to download from: $url"
		agh_download "$url" "/tmp/AdGuardHomeupdate/${url##*/}" 2>&1
		if [ "$?" != "0" ]; then
			echo "Download failed. Trying next link..."
			rm -f /tmp/AdGuardHomeupdate/${url##*/}
		else
			success="1"
			link="$url"
			break
		fi
	done
	[ -z "$success" ] && echo "All downloads failed." && EXIT 1
	download_sum=$(sha256sum "/tmp/AdGuardHomeupdate/${link##*/}" | awk '{print $1}')
	expected_sum=$(fetch_asset_digest "${link##*/}")
	if [ -n "$expected_sum" ]; then
		if [ "$download_sum" != "$expected_sum" ]; then
			echo "SHA256 mismatch: expected $expected_sum, got $download_sum"
			rm -rf "/tmp/AdGuardHomeupdate"
			EXIT 1
		fi
		echo "SHA256 verified."
	else
		echo "SHA256: $download_sum (release digest not available, not verified)"
	fi
	if [ "${link##*.}" == "gz" ]; then
		tar -zxf "/tmp/AdGuardHomeupdate/${link##*/}" -C "/tmp/AdGuardHomeupdate/"
		if [ ! -e "/tmp/AdGuardHomeupdate/AdGuardHome" ]; then
			echo "Failed to download core."
			rm -rf "/tmp/AdGuardHomeupdate" >/dev/null 2>&1
			EXIT 1
		fi
		downloadbin="/tmp/AdGuardHomeupdate/AdGuardHome/AdGuardHome"
	else
		downloadbin="/tmp/AdGuardHomeupdate/${link##*/}"
	fi
	chmod 755 $downloadbin
	echo "Download successful."
	if [ -n "$upxflag" ]; then
		doupx
		/tmp/upx-${upx_latest_ver}-${Arch}_linux/upx $upxflag $downloadbin
		rm -rf /tmp/upx-${upx_latest_ver}-${Arch}_linux
	fi
	echo "Start copy to ${binpath}"
	/etc/init.d/AdGuardHome stop nobackup
	rm -f "$binpath"
	mv -f "$downloadbin" "$binpath"
	if [ "$?" == "1" ]; then
		echo "Error: mv failed. Maybe not enough space. Please use upx or change bin path to /tmp/AdGuardHome."
		EXIT 1
	fi
	/etc/init.d/AdGuardHome start
	rm -rf "/tmp/AdGuardHomeupdate" >/dev/null 2>&1
	echo "Core updated successfully. New version: ${latest_ver}."
	EXIT 0
}

EXIT(){
	agh_lock_release /tmp/AdGuardHome_update.lock
	[ "$1" != "0" ] && touch /var/run/AdG_update_error
	exit $1
}

main(){
	# A lock directory (see libagh.sh) instead of pgrep: an ancestor shell
	# whose command line contains the script path (ssh -c, cron) would
	# match pgrep as well.
	if ! agh_lock_acquire /tmp/AdGuardHome_update.lock; then
		echo "A task is already running."
		exit 2
	fi

	trap "EXIT 1" SIGTERM SIGINT
	rm /var/run/AdG_update_error 2>/dev/null

	check_latest_version $1
}

main $1
