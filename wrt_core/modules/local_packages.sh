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

    install_cloud_packages
}

install_cloud_packages() {
    # Repos whose package Makefile sits at the repo root cannot go through
    # the feeds index scan; clone them at their pinned ref instead.
    local pins="$BASE_PATH/ci/cloud_packages.pinned"
    local dst="$BUILD_DIR/package"
    local name urlref url ref

    [ -f "$pins" ] || return 0
    [ -d "$dst" ] || mkdir -p "$dst"

    while read -r name urlref; do
        case "$name" in
            ''|'#'*) continue ;;
        esac
        url="${urlref%%^*}"
        ref="${urlref##*^}"
        rm -rf "$dst/$name"
        echo "克隆云端软件包: $name @ $ref"
        git_retry clone --depth 1 "$url" "$dst/$name"
        git_retry -C "$dst/$name" fetch --depth 1 origin "$ref"
        # FETCH_HEAD, not $ref: fetching a tag that is not already present
        # from the shallow clone does not create a local tag ref.
        git -C "$dst/$name" -c advice.detachedHead=false checkout -q FETCH_HEAD
        rm -rf "$dst/$name/.git"
    done < "$pins"
}
