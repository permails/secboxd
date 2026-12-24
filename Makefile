# Copyright (C) 2026 permails <logo@permails.com>
# This is free software, licensed under the Apache License, Version 2.0

include $(TOPDIR)/rules.mk

PKG_NAME:=secboxd
PKG_VERSION:=26.12
PKG_RELEASE:=1
PKG_LICENSE:=Apache-2.0
PKG_MAINTAINER:=permails <logo@permails.com>

include $(INCLUDE_DIR)/package.mk

define Package/secboxd
	SECTION:=net
	CATEGORY:=Network
	TITLE:=SecBox ucode nftables security daemon
	DEPENDS:=+ucode +ucode-mod-ubus +ucode-mod-uloop +ucode-mod-uci +ucode-mod-fs +ucode-mod-log +nftables +kmod-nft-core +curl +ca-bundle +rpcd +rpcd-mod-rpcsys
	PKGARCH:=all
endef

define Package/secboxd/description
SecBox is a native ucode firewall and threat-intelligence daemon that manages
nftables sets, dynamic domain resolution (DDNS), external threat feeds, GeoIP/ASN
filtering, and brute-force log monitoring in RAM.
endef

define Package/secboxd/conffiles
/etc/config/secbox
/etc/secbox/secbox.allowlist
/etc/secbox/secbox.blocklist
/etc/secbox/secbox.custom.feeds
endef

define Build/Prepare
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/secboxd/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/secboxd $(1)/usr/sbin/secboxd

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/secbox.init $(1)/etc/init.d/secbox

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/secbox.conf $(1)/etc/config/secbox

	$(INSTALL_DIR) $(1)/etc/secbox
	$(INSTALL_CONF) ./files/secbox.allowlist $(1)/etc/secbox/secbox.allowlist
	$(INSTALL_CONF) ./files/secbox.blocklist $(1)/etc/secbox/secbox.blocklist
	$(INSTALL_CONF) ./files/secbox.countries $(1)/etc/secbox/secbox.countries
	$(INSTALL_CONF) ./files/secbox.feeds $(1)/etc/secbox/secbox.feeds
	$(INSTALL_CONF) ./files/secbox.custom.feeds $(1)/etc/secbox/secbox.custom.feeds
	$(INSTALL_CONF) ./files/firehol1.v4.txt $(1)/etc/secbox/firehol1.v4.txt

	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/90-secboxd-enable $(1)/etc/uci-defaults/90-secboxd-enable
endef

$(eval $(call BuildPackage,secboxd))
