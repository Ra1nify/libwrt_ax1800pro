#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
echo "Feeds fixture: $WORK"

BASE_PATH="$WORK/wrt_core"
BUILD_DIR="$WORK/build"
FEEDS_CONF="feeds.conf.default"
mkdir -p "$BASE_PATH/deconfig/common" "$BASE_PATH/local_packages/demo" \
    "$BASE_PATH/vendor/quickfile/demo" "$BUILD_DIR/tmp" "$BUILD_DIR/feeds" "$BUILD_DIR/scripts"

cat >"$BASE_PATH/deconfig/demo.config" <<'EOF'
CONFIG_PACKAGE_demo-feed-app=y
CONFIG_PACKAGE_base-only=y
CONFIG_PACKAGE_demo-feed-app_INCLUDE_OPT=y
CONFIG_TARGET_DEVICE_PACKAGES_x_y="wpad-mesh-mbedtls -kmod-excluded"
EOF
cat >"$BASE_PATH/deconfig/common/fragment.config" <<'EOF'
CONFIG_PACKAGE_extra-feed-pkg=m
EOF
cat >"$BASE_PATH/local_packages/demo/Makefile" <<'EOF'
PKG_NAME:=demo-local
PKG_BUILD_DEPENDS:=golang/host rust/host
DEPENDS:=+luci-base \
	+PACKAGE_demo_INCLUDE_X:conditional-feed-dep
EOF
cat >"$BASE_PATH/vendor/quickfile/demo/Makefile" <<'EOF'
LUCI_DEPENDS:=+luci-nginx +demo-local
EOF

# Minimal feed index metadata: package names and Source-Makefile entries.
cat >"$BUILD_DIR/feeds/packages.index" <<'EOF'
Source-Makefile: feeds/packages/net/extra-feed-pkg/Makefile
Package: extra-feed-pkg
Source-Makefile: feeds/packages/lang/golang/Makefile
Package: golang
Source-Makefile: feeds/packages/lang/csstidy/Makefile
Package: csstidy
Source-Makefile: feeds/packages/net/golang-host-only/Makefile
Package: rust
Source-Makefile: feeds/packages/net/demo-conditional/Makefile
Package: conditional-feed-dep
Source-Makefile: feeds/packages/net/hostapd/Makefile
Package: wpad-mesh-mbedtls
EOF
cat >"$BUILD_DIR/feeds/luci.index" <<'EOF'
Source-Makefile: feeds/luci/applications/demo-feed-app/Makefile
Package: demo-feed-app
Source-Makefile: feeds/luci/modules/luci-base/Makefile
Package: luci-base
Source-Makefile: feeds/luci/collections/luci-nginx/Makefile
Package: luci-nginx
Source-Makefile: feeds/luci/collections/luci/Makefile
Package: luci
Source-Makefile: feeds/luci/modules/luci-lua-runtime/Makefile
Package: luci-lua-runtime
EOF
cat >"$BUILD_DIR/feeds/nss_packages.index" <<'EOF'
Source-Makefile: feeds/nss_packages/qca-nss-drv/Makefile
Package: kmod-qca-nss-drv
EOF
cat >"$BUILD_DIR/scripts/feeds" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FEEDS_STUB_LOG"
EOF
chmod +x "$BUILD_DIR/scripts/feeds"
export FEEDS_STUB_LOG="$WORK/feeds-calls.log"
export NETWORK_RETRY_MAX=1 NETWORK_RETRY_DELAY=0

source "$ROOT/wrt_core/modules/lib/network.sh"
source "$ROOT/wrt_core/modules/feeds.sh"
cd "$BUILD_DIR"
install_feeds

echo "--- feeds calls ---"
cat "$FEEDS_STUB_LOG"

grep -qx 'update -i' "$FEEDS_STUB_LOG"
for feed in nss_packages sqm_scripts_nss openwrt_bandix luci_app_bandix; do
    grep -qx "install -a -p $feed -f" "$FEEDS_STUB_LOG"
done
selective=$(grep '^install -f ' "$FEEDS_STUB_LOG")
for pkg in demo-feed-app extra-feed-pkg wpad-mesh-mbedtls golang rust luci-base \
    luci-nginx luci-lua-runtime csstidy luci conditional-feed-dep; do
    [[ " $selective " == *" $pkg "* ]] || { echo "FAIL: missing candidate $pkg in: $selective" >&2; exit 1; }
done
for pkg in base-only demo-feed-app_INCLUDE_OPT demo-local kmod-excluded sing-box; do
    [[ " $selective " != *" $pkg "* ]] || { echo "FAIL: unexpected candidate $pkg in: $selective" >&2; exit 1; }
done
echo "PASS: selective feeds install filters candidates against feed indexes"
