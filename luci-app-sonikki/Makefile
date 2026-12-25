include $(TOPDIR)/rules.mk

PKG_VERSION:=0.1.1.3
PKG_RELEASE:=1
PKG_PO_VERSION:=$(PKG_VERSION)-r$(PKG_RELEASE)
PKG_PROVIDES:=luci-app-nikki

LUCI_TITLE:=LuCI Support for sonikki
LUCI_DEPENDS:=+luci-base +sonikki

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
