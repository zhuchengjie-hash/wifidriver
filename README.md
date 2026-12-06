# wifidriver — PonWrt AN7581 USB WiFi 驱动包

为 [PonWrt](https://github.com/ztb666ai/ponwrt)（Airoha AN7581，Nokia XG-040G，OpenWrt master，内核 **6.18.60**，APK 包管理器）云编译的 USB 无线网卡驱动安装包。

> 源固件: https://github.com/ztb666ai/Actions-OpenWrt-AN758X/releases (ponwrt-an7581-nokia_xg-040g-md-ubi, commit `cfcc167`)

## 支持的网卡

| 芯片 | 驱动包 | 来源 |
|---|---|---|
| RTL8811CU / RTL8821CU | `kmod-rtl8821cu` | [morrownr/8821cu-20210916](https://github.com/morrownr/8821cu-20210916) |
| RTL8812AU | `kmod-rtl8812au` | [morrownr/8812au-20210820](https://github.com/morrownr/8812au-20210820) |
| RTL8814AU | `kmod-rtl8814au` | [morrownr/8814au](https://github.com/morrownr/8814au) |
| MT7921AU / MT7922 | `kmod-mt7921u` + `kmod-mt7922-firmware` | 主线 [mt76](https://github.com/ztb666ai/ponwrt) |
| MT7612U | `kmod-mt76x2u`（自带固件） | 主线 mt76 |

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

## 本地构建

```sh
git clone https://github.com/zhuchengjie-hash/wifidriver
cd wifidriver
gh workflow run build-drivers.yml   # 或 GitHub 页面手动触发
```
