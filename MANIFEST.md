# 包清单（MANIFEST）

本文按当前仓库配置（`compile_base` + 设备配置 + 默认片段）整理，列出显式选择的基础包、特化包及其关键依赖、内核模块。两者之外的上游默认包（如 busybox、procd、firewall4、mac80211/ath11k 平台驱动等）由 LiBwrt 目标默认决定，不逐一列出；精确安装集合以每次构建产物中的 `*.manifest` 为准。

设备本地的运行时状态（见文末）不在镜像清单内。

## 1. 基础包

### 1.1 系统与默认设置

| 包 | 说明 |
|---|---|
| `default-settings`、`default-settings-chn` | ImmortalWrt/LiBwrt 默认设置（含中文区默认项） |
| `autocore` | 系统信息与 CPU 使用率来源（配合仓库内 `cpuusage`、`tempinfo`） |
| `zram-swap` | 设备包（DEVICE_PACKAGES），zram 交换区 |
| `busybox`（自定义，开启 telnet） | 基础命令集 |
| `libopenssl-legacy`、`luci-lib-ipkg` | 兼容库 |

包裹交换分区另在 eMMC 上启用 p19 swap（见 `33_fstab_defaults.sh`）。

### 1.2 网络与协议

| 包 | 说明 |
|---|---|
| `iptables-nft`、`ip6tables-nft` | nft 后端 iptables（雷神加速的硬依赖） |
| `nftables-json` | nftables JSON 接口（雷神、Nikki 使用） |
| `ip-full` | 完整版 ip 命令 |
| `proto-bonding`、`luci-proto-wireguard`、`luci-proto-relay` | 协议支持 |
| `dnsmasq-full` | 完整版 dnsmasq（雷神 fragment 显式选择） |
| `ethtool`、`conntrack` | 网卡与连接跟踪工具 |

### 1.3 工具与诊断

`ttyd`、`wget-ssl`、`socat`、`rsync`、`unzip`、`htop`、`tcpdump`、`qrencode`、`xz-utils`、`fuse-utils`、`openssl-util`、`openssh-sftp-server`、`iperf3`、`mtr-nojson`。

### 1.4 LuCI 基础应用

| 包 | 说明 |
|---|---|
| `luci-app-autoreboot` | 定时重启 |
| `luci-app-commands` | 命令执行面板 |
| `luci-app-upnp` | UPnP（miniupnpd-nftables），供 HomeAssistant 的 UPnP 发现使用 |
| `luci-app-wol` | 网络唤醒 |
| `luci-app-ttyd` | Web 终端 |
| `luci-app-watchcat`（含 `watchcat`） | 断网自愈看门狗，默认配置经 `34_watchcat_defaults.sh` 改为 restart-iface 安全模式 |
| `luci-app-sqm` | SQM 限速（NSS 版本脚本 nss.config 选用） |

### 1.5 文件共享与存储工具

| 包 | 说明 |
|---|---|
| `ksmbd-server`、`luci-app-ksmbd`、`wsdd2` | SMB 文件共享（ksmbd）与 WS-Discovery |
| `block-mount` | 块设备自动挂载（fstab 按 UUID） |
| `sgdisk`、`resize2fs` | 分区与文件系统工具（diskman 依赖） |
| `smartmontools-drivedb` | SMART 数据库 |
| `usbutils`、`usbmuxd` | USB 工具与 iOS 配对守护 |

## 2. 特化包（vendored 快照与钉住的 feeds）

除 bandix 外，下表包均为 vendored 快照（来源与 commit 见 `wrt_core/local_packages/README.md`）；bandix 由钉住 commit 的 timsaya feeds 引入。

| 包 | 来源 | 用途 | 关键依赖 |
|---|---|---|---|
| `leigod-oss-core` | Ra1nify/leigod-oss-core (pinned cloud repo, tag v2.5.5) | 雷神开源核心（内置 TPROXY 直通 + 5438 协议桥 + SNI 分流） | `golang/host`（构建期） |
| `luci-app-leigod` + `luci-i18n-leigod-zh-cn` | Ra1nify/luci-app-leigod (pinned cloud repo, tag v2.5.5) | 雷神 LuCI2 管理面板（模拟模式 / 伴侣模式、OSS 与 TUN 前端联动） | `luci-base`、`rpcd`、`curl`、`libpcap`、`ip-full`、`conntrack`、`ucode`、`leigod-oss-core` |
| `nikki` | nikkinikki-org/OpenWrt-nikki | 透明代理守护（nftables 重定向 + TUN DNS 劫持） | `ca-bundle`、`curl`、`yq`、`firewall4`、`ip-full`、`kmod-inet-diag`、`kmod-nft-socket`、`kmod-nft-tproxy`、`kmod-tun`、`kmod-dummy`、mihomo |
| `luci-app-nikki` | 同上 | Nikki LuCI 配置与状态 | `nikki` |
| `mihomo-meta` | 同上 | Mihomo 核心二进制（提供 `mihomo` 虚拟依赖） | 无（静态二进制） |
| `luci-app-adguardhome` + `luci-i18n-adguardhome-zh-cn` | Ra1nify/luci-app-adguardhome (pinned cloud repo, tag v1.22) | AdGuard Home LuCI 面板（仅 LuCI，不预装核心；核心由页面运行时下载） | `curl` |
| `luci-theme-alpha` | derisamedia/luci-theme-alpha | Alpha 主题（默认主题） | - |
| `luci-app-alpha-config` | derisamedia/luci-app-alpha-config | Alpha 主题设置面板 | `luci-theme-alpha` |
| `luci-app-emmc-health` | adminchenyu/eMMC-Health | eMMC 健康监控 | - |
| `luci-app-quickfile` | sbwml/luci-app-quickfile（vendored，装入 package/emortal/quickfile） | 文件管理面板 | `quickfile` 本体 |
| `luci-app-diskman` | lisaac/luci-app-diskman（vendored 快照） | 磁盘管理面板 | `sgdisk`、`lsblk`、`parted` 等存储工具 |
| `luci-app-bandix` + `bandix` | timsaya/luci-app-bandix、timsaya/openwrt-bandix | 流量监控（实时速率、历史与按设备统计） | 核心依赖 `zoneinfo-all`、`conntrack`、`iw`；LuCI 依赖 `bandix`、`luci-lib-jsonc`、`curl` |

