# Vendored packages

This project no longer follows upstream tips. Everything below is a frozen
snapshot; refresh deliberately by re-copying at a chosen commit, re-applying
the baked edits listed here, and updating this table plus the pinned feeds in
`../ci/feeds.conf.default.pinned` (and `COMMIT_HASH` in the device `.ini`).

Install path: `install_feeds` installs only the feed packages needed by this
device, then `install_local_packages` copies each top-level directory here
into `package/` (after feeds install, before `make defconfig`). Upstream feed
copies of packages that also exist here are deleted by
`remove_unwanted_packages` before the feed index is rebuilt.

## Snapshots in this directory

| Package | Source | Snapshot commit | Notes |
|---|---|---|---|
| `luci-app-adguardhome` | stevenjoezhang/luci-app-adguardhome (`luci-app-adguardhome/`) | `27d7beecc308f02c6d6f0a9c68420f531c9268d4` (v1.21) | fork of kongfl888; LuCI-only, core downloaded at runtime via the LuCI page. `.github`, `screenshots`, READMEs pruned; baked: `+luci-compat` added to `LUCI_DEPENDS`; `exchange` redirect status no longer resets to 0 when dnsmasq already left port 53; `upprotect` placeholders (`$binpath`) resolved after path variables are loaded. Core `adguardhome` package is NOT vendored and NOT preinstalled |
| `nikki` | nikkinikki-org/OpenWrt-nikki (`nikki/`) | `2f47af550bc2562f103b4966f494e456b0e0b931` | |
| `luci-app-nikki` | nikkinikki-org/OpenWrt-nikki (`luci-app-nikki/`) | `2f47af550bc2562f103b4966f494e456b0e0b931` | |
| `mihomo-meta` | nikkinikki-org/OpenWrt-nikki (`mihomo-meta/`) | `2f47af550bc2562f103b4966f494e456b0e0b931` | core binary downloaded by its Makefile |
| `luci-theme-alpha` | derisamedia/luci-theme-alpha | `16e0c038c09421236319a4cc369a1f3fc98e1ef4` | root screenshots (`ss*.png`, `mobileview*.png`) and `.github` pruned |
| `luci-app-alpha-config` | derisamedia/luci-app-alpha-config | `83fe832a325f9d5c3b434922320e7c1d859f614b` | `.github` pruned |
| `luci-app-arwi-dashboard` | derisamedia/luci-app-arwi-dashboard | `52728b9fcdc9a90996984a8b3d08f979f0b8895d` | `sha256sums.txt` (18MB), screenshots and `Arwi_Dashboard.png` pruned; baked: default `ping_host` changed 8.8.8.8 → 223.5.5.5 |
| `luci-app-leigod` | Ra1nify/luci-app-leigod | `d56c34e1fa7a3bacab2989638013947e99dde622` | `.github` pruned; exec bits baked on rpcd/init/uci-defaults/lib scripts; baked: removed unavailable optional `sing-box`/`clash-rs` build selections (runtime support untouched) |
| `leigod-oss-core` | Ra1nify/leigod-oss-core | `c8652d5284d64ce18ec0d7e245e65fc6e9b93974` | `.github` pruned |
| `luci-app-emmc-health` | adminchenyu/eMMC-Health | `f17cbea85ebcb9071b659ac7bafd2c56a9de7b3c` | `dist/` (prebuilt ipks), `tools/`, screenshots pruned; baked: `+luci-js-deps` removed from DEPENDS |
| `luci-app-diskman` | lisaac/luci-app-diskman (`applications/luci-app-diskman/`) | `c20df1d4f40d86e32fd919f33122b2a48f8a99b4` | baked: `ntfs-3g-utils` conditional DEPENDS line removed |

## Snapshots in `../vendor/` (installed by dedicated steps)

| Path | Source | Snapshot commit | Notes |
|---|---|---|---|
| `vendor/golang/` | sbwml/packages_lang_golang (27.x) | `f6dc3b9748b0ed1ed38933f913e1516e187868d2` | replaces `feeds/packages/lang/golang` at build time |
| `vendor/quickfile/{quickfile,luci-app-quickfile}` | sbwml/luci-app-quickfile | `ef2ca5d16ad1156539930d8763c3069f6ac4eb12` | installed to `package/emortal/quickfile` |
| `vendor/ath11k-firmware/Makefile` | VIKINGYFY/immortalwrt (`owrt`) | `ded6904490720c3dbb92e1c11dd51d85b45ada0b` | replaces upstream ath11k-firmware Makefile |
| `../ci/init_build_environment.sh` | immortalwrt/build-scripts (served file) | `9a86a82f6451e89b30116eab32aed942687cd4f3` | CI environment setup script |

Not vendored: bandix (`bandix`, `luci-app-bandix`) — installed from the
pinned timsaya src-git feeds; `luci-app-homeproxy` — dropped (was synced but
never selected into the image).
