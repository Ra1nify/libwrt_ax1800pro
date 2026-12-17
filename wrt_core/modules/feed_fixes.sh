#!/usr/bin/env bash
# feed 软件包源码与依赖修正。

remove_unwanted_packages() {
    # 移除与 vendored 包冲突或含递归 Kconfig 的未用上游包。
    local luci_packages=(
        "luci-app-passwall" "luci-app-ddns-go" "luci-app-rclone"
        "luci-app-daed" "luci-app-dae" "luci-app-alist" "luci-app-homeproxy"
        "luci-app-openclash" "luci-app-appfilter"
        "luci-app-msd_lite" "luci-app-unblockneteasemusic" "luci-app-adguardhome"
        "luci-app-fwknopd" "luci-app-diskman"
    )
    local packages_net=(
        "haproxy" "xray-core" "xray-plugin" "dns2socks" "hysteria" "fwknop"
        "mosdns" "adguardhome" "ddns-go" "naiveproxy" "shadowsocks-rust"
        "sing-box" "v2ray-core" "v2ray-geodata" "v2ray-plugin" "tuic-client"
        "chinadns-ng" "ipt2socks" "tcping" "simple-obfs"
        "dae" "daed" "geoview" "open-app-filter" "msd_lite"
    )
    local packages_sound=("squeezelite")
    for pkg in "${luci_packages[@]}"; do
        if [[ -d ./feeds/luci/applications/$pkg ]]; then
            \rm -rf ./feeds/luci/applications/$pkg
        fi
        if [[ -d ./feeds/luci/themes/$pkg ]]; then
            \rm -rf ./feeds/luci/themes/$pkg
        fi
    done

    for pkg in "${packages_net[@]}"; do
        if [[ -d ./feeds/packages/net/$pkg ]]; then
            \rm -rf ./feeds/packages/net/$pkg
        fi
    done

    for pkg in "${packages_sound[@]}"; do
        if [[ -d ./feeds/packages/sound/$pkg ]]; then
            \rm -rf ./feeds/packages/sound/$pkg
        fi
    done

    if [ -d "$BUILD_DIR/target/linux/qualcommax/base-files/etc/uci-defaults" ]; then
        find "$BUILD_DIR/target/linux/qualcommax/base-files/etc/uci-defaults/" -type f -name "99*.sh" -exec rm -f {} +
    fi
}