注：`luci-app-homeproxy` 已移除（此前仅同步未选用，现不再同步、未进镜像）。

## 3. 内核模块（kmod）

### NSS 与无线数据面（nss.config）

`kmod-qca-nss-drv-igs`、`kmod-qca-nss-drv-l2tpv2`、`kmod-qca-nss-drv-lag-mgr`、`kmod-qca-nss-drv-pppoe`、`kmod-qca-nss-drv-pptp`、`kmod-qca-mcs`，配合 `CONFIG_NSS_MEM_PROFILE_HIGH`、`ATH11K_NSS_MESH_SUPPORT` 等内核选项；`kmod-ath11k-pci` 在设备包里被显式排除（`-kmod-ath11k-pci`），无线固件由 `ipq-wifi-jdcloud_re-ss-01` 提供，宿主驱动走 NSS mesh 路径。

### 接口与协议（compile_base）

`kmod-wireguard`（WireGuard）、`kmod-tun`（TUN 设备，雷神与 Nikki 共用）、`kmod-inet-diag`（Nikki 按进程匹配依赖）、`kmod-netlink-diag`、`kmod-tls`（内核 TLS 卸载）。

### 加速与代理数据面（leigod.config + 包依赖自动拉入）

`kmod-nf-tproxy`、`kmod-nft-tproxy`、`kmod-nf-socket`、`kmod-nft-socket`、`kmod-nft-compat`、`kmod-ipt-tproxy`（雷神 TPROXY 模式）、`kmod-ipt-ipset`（雷神 ipset 模式）、`kmod-ipt-nat`（NAT 辅助）、`kmod-dummy`（Nikki 包 DEPENDS，配置时自动拉入，不在片段中显式列出）。

### 基础工具（basics.config）

`kmod-nf-conntrack-netlink`、`kmod-zram`、`kmod-tcp-bbr`（BBR 拥塞控制）、`kmod-nls-utf8`（文件系统编码）、`kmod-sched-cake`（CAKE 队列）、`kmod-ifb`（流量整形）、`kmod-nft-bridge`、`kmod-nf-log`、`kmod-nf-log6`（nft 日志）、`kmod-hwmon-drivetemp`（硬盘温度传感器）。

### USB 与文件系统（usb.config）

USB 主控与存储：`kmod-usb2`、`kmod-usb-ehci`、`kmod-usb-ohci`、`kmod-usb-storage`、`kmod-usb-storage-extras`、`kmod-usb-storage-uas`（UASP fast path）；USB 网卡/串口：`kmod-usb-net-asix-ax88179`、`kmod-usb-net-rtl8152`、`kmod-usb-net-huawei-cdc-ncm`、`kmod-usb-net-rndis`、`kmod-usb-net-ipheth`、`kmod-usb-acm`、`kmod-usb-net-sierrawireless`、`kmod-usb-serial-qualcomm`；文件系统：`kmod-fs-exfat`、`kmod-fs-ext4`、`kmod-fs-ntfs3`（NTFS 读写驱动）、`kmod-fs-vfat`，挂载助手 `ntfs3-mount`。

### 文件共享

`kmod-fs-ksmbd`（ksmbd 内核文件系统模块，ksmbd-server 依赖）。

## 4. 设备包（DEVICE_PACKAGES）

`ipq-wifi-jdcloud_re-ss-01`（无线固件）、`wpad-mesh-mbedtls`（mesh + mbedTLS 版 WPA supplicant，显式排除 openssl 版 wpad 变体）、`zram-swap`。镜像使用 APK 包管理（`CONFIG_USE_APK=y`），无 opkg 历史包袱。

## 5. 运行时默认项（随镜像分发）

以下默认项随镜像分发，在 `wrt_core/files/uci-defaults/`（31 主题、32 Nikki、33 fstab、34 watchcat、991/992 系统与 Wi-Fi 默认）与 `wrt_core/files/rpcd-acl/ha-full.json`（HA 集成 ubus 权限）中定义。订阅、流量规则、共享用户、HomeAssistant 凭据等运行时配置不进镜像，由使用者在首次启动后自行配置。
