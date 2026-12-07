# wifidriver — PonWrt AN7581 USB WiFi 驱动包

为 [PonWrt](https://github.com/ztb666ai/ponwrt)（Airoha AN7581，Nokia XG-040G，OpenWrt master，内核 **6.18.60**，APK 包管理器）云编译的 USB 无线网卡驱动安装包。

> 源固件: https://github.com/ztb666ai/Actions-OpenWrt-AN758X/releases (ponwrt-an7581-nokia_xg-040g-md-ubi, commit `cfcc167`)

## 支持的网卡

| 芯片 | 驱动包 | 来源 |
|---|---|---|
| RTL8811CU / RTL8821CU | `kmod-rtl8821cu` | [morrownr/8821cu-20210916](https://github.com/morrownr/8821cu-20210916) |
| RTL8814AU | `kmod-rtl8814au` | [morrownr/8814au](https://github.com/morrownr/8814au) |

> ⚠️ **MT7921AU / MT7612U（mt76 系列）无法装进本固件**：mt76 驱动包强制依赖内核
> `PAGE_POOL` 特性（`+@KERNEL_PAGE_POOL`），而 Nokia XG-040G 固件的内核没有启用它
> （已用 vermagic 差分校准 1:1 确认）。选中 mt76 必然改变内核配置 → vermagic 不匹配
> → 无法安装。要在本机用 MT7921AU/MT7612U 只能刷带无线栈的自定义固件。

依赖闭包自动包含：`kmod-cfg80211`、`kmod-mac80211`、`kmod-usb-core`、`wpad-openssl`、`hostapd-common`、`iw`、`iwinfo`、`wireless-regdb` 等。

## 变体选择（重要）

OpenWrt 内核模块与内核 vermagic（内核配置 hash）绑定。仓库按固件变体产出两套驱动包：

| 变体 | 适用固件 | vermagic |
|---|---|---|
| **btf** | `daeuniverse-dae/honk/both` 变体固件（含 2026-12-05 发布版） | `f8f5f6295b00706e125a3c127b617c28`（编译时自动校验与固件一致） |
| **standard** | `openclash` / `bare` 变体固件 | 见 Release 说明 / 包内 `VERMAGIC.txt` |

在路由器上确认你的固件 vermagic：

```sh
apk list --installed 2>/dev/null | grep -E '^kernel '
# 或
cat /usr/lib/apk/db/installed | grep -A2 '^P:kernel'
```

输出中 32 位十六进制串即 vermagic，与 Release 对照选择对应 zip。

## 安装方法

下载 Release 中的 zip，解压到 U 盘（或 `scp` 到 `/tmp`）：

```sh
# 方法一：本地仓库安装（自动解决依赖，推荐）
apk add --repository /mnt/sda1/wifidriver-btf --allow-untrusted kmod-rtl8821cu

# 方法二：整包安装
apk add --allow-untrusted /mnt/sda1/wifidriver-btf/*.apk

# 示例：装 MT7921AU（驱动 + 固件一起）
apk add --repository /mnt/sda1/wifidriver-btf --allow-untrusted kmod-mt7921u
```

安装后重启（或 `rmmod`/`modprobe` 对应模块），`iw dev` 应能列出无线设备。

> ⚠️ 若内核自带 `kmod-rtl8xxxu`（Realtek 通用驱动）已安装并占用了设备，先 `apk del kmod-rtl8xxxu` 或在 LuCI 卸载，避免抢占。

## 编译说明

GitHub Actions 双变体并行编译（`standard` / `btf`）：

1. 克隆 ponwrt 并锁定 `cfcc167`（与固件同源码）
2. 还原固件的 kmod 集合 → 内核配置与固件一致 → vermagic 一致
3. WiFi 驱动全部为 out-of-tree kmod，不改变内核配置
4. `btf` 变体编译后自动校验 vermagic 必须等于目标固件值

产物为 `bin/packages/` + `bin/targets/` 下的 `.apk`（OpenWrt master APKv2 格式），经依赖闭包筛选后打包发布。

### 驱动源码适配（补丁说明）

两个 Realtek 驱动包各自带有补丁，都在 `packages/<包名>/patches/` 下，打包时自动应用：

| 补丁 | 作用 |
|---|---|
| `001-cfg80211-v72-wdev-api.patch` | 适配 Linux 7.2 形态的 cfg80211 API（见下） |

**为什么需要这个补丁**：OpenWrt master 的 `mac80211` 包用的是 [openwrt/backports](https://github.com/openwrt/backports) **v7.2**（即 Linux 7.2 的无线栈），比内核 6.18 新了一代多。backport 不会改写 `LINUX_VERSION_CODE`，所以驱动里基于内核版本的兼容判断全部走不到新 API 分支，编译会报一堆回调类型不匹配。补丁做了这几件事：

- `add_key` / `get_key` / `del_key` / `set_default_mgmt_key` / `get_station` / `add_station` / `del_station` / `change_station` / `dump_station`：参数从 `net_device *` 改为 `wireless_dev *`（函数体开头用 `wdev->netdev` 还原，行为不变）
- `remain_on_channel`：返回类型 `s32`→`int`，增加 `const u8 *rx_addr` 参数
- `cfg80211_new_sta()` / `cfg80211_del_sta()`：第一个参数改用 `ndev_to_wdev(ndev)`

补丁用一个开关 `RTW_CFG80211_V72_OPS` 控制：内核 ≥ 7.2 自动开启；在更老的内核 + backport 环境下由包 Makefile 传入 `-DRTW_CFG80211_V72_API` 开启。旧内核不受影响。

另外两个非补丁的处理（写在包 Makefile 里）：删掉驱动自带的 `include/linux/wireless.h`（它写死了用户态分支，会抢占内核头），以及模块选择变量必须用带 `RTL` 前缀的 `CONFIG_RTL8814AU`。

`rtl8821cu` 另有 `002-cfg80211-v72-drop-5-10mhz-flag.patch`：v7.2 的 cfg80211 删除了 `WIPHY_FLAG_SUPPORTS_5_10_MHZ`（5/10MHz 带宽改为 per-band 机制），8821cu 在 `CONFIG_WIFI_MONITOR`（默认开启）下引用该 flag 导致编译错误，补丁用 `!defined(RTW_CFG80211_V72_API)` 屏蔽该行。

> 驱动里 `sched_scan`（PNO）相关回调在 7.2 下签名也变了，但只有开启 `CONFIG_PNO_SUPPORT` 才会编译，本构建未开启，补丁没有涉及。

### 编译缓存

workflow 用两份缓存来缩短编译时间：

- **工具链缓存**：复用上游固件仓库 `toolchain-cache` release（命中可省约 40 分钟）
- **内核/包编译缓存**：保存已编译的内核、mac80211、各 kmod 与基础包。命中后 `make` 只重编有变更的包，改驱动补丁后一轮大约十几分钟（否则约 100 分钟）。缓存键只绑定"变体 + 源码 commit + 配置脚本"，所以调整驱动包不会让缓存失效

手动触发时勾选 `ignore_cache` 可跳过两份缓存做全新编译。

## 本地构建

```sh
git clone https://github.com/zhuchengjie-hash/wifidriver
cd wifidriver
gh workflow run build-drivers.yml   # 或 GitHub 页面手动触发
```
