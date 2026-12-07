#!/bin/bash
# ================================================================
# make-config.sh —— 按变体生成 .config（还原目标固件的内核配置）
#
# 用法: bash make-config.sh <standard|btf>
#   standard: 还原 openclash/bare 系固件（无 KPROBE_EVENTS、无 sched-bpf/veth）
#   btf:      精确还原 daeuniverse-honk 固件（vermagic f8f5f6295b00706e125a3c127b617c28）
#
# 原理: OpenWrt 的 vermagic = 内核 .config 所有 =y/=m 行排序后的 md5。
#   必须让"基座 defconfig + 固件已装 kmod 的内核符号注入"与固件完全一致，
#   再叠加 wifi 驱动包（均为 out-of-tree kmod，不影响内核配置 → 不影响 vermagic）。
# ================================================================
set -e

VARIANT="${1:?用法: make-config.sh <standard|btf>}"
case "$VARIANT" in
  standard|btf) ;;
  *) echo "::error::未知变体: $VARIANT (只支持 standard / btf)" >&2; exit 1 ;;
esac

cd /workdir/openwrt

# ---------- 1. 源码基座打底（与源仓库固件构建一致） ----------
cp configs/an7581.config .config
echo "✅ 基座: configs/an7581.config"

# 关闭与 WiFi 驱动无关的 userspace 大件（tailscale 在 CI 上编译失败，且与驱动无关）。
# vermagic 只由内核 .config 的 =y/=m 行决定，关闭 userspace 包不影响 vermagic；
# tailscale 依赖的 kmod-tun 已在下方 kmod 清单中显式选中。
sed -i -E '/^CONFIG_PACKAGE_(tailscale|luci-app-tailscale-community|luci-i18n-tailscale-community(-zh-cn)?)=/d' .config
echo "✅ 已剔除 tailscale（userspace，不影响 vermagic）"

# ---------- 2. 机型裁剪为 nokia_xg-040g-md-ubi ----------
sed -i '/CONFIG_TARGET_DEVICE_/d; /^CONFIG_TARGET_MULTI_PROFILE=/d' .config
{
  echo "CONFIG_TARGET_MULTI_PROFILE=y"
  echo "CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi=y"
  echo 'CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi=""'
} >> .config
echo "✅ 机型: nokia_xg-040g-md-ubi"

# ---------- 3. 还原固件已装的 kmod 集合（来自 release manifest） ----------
# honk 固件 manifest 的全部 kmod
ALL_KMODS="kmod-airoha-en7572 kmod-airoha-pon-frontend kmod-airoha-xpon kmod-crypto-aead kmod-crypto-authenc kmod-crypto-chacha20poly1305 kmod-crypto-crc32c kmod-crypto-des kmod-crypto-hash kmod-crypto-hw-eip93 kmod-crypto-kpp kmod-crypto-lib-chacha20 kmod-crypto-lib-chacha20poly1305 kmod-crypto-lib-curve25519 kmod-crypto-lib-poly1305 kmod-crypto-manager kmod-crypto-md5 kmod-crypto-null kmod-crypto-sha1 kmod-crypto-sha256 kmod-cryptodev kmod-dummy kmod-fs-exfat kmod-fs-ext4 kmod-fs-vfat kmod-gpio-button-hotplug kmod-inet-diag kmod-leds-gpio kmod-lib-crc-ccitt kmod-lib-crc16 kmod-libphy kmod-macvlan kmod-mppe kmod-netlink-diag kmod-nf-conntrack kmod-nf-conntrack-bridge kmod-nf-conntrack-netlink kmod-nf-flow kmod-nf-log kmod-nf-nat kmod-nf-reject kmod-nf-reject6 kmod-nf-socket kmod-nf-tproxy kmod-nfnetlink kmod-nfnetlink-queue kmod-nft-bridge kmod-nft-core kmod-nft-fib kmod-nft-fullcone kmod-nft-nat kmod-nft-offload kmod-nft-queue kmod-nft-socket kmod-nft-tproxy kmod-nls-base kmod-nls-cp437 kmod-nls-iso8859-1 kmod-nls-utf8 kmod-ovpn-backports kmod-phy-airoha-en8811h kmod-ppp kmod-pppoe kmod-pppox kmod-regulator-userspace-consumer kmod-sched-bpf kmod-sched-cake kmod-sched-core kmod-scsi-core kmod-slhc kmod-tcp-bbr kmod-tun kmod-udptunnel4 kmod-udptunnel6 kmod-usb-common kmod-usb-core kmod-usb-ledtrig-usbport kmod-usb-storage kmod-usb-storage-uas kmod-usb-xhci-hcd kmod-usb-xhci-mtk kmod-usb3 kmod-veth kmod-wireguard kmod-xdp-sockets-diag"

if [ "$VARIANT" = "standard" ]; then
  # openclash/bare 系：去掉 honk 专属的 eBPF kmod（sched-bpf / veth）
  KMODS=$(echo $ALL_KMODS | tr ' ' '\n' | grep -vE '^kmod-(sched-bpf|veth)$' | tr '\n' ' ')
  echo "✅ kmod 还原: openclash/bare 系（剔除 kmod-sched-bpf / kmod-veth）"
else
  KMODS="$ALL_KMODS"
  # honk 变体注入的内核选项（源仓库 inject_daebpf_deps；其余四项基座已带）
  echo "CONFIG_KERNEL_KPROBE_EVENTS=y" >> .config
  echo "✅ kmod 还原: honk 全量 + KPROBE_EVENTS"
fi

ADDED=0
for k in $KMODS; do
  grep -q "^CONFIG_PACKAGE_${k}=" .config || { echo "CONFIG_PACKAGE_${k}=y" >> .config; ADDED=$((ADDED+1)); }
done
echo "✅ 追加 kmod 配置: $ADDED 条"

# ---------- 4. WiFi 驱动包 + 用户态工具（全部 out-of-tree，不影响 vermagic） ----------
WIFI_PKGS="kmod-rtl8821cu kmod-rtl8814au kmod-mt7921u kmod-mt7921-firmware kmod-mt7922-firmware kmod-mt76x2u wpad-openssl hostapd-common iw iwinfo wireless-regdb"
for p in $WIFI_PKGS; do
  grep -q "^CONFIG_PACKAGE_${p}=" .config || echo "CONFIG_PACKAGE_${p}=y" >> .config
done
echo "✅ WiFi 驱动与工具: $WIFI_PKGS"

# ---------- 5. defconfig 展开 ----------
make defconfig

# ---------- 6. 校验 ----------
MISS=""
for p in kmod-rtl8821cu kmod-rtl8814au kmod-mt7921u kmod-mt76x2u kmod-mt7922-firmware; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || MISS="$MISS $p"
done
if [ -n "$MISS" ]; then
  echo "::error::以下包 defconfig 后缺失（包不存在或依赖失败）:$MISS"
  exit 1
fi

# PON 关键包校验（与源仓库一致）
PON_MISS=""
for p in kmod-airoha-xpon kmod-airoha-pon-frontend; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || PON_MISS="$PON_MISS $p"
done
[ -z "$PON_MISS" ] || { echo "::warning::PON 包缺失（不影响驱动包编译）:$PON_MISS"; }

V=$(grep '^CONFIG_PACKAGE_kmod-mt7921u=' .config || true)
echo "✅ 变体 $VARIANT 配置完成 ($V)"
