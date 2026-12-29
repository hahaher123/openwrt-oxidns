# SPDX-License-Identifier: GPL-3.0-or-later
#
# OpenWrt package for the OxiDNS core binary.
#
#   Upstream project : https://github.com/svenshi/oxidns   (GPL-3.0-or-later)
#   Companion LuCI   : https://github.com/svenshi/luci-app-oxidns
#
# This Makefile is NOT part of the upstream OxiDNS project and is not
# maintained by it. It exists for one purpose only: cross-compiling OxiDNS
# from source inside an OpenWrt buildroot / SDK.
#
# Layout produced by this package (identical to the paths used by
# luci-app-oxidns and by the official release archives):
#
#   /usr/bin/oxidns                        core binary
#   /etc/oxidns/config.yaml                default configuration
#   /usr/share/oxidns/webui/               WebUI static assets
#
# The WebUI is not built here. Upstream publishes it prebuilt inside every
# release archive (webui/), and that is the artifact the official Docker image,
# the Debian package and install.sh all consume - see
# https://oxidns.org/webui. This Makefile downloads the x86_64 musl archive for
# that one directory. The assets are plain HTML/CSS/JS/fonts with no native
# code, so a single copy is correct for every architecture, and it avoids a
# pnpm/Next.js build inside the buildroot.
#
# The PROCD init script (/etc/init.d/oxidns) and the UCI file
# (/etc/config/oxidns) are deliberately NOT shipped by this package:
# luci-app-oxidns already provides both. Shipping them here would make the two
# packages collide on those paths, so this package only ships the core binary
# and the files that luci-app-oxidns does not provide.

include $(TOPDIR)/rules.mk

PKG_NAME:=oxidns
# apk-tools 3 (OpenWrt 25.12) only accepts a hyphen as the -r<release>
# separator; a semver-style "-nightly.YYYYMMDD" makes `apk mkpkg` fail with
# "package version is invalid". "_git<date>" is valid apk syntax and sorts
# below the plain 1.8.0 release, so a future stable 1.8.0 upgrades cleanly.
PKG_VERSION:=1.8.0_git20261228
PKG_RELEASE:=1

# Nightly build: upstream publishes a rolling "nightly" tag (currently
# 8d4f8f13) instead of a version tag, and its archive top level directory is
# "oxidns-nightly" rather than "oxidns-<version>".
PKG_SOURCE:=nightly.tar.gz
PKG_SOURCE_URL:=https://github.com/svenshi/oxidns/archive/refs/tags
PKG_HASH:=3bba6cefebb7cab7ca9080ff059b7d17db7bf2064e87a515e7b79a4a311b0bdc
PKG_BUILD_DIR:=$(BUILD_DIR)/oxidns-nightly

PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=openwrt-oxidns contributors <libiegou2025@gmail.com>

# Nightly's oxidns-proto depends on smallvec 2.0 (rust-version 1.100, stable
# allocator_api), which no OpenWrt Rust toolchain provides yet (25.12: 1.96,
# master: 1.99.1). Use the official prebuilt static musl x86_64 binary from the
# same nightly release archive instead of compiling Rust from source; upstream
# sources are left untouched.
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16

include $(INCLUDE_DIR)/package.mk

# --- WebUI assets ------------------------------------------------------------
#
# The WebUI ships prebuilt only inside the release archives, never in the tag
# archive (which carries the unbuilt Next.js sources). We take it from the
# x86_64 musl archive: upstream always publishes that one, and webui/ is
# platform independent. The archive also carries a binary and config.yaml;
# Build/Prepare extracts webui/ only.
#
# Upstream publishes no musl asset for mips/mipsel/mips64/powerpc/loongarch64/
# riscv64, so deriving the archive name from $(ARCH) would break the build on
# those targets. Fetching a single archive for all of them is what the official
# Debian package and Docker image do as well.
#
# Download/... must come after package.mk: download.mk is what defines the
# Download macro.
OXIDNS_WEBUI_ARCHIVE:=oxidns-x86_64-unknown-linux-musl.tar.gz
OXIDNS_WEBUI_URL:=https://github.com/svenshi/oxidns/releases/download/nightly
# Kept as its own variable so scripts/sync-upstream.sh can rewrite exactly this
# line on a version bump without touching PKG_HASH.
OXIDNS_WEBUI_HASH:=7e3edfe7c096e6da3f4b7dc28a04d0d107259dd62366390c98d6bb2fc943cf95

define Download/oxidns-webui
  FILE:=$(OXIDNS_WEBUI_ARCHIVE)
  URL:=$(OXIDNS_WEBUI_URL)
  HASH:=$(OXIDNS_WEBUI_HASH)
