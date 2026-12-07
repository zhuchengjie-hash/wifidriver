#!/bin/bash
# ================================================================
# make-config.sh —— 按变体生成 .config（1:1 复刻源仓库固件构建的配置分层）
#
# 用法: bash make-config.sh <standard|btf>
#   standard: 复刻 openclash 变体注入（无 eBPF 内核选项）
#   btf:      复刻 daeuniverse-honk 变体（vermagic f8f5f6295b00706e125a3c127b617c28）
#
# 源仓库构建分层（.github/workflows/build-ponwrt.yml）：
#   1. 基座  configs/an7581.config        (ponwrt @ cfcc167)
#   2. 追加  机型精简配置                  (Actions 仓库 configs/nokia_xg-040g-md-ubi.config @ 1b52fd0b46)
#   3. 机型裁剪（只保留 nokia_xg-040g-md-ubi）
#   4. 代理变体注入（honk: DAEU 开关 + eBPF 内核选项；openclash: openclash+compat）
#   5. 禁用 DISABLE_PACKAGES（luci-app-ddns nano luci-app-tailscale-community tailscale）
#   6. 唯一一次 make defconfig
#
# vermagic 原理：vermagic = md5(`grep '=[ym]' 内核.config.set | sort`)
#   (include/kernel-defaults.mk:131)。WiFi 驱动均为 out-of-tree kmod
#   （mac80211 backports / mt76 / Realtek 自建包），不注入内核符号，
#   不影响 vermagic，可直接装在对应固件上。
# ================================================================
set -e

VARIANT="${1:?用法: make-config.sh <standard|btf>}"
case "$VARIANT" in
  standard|btf) ;;
  *) echo "::error::未知变体: $VARIANT (只支持 standard / btf)" >&2; exit 1 ;;
esac

PROFILE_CFG="$GITHUB_WORKSPACE/profile-configs/nokia_xg-040g-md-ubi.config"
[ -f "$PROFILE_CFG" ] || { echo "::error::机型配置缺失: $PROFILE_CFG"; exit 1; }

cd /workdir/openwrt

# ---------- 1. 基座打底（ponwrt configs/an7581.config） ----------
cp configs/an7581.config .config
echo "✅ 基座: configs/an7581.config"

# ---------- 2. 追加机型精简配置（后写覆盖先写） ----------
cat "$PROFILE_CFG" >> .config
echo "✅ 追加机型配置: nokia_xg-040g-md-ubi.config"

# ---------- 3. 机型裁剪（与源仓库 Apply device profile 一致） ----------
sed -i '/CONFIG_TARGET_DEVICE_/d; /^CONFIG_TARGET_MULTI_PROFILE=/d' .config
{
  echo "CONFIG_TARGET_MULTI_PROFILE=y"
  echo "CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi=y"
  echo 'CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi=""'
} >> .config
echo "✅ 机型: nokia_xg-040g-md-ubi"

# ---------- 4. 代理变体注入（与源仓库 8.6 步骤完全一致：先幂等剥除再按需追加） ----------
# 旧独立包（历史变体，防止 configs/ 里残留）+ 新框架 + menuconfig 开关
PROXY_STRIP="dae daed daed-router luci-app-dae luci-app-daed luci-app-daede luci-app-daed-router honk luci-app-honk openclash luci-app-openclash luci-app-daeuniverse"
for p in $PROXY_STRIP; do
  sed -i -e "/^CONFIG_PACKAGE_${p}=/d" \
         -e "/^# CONFIG_PACKAGE_${p} is not set\$/d" .config
done
for s in DAEU_WITH_DAE DAEU_WITH_HONK; do
  sed -i -e "/^CONFIG_${s}=/d" \
         -e "/^# CONFIG_${s} is not set\$/d" .config
done

