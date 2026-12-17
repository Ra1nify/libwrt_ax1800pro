#!/usr/bin/env bash
# make defconfig 前后独立调用的配置修正。

remove_uhttpd_dependency() {
    local config_path="$BUILD_ROOT/.config"
    local luci_makefile_path="$BUILD_ROOT/feeds/luci/collections/luci/Makefile"

    if grep -q "CONFIG_PACKAGE_luci-app-quickfile=y" "$config_path"; then
        if [ -f "$luci_makefile_path" ]; then
            sed -i '/luci-light/d' "$luci_makefile_path"
            echo "Removed uhttpd (luci-light) dependency as luci-app-quickfile (nginx) is enabled."
        fi
    fi
}

verify_selected_packages() {
    local config_path="$BUILD_ROOT/.config"
    local required="wpad-mesh-mbedtls leigod-oss-core nikki luci-app-nikki mihomo-meta luci-theme-alpha luci-app-alpha-config luci-app-leigod luci-i18n-leigod-zh-cn luci-app-adguardhome luci-i18n-adguardhome-zh-cn luci-app-ksmbd ksmbd-server block-mount dnsmasq-full firewall4 kmod-tun kmod-ipt-tproxy kmod-nft-tproxy kmod-nf-tproxy kmod-nft-socket kmod-nft-compat ipset iptables-nft iptables-mod-tproxy ip-full conntrack ucode curl libpcap luci-app-bandix bandix"
    local forbidden="wpad-openssl wpad-mesh-openssl adguardhome"
    local pkg missing="" bad=""

    for pkg in $required; do
        if ! grep -q "^CONFIG_PACKAGE_${pkg}=y" "$config_path"; then
            missing="${missing} ${pkg}"
        fi
    done
    for pkg in $forbidden; do
        if grep -qE "^CONFIG_PACKAGE_${pkg}=[ym]" "$config_path"; then
            bad="${bad} ${pkg}"
        fi
    done
    if [ -n "$missing" ]; then
        echo "错误：以下必需包在 defconfig 后未被选中：$missing" >&2
        return 1
    fi
    if [ -n "$bad" ]; then
        echo "错误：以下冲突变体在 defconfig 后仍被选中：$bad" >&2
        return 1
    fi
    echo "必需包检查通过"
}
