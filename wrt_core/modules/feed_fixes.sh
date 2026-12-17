#!/usr/bin/env bash
# feed 软件包源码与依赖修正。

remove_unwanted_packages() {
    # Only remove upstream feed copies that shadow vendored/local packages
    # or must stay out of the image (the AdGuard Home core is LuCI-only here);
    # unrelated feed packages are never installed by install_feeds.
    local luci_packages=(
        "luci-app-adguardhome" "luci-app-diskman"
    )
    local packages_net=(
        "adguardhome"
    )
    local pkg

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

    if [ -d "$BUILD_DIR/target/linux/qualcommax/base-files/etc/uci-defaults" ]; then
        find "$BUILD_DIR/target/linux/qualcommax/base-files/etc/uci-defaults/" -type f -name "99*.sh" -exec rm -f {} +
    fi
}
