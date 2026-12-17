#!/usr/bin/env bash

set -e
set -o errexit
set -o errtrace

error_handler() {
    echo "Error occurred in script at line: ${BASH_LINENO[0]}, command: '${BASH_COMMAND}'"
}

trap 'error_handler' ERR

REPO_URL=$1
REPO_BRANCH=$2
BUILD_DIR=$3
COMMIT_HASH=$4

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
BASE_PATH=${BASE_PATH:-$SCRIPT_DIR}
source "$SCRIPT_DIR/modules/lib/common.sh"

# 转换为绝对路径，避免后续 cd 后路径失效。
if [[ "$BUILD_DIR" != /* ]]; then
    BUILD_DIR="$(get_repo_root)/$BUILD_DIR"
fi

FEEDS_CONF="feeds.conf.default"
THEME_SET="alpha"
# Default LAN address seeded into config_generate. Override at build time
# by setting the LAN_ADDR environment variable (device .ini or CI env).
LAN_ADDR="${LAN_ADDR:-192.168.1.1}"


# 按静态职责加载模块，执行顺序仍由本脚本统一控制。
source "$SCRIPT_DIR/modules/lib/network.sh"
source "$SCRIPT_DIR/modules/repo.sh"
source "$SCRIPT_DIR/modules/feeds.sh"
source "$SCRIPT_DIR/modules/local_packages.sh"
source "$SCRIPT_DIR/modules/source_sync.sh"
source "$SCRIPT_DIR/modules/feed_fixes.sh"
source "$SCRIPT_DIR/modules/target_fixes.sh"
source "$SCRIPT_DIR/modules/netfilter_fixes.sh"
source "$SCRIPT_DIR/modules/default_settings.sh"
source "$SCRIPT_DIR/modules/luci_fixes.sh"
source "$SCRIPT_DIR/modules/service_fixes.sh"


# 阶段顺序不可随意调整：feeds install 前后依赖的目录不同。
stage_repo_checkout() {
    # 从干净的上游源码树开始，保证后续修正基线一致。
    clone_repo
    validate_build_repo
    cd "$BUILD_DIR"
    clean_up
    reset_feeds_conf
}

stage_upstream_feeds_update() {
    # 先生成上游 feeds/* 工作树。
    update_feeds
}

stage_feed_source_cleanup() {
    # 清理会与 vendored 包冲突的上游 feed 包。
    remove_unwanted_packages
    remove_tweaked_packages
}

stage_pre_install_source_fixes() {
    # 这里仅修改源码树与 feeds/*，不能依赖 package/feeds/*。
    fix_default_set
    fix_miniupnpd
    update_golang
    fix_mk_def_depends
    update_default_lan_addr

    remove_something_nss_kmod
    update_ath11k_fw
    change_cpuusage
    set_custom_task
    update_nss_pbuf_performance
    set_build_signature
    update_nss_diag
    update_dnsmasq_conf
    set_nginx_default_config
    update_uwsgi_limit_as
    update_nginx_ubus_module
}

stage_feeds_install() {
    # install 后才会生成 package/feeds/*。
    install_feeds
}

stage_post_install_package_fixes() {
    # 这里处理已安装到 package/feeds/* 的包和最终一致性检查。
    update_script_priority
    fix_netfilter_kmod_clash
    fix_quectel_cm
    # Local packages land after feeds install so the pre-symlink metadata
    # scan does not report their feed dependencies as missing.
    install_local_packages
    add_quickfile
}

main() {
    validate_runtime_files
    stage_repo_checkout
    stage_upstream_feeds_update
    stage_feed_source_cleanup
    stage_pre_install_source_fixes
    stage_feeds_install
    stage_post_install_package_fixes
}

main "$@"
