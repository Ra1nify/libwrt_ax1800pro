#!/usr/bin/env bash

set -e

# 所有构建路径以脚本所在仓库为锚，不依赖调用目录。
REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BASE_PATH="$REPO_ROOT/wrt_core"

Dev=$1
Build_Mod=$2

if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <device> [debug|config_preview]" >&2
    exit 1
fi

validate_build_mode() {
    case "$Build_Mod" in
        ""|debug|config_preview)
            return 0
            ;;
        *)
            echo "Error: unsupported build mode: $Build_Mod" >&2
            echo "Usage: $0 <device> [debug|config_preview]" >&2
            exit 1
            ;;
    esac
}

CONFIG_FILE="$BASE_PATH/deconfig/$Dev.config"
INI_FILE="$BASE_PATH/compilecfg/$Dev.ini"

if [[ ! -f $CONFIG_FILE ]]; then
    echo "Config not found: $CONFIG_FILE"
    exit 1
fi

if [[ ! -f $INI_FILE ]]; then
    echo "INI file not found: $INI_FILE"
    exit 1
fi

validate_build_mode

BASE_CONFIG_FILE="$BASE_PATH/deconfig/common/compile_base.config"
CONFIG_FRAGMENT_DIR="$BASE_PATH/deconfig/common"
DEFAULT_CONFIG_FRAGMENTS=()
ADD_CONFIG_FRAGMENT_LIST=()
REMOVE_CONFIG_FRAGMENT_LIST=()
EFFECTIVE_CONFIG_FRAGMENTS=()

source "$BASE_PATH/modules/lib/common.sh"
source "$BASE_PATH/modules/config.sh"
source "$BASE_PATH/modules/post_config_fixes.sh"
if [[ ! -f "$BASE_CONFIG_FILE" ]]; then
    echo "Base config not found: $BASE_CONFIG_FILE" >&2
    exit 1
fi

# 读取设备元信息，确定上游源码和构建目录。
REPO_URL=$(read_ini_by_key "REPO_URL")
REPO_BRANCH=$(read_ini_by_key "REPO_BRANCH")
REPO_BRANCH=${REPO_BRANCH:-main}
BUILD_DIR=$(read_ini_by_key "BUILD_DIR")
COMMIT_HASH=$(read_ini_by_key "COMMIT_HASH")
COMMIT_HASH=${COMMIT_HASH:-none}
if [[ -z "${LAN_ADDR:-}" ]]; then
    LAN_ADDR=$(read_ini_by_key "LAN_ADDR")
    if [[ -n "$LAN_ADDR" ]]; then
        export LAN_ADDR
    fi
fi

resolve_config_fragments

if [[ $Build_Mod == "config_preview" ]]; then
    print_config_preview
    exit 0
fi

if [[ -d "$REPO_ROOT/action_build" ]]; then
    # GitHub Actions 使用 action_build 作为固定构建目录。
    BUILD_DIR="action_build"
fi
if [[ -z "$BUILD_DIR" ]]; then
    echo "BUILD_DIR is not configured in $INI_FILE" >&2
    exit 1
fi
BUILD_ROOT="$BUILD_DIR"
[[ "$BUILD_ROOT" == /* ]] || BUILD_ROOT="$REPO_ROOT/$BUILD_ROOT"

"$BASE_PATH/update.sh" "$REPO_URL" "$REPO_BRANCH" "$BUILD_ROOT" "$COMMIT_HASH"

apply_config
print_config_fragment_summary
remove_uhttpd_dependency

cd "$BUILD_ROOT"
make defconfig

if [[ $Build_Mod == "debug" ]]; then
    exit 0
fi

verify_selected_packages

TARGET_DIR="$BUILD_ROOT/bin/targets"
if [[ -d $TARGET_DIR ]]; then
    find "$TARGET_DIR" -type f \( -name "*.bin" -o -name "*.manifest" -o -name "*efi.img.gz" -o -name "*.itb" -o -name "*.fip" -o -name "*.ubi" -o -name "*rootfs.tar.gz" \) -exec rm -f {} +
fi

make download -j$(($(nproc) * 2))
make -j$(($(nproc) + 1)) IGNORE_ERRORS=1
make -j$(($(nproc) + 1)) || make -j1 V=s

FIRMWARE_DIR="$BASE_PATH/../firmware"
\rm -rf "$FIRMWARE_DIR"
mkdir -p "$FIRMWARE_DIR"
find "$TARGET_DIR" -type f \( -name "*.bin" -o -name "*.manifest" -o -name "*efi.img.gz" -o -name "*.itb" -o -name "*.fip" -o -name "*.ubi" -o -name "*rootfs.tar.gz" \) -exec cp -f {} "$FIRMWARE_DIR/" \;
\rm -f "$BASE_PATH/../firmware/Packages.manifest" 2>/dev/null

if [[ -d action_build && -z "${CI:-}" ]]; then
    make clean
fi
