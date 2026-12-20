# libwrt_ax1800pro

[English README](README.md)

JDCloud RE-SS-01（AX1800 Pro）的 LiBwrt 单设备固件构建仓库：拉取上游源码 → 应用配置片段与本地补丁 → 编译 → 输出固件到 `firmware/`。上游为 LiBwrt `openwrt-6.x` 的 `25.12-nss` 分支，`COMMIT_HASH` 与 feeds 均以 commit 钉住（见设备 `.ini` 与 `wrt_core/ci/feeds.conf.default.pinned`）。

## 构建方式

主要通过 GitHub Actions 手动触发 **Build WRT** workflow：

| 输入 | 说明 |
|---|---|
| `model` | 设备配置名（仅 `jdcloud_ipq60xx_libwrt`） |
| `add_fragments` / `remove_fragments` | 临时追加/移除配置片段，逗号分隔 |
| `runner_cores` | runner 核数，默认 `4`（标准免费）；`2`/`8`/`16` 对应大规格标签 `build-<n>c`，需预先在组织设置中创建同名 runner（仅 Team/企业版组织可用，个人账号不可用，选了会一直排队） |
| `publish_release` | 构建成功后打包全部 kmod 并发布 GitHub Release；不勾时改为上传构建 artifact |

本地构建：

```bash
./build.sh jdcloud_ipq60xx_libwrt            # 完整构建
./build.sh jdcloud_ipq60xx_libwrt debug      # 编译到 make defconfig 后停止
./build.sh jdcloud_ipq60xx_libwrt config_preview  # 只预览片段装配，不拉源码
```

本地需要 Ubuntu 24.04 及完整编译依赖（安装清单见 `wrt_core/ci/setup_ci_environment.sh` 调用的 ImmortalWrt 环境脚本）。`ADD_CONFIG_FRAGMENTS` / `REMOVE_CONFIG_FRAGMENTS` 环境变量与 Actions 输入语义一致。

## 功能概览

| 核心功能 | 说明 |
|---|---|
| NSS 硬件加速 | Qualcomm NSS 数据面卸载与内存参数调优（`nss` 片段） |
| Alpha 主题 | Alpha OS 主题与主题配置页（背景、透明度等） |
| Nikki 透明代理 | Mihomo 核心与 LuCI 管理，默认仅显式代理端口、拦截规则默认关闭 |
| 雷神加速器 | 雷神 LuCI + OSS 核心，TUN / nftables TPROXY 数据面，与代理共存 |
| AdGuard Home | LuCI 插件经远程 feed 引用，核心本体由插件页运行时下载管理 |
| eMMC 与存储 | eMMC 健康检测、磁盘管理、quickfile 与 USB 外置存储支持 |

其余基础包、特化包与关键依赖见 `MANIFEST.md`。

## 配置结构

每台设备由两份文件共同定义，当前仓库只保留一台：

| 文件 | 作用 |
|---|---|
| `wrt_core/compilecfg/jdcloud_ipq60xx_libwrt.ini` | 上游仓库与分支、构建目录、默认配置片段 |
| `wrt_core/deconfig/jdcloud_ipq60xx_libwrt.config` | 目标平台、设备与软件包选择 |

构建时按顺序装配配置：`wrt_core/deconfig/common/compile_base.config`（始终生效，不可移除）→ 设备 `.config` → 有效配置片段。默认片段为 `nss,usb,emmc,basics,leigod,proxy`：

- `nss`：NSS 驱动与内存配置
- `usb`：USB 驱动与外置文件系统支持
- `emmc`：eMMC 健康监控、quickfile 与磁盘管理包
- `basics`：基础 CLI 与诊断工具、ksmbd 文件共享、流量统计
- `leigod`：雷神加速器（`luci-app-leigod`、`leigod-oss-core`）及网络数据面依赖
- `proxy`：Nikki/Mihomo 透明代理（默认仅显式代理端口，拦截规则默认关闭）

`wrt_core/files/uci-defaults/` 下的脚本在首次启动时写入运行默认项（Alpha 主题、Nikki 参数、eMMC 自动挂载、watchcat 断网自愈、dropbear 与 conntrack 调整、Wi-Fi 默认配置）。

## 第三方来源

软件包通过 feeds 机制与 vendored 快照引入：上游 feeds 与 bandix（timsaya 两个仓库）在 `wrt_core/ci/feeds.conf.default.pinned` 中按 commit 钉住；其余第三方包（Nikki、Alpha 主题、eMMC 健康、diskman、quickfile、golang 等）为仓库内快照。AdGuard Home 仅预装 LuCI 插件，雷神预装 LuCI 与 OSS 核心，三者均通过 pinned 云端仓库引用，构建时克隆（`wrt_core/ci/cloud_packages.pinned`：`luci-app-adguardhome` ^v1.22、`luci-app-leigod`/`leigod-oss-core` ^v2.5.5）；AdGuard Home 核心本体由 LuCI 页面运行时下载。配置片段只负责 Kconfig 选择。

## 目录结构

- `build.sh`：构建入口（设备与模式参数、片段装配、编译、固件收集）
- `MANIFEST.md`：包清单——基础包、特化包、关键依赖与内核模块分组说明
- `wrt_core/update.sh` 与 `wrt_core/modules/`：vendored 包安装、feed 处理、平台与服务修正（阶段顺序固定，见 `update.sh`）
- `wrt_core/ci/`：GitHub Actions 环境初始化（vendored 环境脚本）、上游预克隆、钉住的 feeds 清单
- `wrt_core/compilecfg/`、`wrt_core/deconfig/`：设备元信息与配置片段
- `wrt_core/local_packages/` 与 `wrt_core/vendor/`：vendored 第三方包快照与替换文件（golang、quickfile、ath11k Makefile）
- `wrt_core/files/`：进入镜像的运行时文件（uci-defaults、sbin 工具、rpcd ACL、misc 模板）
- `wrt_core/patches/`：上游补丁（当前仅 miniupnpd 的 UPnP 租约时长调整）
- `tests/`：离线测试脚本，手动运行，如 `bash tests/build_config.sh`

## Runner 核数说明

标准 GitHub-hosted runner 为 4 核。`runner_cores` 的 `2`/`8`/`16` 对应标签 `build-2c`/`build-8c`/`build-16c`，需预先创建同名大规格 runner 并授予本仓库访问权限。

## 截图

![状态概览](screenshots/overview.png)

| 状态 | 系统 | 服务 | 网络 |
|---|---|---|---|
| ![状态菜单](screenshots/sidebar-status.png) | ![系统菜单](screenshots/sidebar-system.png) | ![服务菜单](screenshots/sidebar-services.png) | ![网络菜单](screenshots/sidebar-network.png) |

![Alpha 主题配置](screenshots/alpha-config.png)
