include $(TOPDIR)/rules.mk

PKG_NAME:=sonikki
PKG_VERSION:=0.1.1.3
PKG_RELEASE:=2

CONCORD_TAG:=v0.1.1+3
CONCORD_HASH_aarch64:=05bb3193f2be25218bdc68857bb457c1333444fcf826c213e30964d8f2698a12
CONCORD_HASH_x86_64:=fe3855ab200091af5bee9807839037959765fdaa38fd67553a9657b7375ccabc

PKG_SOURCE:=concord-v$(PKG_VERSION)-$(ARCH)-unknown-linux-musl
PKG_SOURCE_URL:=https://github.com/concord-net/concord/releases/download/$(subst +,%2B,$(CONCORD_TAG))
PKG_HASH:=$(CONCORD_HASH_$(ARCH))

PKG_LICENSE:=GPL-3.0-or-later
PKG_MAINTAINER:=Seiry Yu <4397354+seiry@users.noreply.github.com>

include $(INCLUDE_DIR)/package.mk

# The core is an upstream release binary; stripping it would change its checksum.
STRIP:=:
RSTRIP:=:

define Package/sonikki
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Transparent Proxy with Concord on OpenWrt.
  URL:=https://github.com/seiry/OpenWrt-sonikki
  DEPENDS:=@(aarch64||x86_64) +ca-bundle +curl +yq +unzip firewall4 +ip-full +libstdcpp +libgcc +kmod-inet-diag +kmod-nft-socket +kmod-nft-tproxy +kmod-tun +kmod-dummy
  PROVIDES:=nikki
endef

define Package/sonikki/conffiles
/etc/config/nikki
/etc/nikki/mixin.yaml
endef

define Package/sonikki/install
	$(INSTALL_DIR) $(1)/etc/nikki
	$(INSTALL_DIR) $(1)/etc/nikki/ucode
	$(INSTALL_DIR) $(1)/etc/nikki/scripts
	$(INSTALL_DIR) $(1)/etc/nikki/nftables
	$(INSTALL_DIR) $(1)/etc/nikki/profiles
	$(INSTALL_DIR) $(1)/etc/nikki/subscriptions
	$(INSTALL_DIR) $(1)/etc/nikki/run
	$(INSTALL_DIR) $(1)/etc/nikki/run/providers
	$(INSTALL_DIR) $(1)/etc/nikki/run/providers/rule
	$(INSTALL_DIR) $(1)/etc/nikki/run/providers/proxy

	$(INSTALL_DIR) $(1)/usr/libexec/sonikki
	$(INSTALL_BIN) $(DL_DIR)/$(PKG_SOURCE) $(1)/usr/libexec/sonikki/concord
	echo "$(PKG_VERSION)" > $(1)/usr/libexec/sonikki/version

	$(INSTALL_DATA) $(CURDIR)/files/mixin.yaml $(1)/etc/nikki/mixin.yaml

	$(INSTALL_BIN) $(CURDIR)/files/ucode/include.uc $(1)/etc/nikki/ucode/include.uc
	$(INSTALL_BIN) $(CURDIR)/files/ucode/mixin.uc $(1)/etc/nikki/ucode/mixin.uc
	$(INSTALL_BIN) $(CURDIR)/files/ucode/hijack.ut $(1)/etc/nikki/ucode/hijack.ut

	$(INSTALL_BIN) $(CURDIR)/files/scripts/include.sh $(1)/etc/nikki/scripts/include.sh
	$(INSTALL_BIN) $(CURDIR)/files/scripts/firewall_include.sh $(1)/etc/nikki/scripts/firewall_include.sh
	$(INSTALL_BIN) $(CURDIR)/files/scripts/debug.sh $(1)/etc/nikki/scripts/debug.sh
	$(INSTALL_BIN) $(CURDIR)/files/scripts/update_core.sh $(1)/etc/nikki/scripts/update_core.sh
	$(INSTALL_BIN) $(CURDIR)/files/scripts/update_dashboard.sh $(1)/etc/nikki/scripts/update_dashboard.sh

	$(INSTALL_BIN) $(CURDIR)/files/nftables/geoip_cn.nft $(1)/etc/nikki/nftables/geoip_cn.nft
	$(INSTALL_BIN) $(CURDIR)/files/nftables/geoip6_cn.nft $(1)/etc/nikki/nftables/geoip6_cn.nft

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) $(CURDIR)/files/nikki.conf $(1)/etc/config/nikki

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) $(CURDIR)/files/nikki.init $(1)/etc/init.d/nikki

	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) $(CURDIR)/files/uci-defaults/firewall.sh $(1)/etc/uci-defaults/99_firewall_nikki
	$(INSTALL_BIN) $(CURDIR)/files/uci-defaults/init.sh $(1)/etc/uci-defaults/99_init_nikki
	$(INSTALL_BIN) $(CURDIR)/files/uci-defaults/migrate.sh $(1)/etc/uci-defaults/99_migrate_nikki

	$(INSTALL_DIR) $(1)/etc/hotplug.d/net
	$(INSTALL_BIN) $(CURDIR)/files/nikki.hotplug.net $(1)/etc/hotplug.d/net/99-nikki

	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) $(CURDIR)/files/nikki.upgrade $(1)/lib/upgrade/keep.d/nikki
endef

define Package/sonikki/postrm
#!/bin/sh
if [ -z $${IPKG_INSTROOT} ]; then
	uci -q batch <<-EOF > /dev/null
		del firewall.nikki
		commit firewall
	EOF
fi
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile

endef

$(eval $(call BuildPackage,sonikki))
