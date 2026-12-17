#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
echo "Runtime fixture: $WORK"
BASE_PATH="$ROOT/wrt_core"
BUILD_DIR="$WORK/build"
REPO_URL=https://example.invalid/source.git
REPO_BRANCH=main
THEME_SET=alpha
source "${COMMON_MODULE_PATH:-$BASE_PATH/modules/lib/common.sh}"
source "$BASE_PATH/modules/default_settings.sh"
source "$BASE_PATH/modules/target_fixes.sh"
source "${SERVICE_FIXES_MODULE:-$BASE_PATH/modules/service_fixes.sh}"
validate_runtime_files

check_install() {
    cmp "$BASE_PATH/files/$1" "$BUILD_DIR/$2"
    [[ $(stat -c %a "$BUILD_DIR/$2") == "$3" ]]
}

mkdir -p "$BUILD_DIR/target/linux/qualcommax"
mkdir -p "$BUILD_DIR/package/kernel/mac80211/files"
mkdir -p "$BUILD_DIR/package/emortal/autocore/files"
touch "$BUILD_DIR/package/kernel/mac80211/files/nss_diag.sh"
touch "$BUILD_DIR/package/emortal/autocore/files/tempinfo"
chmod 600 "$BUILD_DIR/package/emortal/autocore/files/tempinfo"
fix_default_set
change_cpuusage
update_nss_diag
check_install uci-defaults/991_custom_settings package/base-files/files/etc/uci-defaults/991_custom_settings 544
check_install uci-defaults/992_set-wifi-uci.sh package/base-files/files/etc/uci-defaults/992_set-wifi-uci.sh 544
check_install sbin/cpuusage target/linux/qualcommax/base-files/sbin/cpuusage 755
check_install sbin/nss_diag.sh package/kernel/mac80211/files/nss_diag.sh 755
check_install misc/tempinfo package/emortal/autocore/files/tempinfo 600
check_install uci-defaults/31_luci-theme-alpha.sh package/base-files/files/etc/uci-defaults/31_luci-theme-alpha.sh 544
check_install uci-defaults/32_nikki_defaults.sh package/base-files/files/etc/uci-defaults/32_nikki_defaults.sh 544
check_install uci-defaults/33_fstab_defaults.sh package/base-files/files/etc/uci-defaults/33_fstab_defaults.sh 544
check_install uci-defaults/34_watchcat_defaults.sh package/base-files/files/etc/uci-defaults/34_watchcat_defaults.sh 544
check_install uci-defaults/35_adguardhome_defaults.sh package/base-files/files/etc/uci-defaults/35_adguardhome_defaults.sh 544
echo "PASS: ten runtime files retain their installed content and modes"


mkdir "$WORK/core"
cp -a "$BASE_PATH/modules" "$WORK/core/modules"
cp "$BASE_PATH/update.sh" "$WORK/core/update.sh"
if bash "$WORK/core/update.sh" "$REPO_URL" "$REPO_BRANCH" "$WORK/never-cloned" none >"$WORK/missing.log" 2>&1; then
    echo "FAIL: missing runtime source accepted" >&2
    exit 1
fi
grep -q '运行时源文件不存在' "$WORK/missing.log"
[[ ! -e "$WORK/never-cloned" ]]
echo "PASS: missing runtime source fails before repository checkout"
