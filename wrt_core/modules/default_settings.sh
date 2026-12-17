#!/usr/bin/env bash
# 系统默认设置与初始 distfeeds。

fix_default_set() {
    # 替换默认主题依赖，并注入系统设置和目标平台通用补丁。
    if [ -d "$BUILD_DIR/feeds/luci/collections/" ]; then
        find "$BUILD_DIR/feeds/luci/collections/" -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-$THEME_SET/g" {} \;
    fi

    install -Dm544 "$BASE_PATH/files/uci-defaults/991_custom_settings" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/991_custom_settings"
    install -Dm544 "$BASE_PATH/files/uci-defaults/31_luci-theme-alpha.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/31_luci-theme-alpha.sh"
    install -Dm544 "$BASE_PATH/files/uci-defaults/32_nikki_defaults.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/32_nikki_defaults.sh"
    install -Dm544 "$BASE_PATH/files/uci-defaults/33_fstab_defaults.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/33_fstab_defaults.sh"
    install -Dm544 "$BASE_PATH/files/uci-defaults/34_watchcat_defaults.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/34_watchcat_defaults.sh"
    install -Dm544 "$BASE_PATH/files/uci-defaults/35_adguardhome_defaults.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/35_adguardhome_defaults.sh"
    install -Dm644 "$BASE_PATH/files/rpcd-acl/ha-full.json" "$BUILD_DIR/package/base-files/files/usr/share/rpcd/acl.d/ha-full.json"
    install -Dm544 "$BASE_PATH/files/uci-defaults/992_set-wifi-uci.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/992_set-wifi-uci.sh"
    install -Dm544 "$BASE_PATH/files/uci-defaults/99zz-distfeeds-cleanup.sh" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/99zz-distfeeds-cleanup.sh"
    if [ -f "$BASE_PATH/files/apk-keys/leigod-apk.rsa.pub" ]; then
        install -Dm644 "$BASE_PATH/files/apk-keys/leigod-apk.rsa.pub" "$BUILD_DIR/package/base-files/files/etc/apk/keys/leigod-apk.rsa.pub"
    fi

    if [ -f "$BUILD_DIR/package/emortal/autocore/files/tempinfo" ]; then
        if [ -f "$BASE_PATH/files/misc/tempinfo" ]; then
            \cp -f "$BASE_PATH/files/misc/tempinfo" "$BUILD_DIR/package/emortal/autocore/files/tempinfo"
        fi
    fi
}
