# SPDX-License-Identifier: GPL-2.0-only
#
# Realtek RTL8811CU / RTL8821CU USB WiFi driver for OpenWrt/PonWrt
# Based on morrownr/8821cu-20210916 (actively maintained, supports 6.x kernels)
#

include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=rtl8821cu
PKG_RELEASE:=2

PKG_SOURCE_URL:=https://github.com/morrownr/8821cu-20210916
PKG_SOURCE_PROTO:=git
PKG_SOURCE_VERSION:=bda65aac150d2cde0df9603206eec23a6f3b77c4
PKG_MIRROR_HASH:=skip

PKG_LICENSE:=GPL-2.0-only
PKG_LICENSE_FILES:=LICENSE

PKG_BUILD_PARALLEL:=1

STAMP_CONFIGURED_DEPENDS := $(STAGING_DIR)/usr/include/mac80211-backport/backport/autoconf.h

include $(INCLUDE_DIR)/package.mk

define KernelPackage/rtl8821cu
  SUBMENU:=Wireless Drivers
  TITLE:=Realtek RTL8811CU/RTL8821CU USB WiFi (morrownr)
  DEPENDS:=+kmod-cfg80211 +kmod-usb-core
  FILES:=$(PKG_BUILD_DIR)/8821cu.ko
  AUTOLOAD:=$(call AutoProbe,8821cu)
  PROVIDES:=kmod-rtl8821cu
endef

NOSTDINC_FLAGS:= \
	$(KERNEL_NOSTDINC_FLAGS) \
	-I$(PKG_BUILD_DIR) \
	-I$(PKG_BUILD_DIR)/include \
	-I$(STAGING_DIR)/usr/include/mac80211-backport \
	-I$(STAGING_DIR)/usr/include/mac80211-backport/uapi \
	-I$(STAGING_DIR)/usr/include/mac80211 \
	-I$(STAGING_DIR)/usr/include/mac80211/uapi \
	-include backport/autoconf.h \
	-include backport/backport.h

NOSTDINC_FLAGS+= \
	-DRTW_SINGLE_WIPHY \
	-DRTW_USE_CFG80211_STA_EVENT \
	-DCONFIG_IOCTL_CFG80211 \
	-DBUILD_OPENWRT \
	-DRTW_CFG80211_V72_API

# RTW_CFG80211_V72_API：OpenWrt master 的 mac80211 用 backports v7.2（cfg80211 API 为
# Linux 7.2 形态），而 backport 不改 LINUX_VERSION_CODE，驱动自身的版本判断覆盖不到；
# 显式开启补丁 patches/001-cfg80211-v72-wdev-api.patch 里的 7.2 API 适配。

# 驱动自带的 include/linux/wireless.h 用 #if 0 写死用户态分支（依赖 <sys/socket.h>），
# 会抢占内核头导致交叉编译失败，解包后删除
define Build/Prepare
	$(call Build/Prepare/Default)
	rm -f $(PKG_BUILD_DIR)/include/linux/wireless.h
endef

define Build/Compile
	+$(KERNEL_MAKE) $(PKG_JOBS) \
		M="$(PKG_BUILD_DIR)" \
		NOSTDINC_FLAGS="$(NOSTDINC_FLAGS)" \
		CONFIG_8821CU=m \
		USER_MODULE_NAME=8821cu \
		modules
endef

$(eval $(call KernelPackage,rtl8821cu))
