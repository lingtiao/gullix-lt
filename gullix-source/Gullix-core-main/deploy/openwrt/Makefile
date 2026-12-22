# OpenWrt SDK package definition for Gullix Gateway (structure follows
# OpenWrt package conventions). Prebuilt static binaries are expected in
# GULLIX_BIN_DIR (amd64/arm64/armv7 per target); use the locally verifiable
# build-ipk.sh to create an .ipk without an OpenWrt SDK.
include $(TOPDIR)/rules.mk

PKG_NAME:=gullix-gateway
PKG_VERSION:=0.7.5
PKG_RELEASE:=1
PKG_LICENSE:=AGPL-3.0
PKG_MAINTAINER:=Gullix
PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk

GULLIX_BIN_DIR?=$(CURDIR)/bin

define Package/gullix-gateway
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=Gullix P2P LAN gateway
  DEPENDS:=@(x86_64||aarch64||arm) +kmod-tun +ip-full +ca-bundle +firewall4 +luci-base
endef

define Package/gullix-gateway/description
  Gullix P2P node with procd services, UCI/LuCI gateway configuration,
  nftables forwarding/MSS and automatic LAN route support.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
endef

define Package/gullix-gateway/conffiles
/etc/config/gullix
endef

define Package/gullix-gateway/install
	$(INSTALL_DIR) $(1)/opt/gullix $(1)/etc/init.d $(1)/usr/sbin $(1)/usr/lib/gullix
	$(INSTALL_DIR) $(1)/etc/config $(1)/usr/share/gullix
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/gullix $(1)/usr/share/luci/menu.d $(1)/usr/share/rpcd/acl.d
	$(INSTALL_BIN) $(GULLIX_BIN_DIR)/gullix-core $(1)/opt/gullix/gullix-core
	$(INSTALL_BIN) $(GULLIX_BIN_DIR)/gullix-init $(1)/opt/gullix/gullix-init
	-$(INSTALL_BIN) $(GULLIX_BIN_DIR)/gullix-web $(1)/opt/gullix/gullix-web
	-$(INSTALL_BIN) $(GULLIX_BIN_DIR)/gullix-tui $(1)/opt/gullix/gullix-tui
	$(INSTALL_BIN) ./gullix-core.init $(1)/etc/init.d/gullix-core
	$(INSTALL_BIN) ./gullix-web.init $(1)/etc/init.d/gullix-web
	$(INSTALL_BIN) ./gullix-gateway-sync.sh $(1)/usr/sbin/gullix-gateway-sync
	$(INSTALL_CONF) ./gateway-common.sh $(1)/usr/lib/gullix/gateway-common.sh
	$(INSTALL_CONF) ./gullix-gateway.nft $(1)/usr/lib/gullix/gullix-gateway.nft
	$(INSTALL_BIN) ./gullix-gateway-fw4.sh $(1)/usr/share/gullix/gullix-gateway-fw4.sh
	$(INSTALL_CONF) ./gullix.config.default $(1)/etc/config/gullix
	$(INSTALL_BIN) ./client-route.sh $(1)/usr/share/gullix/client-route.sh
	$(INSTALL_CONF) ./README.md $(1)/usr/share/gullix/README.md
	$(INSTALL_CONF) ./luci/htdocs/luci-static/resources/view/gullix/gateway.js $(1)/www/luci-static/resources/view/gullix/gateway.js
	$(INSTALL_CONF) ./luci/usr/share/luci/menu.d/luci-app-gullix.json $(1)/usr/share/luci/menu.d/luci-app-gullix.json
	$(INSTALL_CONF) ./luci/usr/share/rpcd/acl.d/luci-app-gullix.json $(1)/usr/share/rpcd/acl.d/luci-app-gullix.json
endef

$(eval $(call BuildPackage,gullix-gateway))