endef
$(eval $(call Download,oxidns-webui))

# --- upstream supported architectures (see lang/rust/rust-values.mk) ---------
OXIDNS_ARCH_DEPENDS:=@(aarch64||arm||i386||loongarch64||mips||mips64||mips64el||mipsel||powerpc||powerpc64||riscv64||x86_64)

# --- compile-time feature bundle --------------------------------------------
# OxiDNS ships three bundles (bundles -> granular flags -> optional deps).
# "full" is what the upstream release archives and luci-app-oxidns expect.
OXIDNS_BUNDLE:=full
ifeq ($(CONFIG_OXIDNS_BUNDLE_MINIMAL),y)
  OXIDNS_BUNDLE:=minimal
else ifeq ($(CONFIG_OXIDNS_BUNDLE_STANDARD),y)
  OXIDNS_BUNDLE:=standard
endif

# Prebuilt nightly binary is the upstream "full" bundle (same as the default
# OXIDNS_BUNDLE); no Rust compile-time features are selected here.

define Package/oxidns
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  TITLE:=OxiDNS - programmable DNS engine (Rust)
  URL:=https://github.com/svenshi/oxidns
  # geo 数据 /usr/share/v2ray/{geoip.dat,geosite.dat} 不再由 v2ray-geoip /
  # v2ray-geosite 两个包提供：整机镜像里它们是 FILES 覆盖层的一部分（构建时
  # 从 Loyalsoldier/v2ray-rules-dat 下载，见 openwrt-imagebuilder 仓库），
  # 设备上由 oxidns 自己的 download 插件刷新（本包的 keep.d 也保留了该目录）。
  # 不再声明这两个依赖 —— 裸装本包（不经镜像）时 geo 数据为空，属已知取舍，
  # 由 download 插件在首次启动时补齐（startup_if_missing）。
  DEPENDS:=$(OXIDNS_ARCH_DEPENDS) +libgcc
endef

define Package/oxidns/description
  OxiDNS is a high-performance, programmable DNS engine written in Rust, aimed
  at software routers, OpenWrt, homelabs and other advanced self-hosted DNS
  setups. It composes matching, caching, forwarding, fallback, rewriting, local
  answers and system side effects into one declarative, explainable pipeline and
  ships a management API, a WebUI, query records and Prometheus metrics.

  Built from source inside the OpenWrt build system. The package layout is
  exactly the one luci-app-oxidns expects, so the two are meant to be installed
  together:

      apk add oxidns luci-app-oxidns

  luci-app-oxidns supplies the procd service, the UCI configuration and the LuCI
  pages; this package supplies the core binary, its default config and the
  prebuilt WebUI assets.

  Upstream project: https://github.com/svenshi/oxidns
endef

define Package/oxidns/conffiles
/etc/oxidns/config.yaml
endef

# 升级后重启服务。
#
# apk/opkg 只替换 /usr/bin/oxidns，正在运行的进程继续持有已删除的旧 inode ——
# 表现就是「装了新版本，但行为一点没变」。2026-11-12 从 1.6.1 升 1.7.1 时实测踩到：
#   /proc/<pid>/exe -> /usr/bin/oxidns (deleted)
# 进程带着旧 inode 又跑了近一天，直到手动 restart 才真正切到 1.7.1。
#
# 两个判断不能省：
#   1. IPKG_INSTROOT 非空 = 在镜像里安装（buildroot / imagebuilder），
#      此时不能去动宿主机的 init 系统。
#   2. 只在服务正在运行时重启。服务脚本由 luci-app-oxidns 提供；只装了内核包、
#      或用户故意停用了服务的场景，postinst 不应该把进程拉起来 —— 那会改变
#      用户明确表达过的状态。
define Package/oxidns/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT:-}" ] && exit 0
if [ -x /etc/init.d/oxidns ] && pidof oxidns >/dev/null 2>&1; then
	/etc/init.d/oxidns restart >/dev/null 2>&1 || true
fi
exit 0
endef