if [ "$VARIANT" = "btf" ]; then
  # daeuniverse-honk
  echo 'CONFIG_PACKAGE_luci-app-daeuniverse=y' >> .config
  echo 'CONFIG_DAEU_WITH_HONK=y'               >> .config
  echo '# CONFIG_DAEU_WITH_DAE is not set'     >> .config
  # honk 需要 nft queue 支持
  grep -q '^CONFIG_PACKAGE_kmod-nft-queue=y' .config || \
    echo 'CONFIG_PACKAGE_kmod-nft-queue=y' >> .config
  # inject_daebpf_deps 的内核选项（基座/机型配置已带前四个，这里幂等补齐）
  for k in KERNEL_DEBUG_INFO_BTF KERNEL_CGROUP_BPF KERNEL_BPF_EVENTS KERNEL_KPROBES KERNEL_KPROBE_EVENTS; do
    grep -q "^CONFIG_${k}=y" .config || echo "CONFIG_${k}=y" >> .config
  done
  echo "✅ 变体注入: daeuniverse-honk（eBPF 内核选项 + nft-queue）"
else
  # openclash
  echo 'CONFIG_PACKAGE_luci-app-openclash=y' >> .config
  echo 'CONFIG_PACKAGE_luci-compat=y'        >> .config
  echo "✅ 变体注入: openclash"
fi

# ---------- 5. 禁用源仓库默认裁剪的包（userspace，不影响 vermagic） ----------
for name in luci-app-ddns nano luci-app-tailscale-community tailscale; do
  sym="CONFIG_PACKAGE_${name}"
  sed -i -E "s/^${sym}=(y|m)\$/# ${sym} is not set/" .config
  grep -qE "^# ${sym} is not set\$" .config || echo "# ${sym} is not set" >> .config
done
echo "✅ 已禁用: luci-app-ddns nano luci-app-tailscale-community tailscale"

# ---------- 6. 还原固件已装 kmod 集合（来自 release manifest 的安全网） ----------
# 基座+机型配置+依赖闭包应已覆盖绝大多数；这里幂等补齐遗漏项。
# 注: standard(openclash) 变体不含 eBPF 注入，固件无 kmod-sched-bpf / kmod-veth。
ALL_KMODS_ALL="kmod-airoha-en7572 kmod-airoha-pon-frontend kmod-airoha-xpon kmod-crypto-aead kmod-crypto-authenc kmod-crypto-chacha20poly1305 kmod-crypto-crc32c kmod-crypto-des kmod-crypto-hash kmod-crypto-hw-eip93 kmod-crypto-kpp kmod-crypto-lib-chacha20 kmod-crypto-lib-chacha20poly1305 kmod-crypto-lib-curve25519 kmod-crypto-lib-poly1305 kmod-crypto-manager kmod-crypto-md5 kmod-crypto-null kmod-crypto-sha1 kmod-crypto-sha256 kmod-cryptodev kmod-dummy kmod-fs-exfat kmod-fs-ext4 kmod-fs-vfat kmod-gpio-button-hotplug kmod-inet-diag kmod-leds-gpio kmod-lib-crc-ccitt kmod-lib-crc16 kmod-libphy kmod-macvlan kmod-mppe kmod-netlink-diag kmod-nf-conntrack kmod-nf-conntrack-bridge kmod-nf-conntrack-netlink kmod-nf-flow kmod-nf-log kmod-nf-reject kmod-nf-reject6 kmod-nf-socket kmod-nf-tproxy kmod-nfnetlink kmod-nfnetlink-queue kmod-nft-bridge kmod-nft-core kmod-nft-fib kmod-nft-fullcone kmod-nft-nat kmod-nft-offload kmod-nft-queue kmod-nft-socket kmod-nft-tproxy kmod-nls-base kmod-nls-cp437 kmod-nls-iso8859-1 kmod-nls-utf8 kmod-ovpn-backports kmod-phy-airoha-en8811h kmod-ppp kmod-pppoe kmod-pppox kmod-regulator-userspace-consumer kmod-sched-bpf kmod-sched-cake kmod-sched-core kmod-scsi-core kmod-slhc kmod-tcp-bbr kmod-tun kmod-udptunnel4 kmod-udptunnel6 kmod-usb-common kmod-usb-core kmod-usb-ledtrig-usbport kmod-usb-storage kmod-usb-storage-uas kmod-usb-xhci-hcd kmod-usb-xhci-mtk kmod-usb3 kmod-veth kmod-wireguard kmod-xdp-sockets-diag"
if [ "$VARIANT" = "btf" ]; then
  ALL_KMODS="$ALL_KMODS_ALL"
