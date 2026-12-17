#!/usr/bin/env bash
# Vendored upstream replacements (see wrt_core/local_packages/README.md).

update_golang() {
    if [[ -d ./feeds/packages/lang/golang ]]; then
        echo "正在安装 vendored golang 软件包..."
        \rm -rf ./feeds/packages/lang/golang
        cp -a "$BASE_PATH/vendor/golang" ./feeds/packages/lang/golang
    fi
}

add_quickfile() {
    local target_dir="$BUILD_DIR/package/emortal/quickfile"
    echo "正在安装 vendored luci-app-quickfile..."
    \rm -rf "$target_dir"
    mkdir -p "$(dirname "$target_dir")"
    cp -a "$BASE_PATH/vendor/quickfile" "$target_dir"
}

fix_miniupnpd() {
    local miniupnpd_dir="$BUILD_DIR/feeds/packages/net/miniupnpd"
    local patch_file="999-change-default-leaseduration.patch"

    if [ -d "$miniupnpd_dir" ] && [ -f "$BASE_PATH/patches/$patch_file" ]; then
        install -Dm644 "$BASE_PATH/patches/$patch_file" "$miniupnpd_dir/patches/$patch_file"
    fi
}
