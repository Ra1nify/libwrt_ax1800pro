#!/usr/bin/env bash
# In-tree OpenWrt packages copied into the build tree before defconfig.

install_local_packages() {
    local src="$BASE_PATH/local_packages"
    local dst="$BUILD_DIR/package"
    local dir

    [ -d "$src" ] || return 0
    [ -d "$dst" ] || mkdir -p "$dst"

    for dir in "$src"/*; do
        [ -d "$dir" ] || continue
        rm -rf "$dst/$(basename "$dir")"
        cp -a "$dir" "$dst/"
        echo "已安装本地软件包: $(basename "$dir")"
    done
}