else
  ALL_KMODS=$(echo $ALL_KMODS_ALL | tr ' ' '\n' | grep -vE '^kmod-(sched-bpf|veth)$' | tr '\n' ' ')
fi

ADDED=0
for k in $ALL_KMODS; do
  grep -q "^CONFIG_PACKAGE_${k}=" .config || { echo "CONFIG_PACKAGE_${k}=y" >> .config; ADDED=$((ADDED+1)); }
done
echo "✅ kmod 安全网追加: $ADDED 条"

# ---------- 7. 内核 PAGE_POOL 对齐固件 + WiFi 驱动包 ----------
# vermagic 差分校准结论（ref/vermagic_calib.py, 对 release 固件 1:1 命中）:
# 固件内核没有 CONFIG_PAGE_POOL。基座 an7581.config 的 KERNEL_PAGE_POOL=y
# 会让我们的内核多出这一行 → vermagic 不匹配。两个变体都必须关掉。
# 同时 mt76 包声明 +@KERNEL_PAGE_POOL 依赖，选中 mt76 会强制打开它并破坏
# vermagic —— 因此本构建不含 mt76（MT7921AU/MT7612U 无法装进此固件，见 README）。
sed -i -E 's/^CONFIG_KERNEL_PAGE_POOL=y$/# CONFIG_KERNEL_PAGE_POOL is not set/' .config
grep -q '^# CONFIG_KERNEL_PAGE_POOL is not set' .config || echo '# CONFIG_KERNEL_PAGE_POOL is not set' >> .config
echo "✅ KERNEL_PAGE_POOL 已关闭（与固件内核一致）"

WIFI_PKGS="kmod-rtl8821cu kmod-rtl8814au wpad-openssl hostapd-common iw iwinfo wireless-regdb"
for p in $WIFI_PKGS; do
  grep -q "^CONFIG_PACKAGE_${p}=" .config || echo "CONFIG_PACKAGE_${p}=y" >> .config
done
echo "✅ WiFi 驱动与工具: $WIFI_PKGS"

# ---------- 8. defconfig 展开（唯一一次，与源仓库一致） ----------
make defconfig

# ---------- 9. 校验 ----------
MISS=""
for p in kmod-rtl8821cu kmod-rtl8814au; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || MISS="$MISS $p"
done
if [ -n "$MISS" ]; then
  echo "::error::以下包 defconfig 后缺失（包不存在或依赖失败）:$MISS"
  exit 1
fi
# mt76 必须未选中（会强制 PAGE_POOL，破坏 vermagic）
if grep -qE '^CONFIG_PACKAGE_kmod-mt(76x2u|7921u|7921-firmware|7922-firmware)=y' .config; then
  echo "::error::mt76 包不应被选中（依赖 KERNEL_PAGE_POOL，与固件 vermagic 冲突）"
  exit 1
fi
if grep -q '^CONFIG_KERNEL_PAGE_POOL=y' .config; then
  echo "::error::KERNEL_PAGE_POOL 应为关闭状态"
  exit 1
fi

# PON 关键包校验（与源仓库一致）
PON_MISS=""
for p in kmod-airoha-xpon kmod-airoha-pon-frontend; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || PON_MISS="$PON_MISS $p"
done
[ -z "$PON_MISS" ] || { echo "::warning::PON 包缺失（不影响驱动包编译）:$PON_MISS"; }

V=$(grep '^CONFIG_PACKAGE_kmod-rtl8821cu=' .config || true)
echo "✅ 变体 $VARIANT 配置完成 ($V)"
