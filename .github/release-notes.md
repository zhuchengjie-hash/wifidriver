## USB WiFi 驱动 apk 包（PonWrt / OpenWrt master, airoha an7581, 内核 6.18.60）

**驱动**: RTL8811CU/8821CU · RTL8814AU（MT7921AU/MT7612U 需内核 PAGE_POOL，本固件没有，无法提供，见 README）
**依赖**: kmod-cfg80211/kmod-mac80211/USB/wpad-openssl/iw/iwinfo/wireless-regdb 全套闭包

### 选择变体
| 变体 | 适用固件 | vermagic |
|---|---|---|
| **btf** | daeuniverse-dae/honk/both 变体固件（含 2026-12-05 发布版） | `{{BTF_VM}}`（与固件精确一致，已自动校验） |
| **standard** | openclash / bare 变体固件 | `{{STD_VM}}` |

路由器上确认固件 vermagic：`apk list --installed 2>/dev/null | grep -E '^kernel '`，输出中 32 位 hex 即 vermagic，与上表对照选择。

### 安装（把 zip 解压到 U 盘或 /tmp）
```sh
# 方法一：本地仓库安装（推荐）
apk add --repository /mnt/sda1/wifidriver-btf --allow-untrusted kmod-rtl8821cu
# 方法二：逐个文件安装
apk add --allow-untrusted /mnt/sda1/wifidriver-btf/*.apk
```

详细说明见仓库 README。
