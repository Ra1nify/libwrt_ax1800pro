# libwrt_ax1800pro

[中文 README](README.CN.md)

Single-device LiBwrt firmware build repo for the JDCloud RE-SS-01 (AX1800 Pro): clone upstream → apply config fragments and local patches → build → firmware output in `firmware/`. Upstream is LiBwrt `openwrt-6.x` branch `25.12-nss`; `COMMIT_HASH` and feeds are pinned by commit (see the device `.ini` and `wrt_core/ci/feeds.conf.default.pinned`).

## Build

Main path: manually trigger the **Build WRT** workflow on GitHub Actions:

| Input | Description |
|---|---|
| `model` | Device config name (only `jdcloud_ipq60xx_libwrt`) |
| `add_fragments` / `remove_fragments` | Temporarily add/remove config fragments, comma-separated |
| `runner_cores` | Runner cores, default `4` (standard free tier); `2`/`8`/`16` map to `build-<n>c` labels and require pre-created large runners (Team/enterprise organizations only) |
| `publish_release` | On success, package all kmods and publish a GitHub Release; otherwise upload build artifacts |

Local build:

```bash
./build.sh jdcloud_ipq60xx_libwrt            # full build
./build.sh jdcloud_ipq60xx_libwrt debug      # stop after make defconfig
./build.sh jdcloud_ipq60xx_libwrt config_preview  # preview fragment assembly only, no clone
```

Local builds require Ubuntu 24.04 and the full build dependencies (list: the ImmortalWrt environment script called by `wrt_core/ci/setup_ci_environment.sh`). The `ADD_CONFIG_FRAGMENTS` / `REMOVE_CONFIG_FRAGMENTS` environment variables match the Actions inputs.

## Feature overview

| Core feature | Description |
|---|---|
| NSS hardware acceleration | Qualcomm NSS data-plane offload and memory tuning (`nss` fragment) |
| Alpha theme | Alpha OS theme and theme configuration page (background, transparency, ...) |
| Nikki transparent proxy | Mihomo core with LuCI management; explicit-proxy ports only by default, interception rules off by default |
| Leigod accelerator | Leigod LuCI + OSS core, TUN / nftables TPROXY data plane, coexists with the proxy |
| AdGuard Home | LuCI plugin referenced via a remote feed; the core binary is downloaded and managed from the plugin page at runtime |
| eMMC & storage | eMMC health monitoring, disk management, quickfile and USB external storage support |

See `MANIFEST.md` for the full base/specialized package list and key dependencies.

## Configuration layout

Each device is defined by two files; this repo keeps one:

| File | Purpose |
|---|---|
| `wrt_core/compilecfg/jdcloud_ipq60xx_libwrt.ini` | Upstream repo and branch, build directory, default config fragments |
| `wrt_core/deconfig/jdcloud_ipq60xx_libwrt.config` | Target platform, device and package selection |

At build time the configuration is assembled in order: `wrt_core/deconfig/common/compile_base.config` (always applied, cannot be removed) → device `.config` → effective fragments. Default fragments are `nss,usb,emmc,basics,leigod,proxy`:

- `nss`: NSS driver and memory configuration
- `usb`: USB drivers and external filesystem support
- `emmc`: eMMC health monitoring, quickfile and disk management packages
- `basics`: basic CLI and diagnostic tools, ksmbd file sharing, traffic statistics
- `leigod`: Leigod accelerator (`luci-app-leigod`, `leigod-oss-core`) and its network-data-plane dependencies
- `proxy`: Nikki/Mihomo transparent proxy (explicit-proxy ports only by default, interception rules off by default)

Scripts under `wrt_core/files/uci-defaults/` write runtime defaults on first boot (Alpha theme, Nikki parameters, eMMC automount, watchcat offline self-healing, dropbear and conntrack tuning, Wi-Fi defaults).

## Third-party sources

Packages enter through feeds and vendored snapshots: upstream feeds and bandix (the two timsaya repos) are pinned by commit in `wrt_core/ci/feeds.conf.default.pinned`; the remaining third-party packages (Nikki, Alpha theme, eMMC health, diskman, quickfile, golang, ...) are in-tree snapshots. AdGuard Home ships only its LuCI plugin, and Leigod ships its LuCI app plus OSS core: all three come from cloud repos cloned at build time and pinned by release tag in `wrt_core/ci/cloud_packages.pinned` (`luci-app-adguardhome` ^v1.22, `luci-app-leigod`/`leigod-oss-core` ^v2.5.5); the AdGuard Home core binary is downloaded at runtime from the LuCI page. Config fragments only handle Kconfig selection.

## Directory layout

- `build.sh`: build entry point (device and mode arguments, fragment assembly, build, firmware collection)
- `MANIFEST.md`: package manifest — base packages, specialized packages, key dependencies and kernel module groups
- `wrt_core/update.sh` and `wrt_core/modules/`: vendored package installation, feed handling, platform and service fixes (fixed stage order, see `update.sh`)
- `wrt_core/ci/`: GitHub Actions environment setup (vendored environment script), upstream pre-clone, pinned feeds list
- `wrt_core/compilecfg/`, `wrt_core/deconfig/`: device metadata and config fragments
- `wrt_core/local_packages/` and `wrt_core/vendor/`: vendored third-party snapshots and replacement files (golang, quickfile, ath11k Makefile)
- `wrt_core/files/`: runtime files entering the image (uci-defaults, sbin tools, rpcd ACLs, misc templates)
- `wrt_core/patches/`: upstream patches (currently only the miniupnpd UPnP lease-time adjustment)
- `tests/`: offline test scripts, run manually, e.g. `bash tests/build_config.sh`

## Runner cores

Standard GitHub-hosted runners have 4 cores. `runner_cores` values `2`/`8`/`16` map to labels `build-2c`/`build-8c`/`build-16c`, which must exist as large runners granted access to this repository.

## Screenshots

![Status overview](screenshots/overview.png)

| Status | System | Services | Network |
|---|---|---|---|
| ![Status menu](screenshots/sidebar-status.png) | ![System menu](screenshots/sidebar-system.png) | ![Services menu](screenshots/sidebar-services.png) | ![Network menu](screenshots/sidebar-network.png) |

![Alpha theme configuration](screenshots/alpha-config.png)