# --- prepare -----------------------------------------------------------------
# Default Prepare unpacks the tag archive. The WebUI lives in a second archive,
# so it is extracted next to the sources and installed from there.
#
# The release archive is flat: the entries are LICENSE, config.yaml, oxidns and
# webui/, with no wrapping top-level directory. Listing the member as plain
# `webui` extracts the whole subtree and exits 0.
#
# Do NOT use the tag-archive style patterns here. Measured against the real
# v1.6.0 musl archive:
#   '*/webui' '*/webui/*' (--strip-components=1)  -> rc=2, "Not found in archive"
#     (the */ prefix needs a parent dir, which a flat archive has not got -
#      this is what broke the first v1.6.0-r2 build)
#   --wildcards 'webui' 'webui/*'                 -> rc=2 on 'webui/*'
#     (the second pattern matches no member on its own, and tar treats that as
#      an error, which would fail the build)
#   webui                                         -> rc=0, 92 files, index.html
#
# No --strip-components for the same reason: stripping one component would
# remove the webui/ level itself and scatter index.html and _next/ across
# webui-dist. Only webui/ is kept - the binary next to it is the wrong build
# for a cross-compiled package.
define Build/Prepare
	$(call Build/Prepare/Default)

	# The CI "Restore host toolchain" cache restores $(DL_DIR), which can
	# contain an older release archive with this exact filename. OpenWrt's
	# Download rule skips hash verification when a cached file already exists,
	# so verify explicitly and re-fetch from the nightly URL on mismatch.
	@printf '%s  %s\n' "$(OXIDNS_WEBUI_HASH)" "$(DL_DIR)/$(OXIDNS_WEBUI_ARCHIVE)" \
		| sha256sum -c - >/dev/null 2>&1 || { \
			rm -f "$(DL_DIR)/$(OXIDNS_WEBUI_ARCHIVE)"; \
			curl -fsSL -o "$(DL_DIR)/$(OXIDNS_WEBUI_ARCHIVE)" \
				"$(OXIDNS_WEBUI_URL)/$(OXIDNS_WEBUI_ARCHIVE)"; \
			printf '%s  %s\n' "$(OXIDNS_WEBUI_HASH)" "$(DL_DIR)/$(OXIDNS_WEBUI_ARCHIVE)" \
				| sha256sum -c -; \
		}

	rm -rf $(PKG_BUILD_DIR)/webui-dist
	mkdir -p $(PKG_BUILD_DIR)/webui-dist
	$(TAR) -xzf $(DL_DIR)/$(OXIDNS_WEBUI_ARCHIVE) \
		-C $(PKG_BUILD_DIR)/webui-dist webui

	[ -f $(PKG_BUILD_DIR)/webui-dist/webui/index.html ] || { \
		echo "WebUI index.html missing from $(OXIDNS_WEBUI_ARCHIVE)" >&2; \
		exit 1; \
	}
endef

# --- compile -----------------------------------------------------------------
# Install the official prebuilt static musl x86_64 binary from the nightly
# release archive (verified by OXIDNS_WEBUI_HASH on download). No upstream
# source patching and no Rust host toolchain required.
define Build/Compile
	mkdir -p $(PKG_INSTALL_DIR)/bin
	$(TAR) -xzf $(DL_DIR)/$(OXIDNS_WEBUI_ARCHIVE) -C $(PKG_INSTALL_DIR)/bin oxidns
	chmod 0755 $(PKG_INSTALL_DIR)/bin/oxidns
endef

define Package/oxidns/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/bin/oxidns $(1)/usr/bin/oxidns

	$(INSTALL_DIR) $(1)/etc/oxidns
	$(INSTALL_CONF) ./files/oxidns.yaml $(1)/etc/oxidns/config.yaml

	# WebUI static assets, unpacked in Build/Prepare from the official
	# release archive. CP -fpR keeps the directory tree (Next.js emits
	# nested routes and _next/static/*). Modes are normalised afterwards:
	# the archive only carries whatever the upstream CI runner had, and
	# the package would otherwise ship those modes verbatim.
	$(INSTALL_DIR) $(1)/usr/share/oxidns/webui
	$(CP) $(PKG_BUILD_DIR)/webui-dist/webui/. $(1)/usr/share/oxidns/webui/
	$(FIND) $(1)/usr/share/oxidns/webui -type d -exec chmod 0755 {} +
	$(FIND) $(1)/usr/share/oxidns/webui -type f -exec chmod 0644 {} +

	# keep.d: /etc/oxidns/ (rule/*.txt) and /usr/share/v2ray/ (the shared
	# geoip.dat / geosite.dat) are runtime data the package does not ship.
	# Nothing else claims them, so without this entry every full sysupgrade
	# wipes them and the daemon fails to start (seen on the 25.12.5 ->
	# 25.12.6 upgrade).
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) ./files/oxidns.keep $(1)/lib/upgrade/keep.d/oxidns
endef

define Package/oxidns/config
	source "$(SOURCE)/Config.in"
endef

$(eval $(call BuildPackage,oxidns))
