#!/usr/bin/env bash

get_feeds_path() {
    local feeds_path="$BUILD_DIR/$FEEDS_CONF"
    if [[ -f "$BUILD_DIR/feeds.conf" ]]; then
        feeds_path="$BUILD_DIR/feeds.conf"
    fi
    printf '%s\n' "$feeds_path"
}

update_feeds() {
    local FEEDS_PATH
    FEEDS_PATH=$(get_feeds_path)
    # Pinned feed revisions keep the build reproducible; refresh deliberately
    # by updating wrt_core/ci/feeds.conf.default.pinned.
    cp "$BASE_PATH/ci/feeds.conf.default.pinned" "$FEEDS_PATH"

    if [ ! -f "$BUILD_DIR/include/bpf.mk" ]; then
        touch "$BUILD_DIR/include/bpf.mk"
    fi

    network_retry ./scripts/feeds update -a
}

collect_feed_package_candidates() {
    local cfg mk

    # Packages selected by the device config and every config fragment.
    while IFS= read -r cfg; do
        sed -nE 's/^CONFIG_PACKAGE_([A-Za-z0-9_.+-]+)=[ym][[:space:]]*$/\1/p' "$cfg"
        sed -nE 's/^CONFIG_TARGET_DEVICE_PACKAGES_[A-Za-z0-9_]+="([^"]*)".*/\1/p' "$cfg" |
            tr ' ' '\n' | sed '/^$/d; s/^-//'
    done < <(find "$BASE_PATH/deconfig" -type f -name '*.config' | sort)

    # Dependencies declared by vendored packages (including host build deps
    # such as golang/host and rust/host, and conditional +PACKAGE_x:pkg deps).
    while IFS= read -r mk; do
        awk '
            {
                line = $0
                sub(/\r$/, "", line)
                while (line ~ /\\$/) {
                    sub(/\\$/, "", line)
                    if ((getline next_line) <= 0) break
                    sub(/\r$/, "", next_line)
                    line = line next_line
                }
                lines[++n] = line
            }
            END {
                for (i = 1; i <= n; i++) {
                    line = lines[i]
                    sub(/#.*/, "", line)
                    if (line !~ /(^|[^A-Za-z0-9_])[A-Za-z0-9_]*DEPENDS[[:space:]]*[:+?]?=/)
                        continue
                    gsub(/[+:,()\/={}$]/, " ", line)
                    count = split(line, words, /[[:space:]]+/)
                    for (j = 1; j <= count; j++)
                        if (words[j] ~ /^[A-Za-z0-9][A-Za-z0-9_.-]*$/)
                            print words[j]
                }
            }
        ' "$mk"
    done < <(find "$BASE_PATH/local_packages" "$BASE_PATH/vendor/quickfile" \
        -type f -name Makefile 2>/dev/null | sort)

    # Feed packages referenced by base-tree packages/luci.mk that are not
    # selected explicitly but must be present so metadata scans stay quiet.
    printf '%s\n' luci luci-i18n-base-zh-cn luci-base luci-lua-runtime \
        csstidy luasrcdiet ruby libev lm-sensors liblzma libpam libtirpc \
        libnetsnmp glib2 libgpiod
}

collect_feed_index_names() {
    local files=("$BUILD_DIR"/feeds/*.index)
    [ -e "${files[0]}" ] || return 0
    awk '
        /^Package:[[:space:]]/ { print $2 }
        /^Source-Makefile:[[:space:]]/ {
            path = $2
            sub(/\/Makefile$/, "", path)
            n = split(path, parts, "/")
            print parts[n]
        }
    ' "${files[@]}"
}

install_feeds() {
    local feed
    local candidates_file="$BUILD_DIR/tmp/.feed-candidates"
    local names_file="$BUILD_DIR/tmp/.feed-index-names"
    local -a selected_packages=()
    local -a all_packages_feeds=(nss_packages sqm_scripts_nss openwrt_bandix luci_app_bandix adguardhome_luci)

    network_retry ./scripts/feeds update -i

    # Small feeds are cheap to install completely; the large packages/luci
    # feeds only get the packages this device actually needs (plus deps, which
    # scripts/feeds resolves recursively).
    for feed in "${all_packages_feeds[@]}"; do
        ./scripts/feeds install -a -p "$feed" -f
    done

    mkdir -p "$BUILD_DIR/tmp"
    collect_feed_package_candidates | LC_ALL=C sort -u >"$candidates_file"
    collect_feed_index_names | LC_ALL=C sort -u >"$names_file"
    mapfile -t selected_packages < <(LC_ALL=C comm -12 "$candidates_file" "$names_file")
    rm -f "$candidates_file" "$names_file"

    if [ ${#selected_packages[@]} -gt 0 ]; then
        ./scripts/feeds install -f "${selected_packages[@]}"
    fi
}
