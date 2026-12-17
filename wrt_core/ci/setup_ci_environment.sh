#!/usr/bin/env bash
set -euo pipefail

source /etc/os-release
if [[ ${ID:-} != ubuntu || ${VERSION_CODENAME:-} != noble || $(dpkg --print-architecture) != amd64 ]]; then
    echo "CI build setup requires Ubuntu 24.04 (amd64)." >&2
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive
printf 'APT::Install-Recommends "false";\n' > /etc/apt/apt.conf.d/99-wrt-ci

if ! command -v curl >/dev/null || ! dpkg-query -W -f='${Status}' ca-certificates 2>/dev/null | grep -q 'install ok installed'; then
    apt-get update -y
    apt-get install -y ca-certificates curl
fi

# Vendored copy of ImmortalWrt's init_build_environment.sh (build-scripts@9a86a82f);
# refresh deliberately when the CI environment is intentionally updated.
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cp "$SCRIPT_DIR/init_build_environment.sh" "$tmp/init.sh"
sed -i -E '/^[[:blank:]]*apt full-upgrade -y /d; s/^([[:blank:]]*)apt /\1apt-get /' "$tmp/init.sh"

TMPDIR="$tmp" bash -e "$tmp/init.sh"
apt-get install -y dos2unix libfuse-dev
for tool in gcc g++ clang go node yarn gh ccache upx padjffs2 po2lmo; do
    command -v "$tool" >/dev/null || { echo "Missing WRT build tool: $tool" >&2; exit 1; }
done
apt-get clean
