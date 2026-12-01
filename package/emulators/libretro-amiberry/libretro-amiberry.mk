################################################################################
#
# libretro-amiberry
#
################################################################################

LIBRETRO_AMIBERRY_VERSION = v8.5.0
LIBRETRO_AMIBERRY_SITE = $(call github,BlitterStudio,amiberry,$(LIBRETRO_AMIBERRY_VERSION))
LIBRETRO_AMIBERRY_SOURCE = amiberry-$(LIBRETRO_AMIBERRY_VERSION).tar.gz
LIBRETRO_AMIBERRY_DL_SUBDIR = amiberry
LIBRETRO_AMIBERRY_LICENSE = GPL-3.0, MIT (Dear ImGui), ISC (lhasa), MPL-2.0 or GPL-2.0-or-later (floppybridge), MIT (nlohmann/json), ISC (libco), MIT (libretro-common)
LIBRETRO_AMIBERRY_LICENSE_FILES = \
	LICENSE \
	external/imgui/LICENSE.txt \
	external/lhasa/COPYING.md \
	external/floppybridge/src/FloppyBridge.h
# Commits recorded by the v8.5.0 gitlinks. The GitHub archive leaves both
# directories empty. libretro-common has no separate license file; the seven
# files the Makefile compiles carry their own MIT notices. libco's LICENSE is
# inside its archive.
LIBRETRO_AMIBERRY_EXTRA_DOWNLOADS = \
	https://github.com/higan-emu/libco/archive/e18e09d634d612a01781168ad4d76be10a7e3bad.tar.gz \
	https://github.com/libretro/libretro-common/archive/76a3d54feb0ee0ce9d59b90aa24694f3782063d3.tar.gz
LIBRETRO_AMIBERRY_DEPENDENCIES = retroarch json-for-modern-cpp zlib

# v8.5.0 libretro/Makefile defaults ARCH from uname and downloads
# nlohmann json v3.11.3 when libretro/deps/nlohmann/json.hpp is missing.
# The staged json-for-modern-cpp tree is 3.12.0 and already satisfies
# <nlohmann/json.hpp>. Point the order-only rule at it before make runs.
define LIBRETRO_AMIBERRY_BUILD_CMDS
	rm -rf $(@D)/libretro/libco $(@D)/libretro/libretro-common
	mkdir -p $(@D)/libretro/libco $(@D)/libretro/libretro-common
	tar -xzf $(LIBRETRO_AMIBERRY_DL_DIR)/e18e09d634d612a01781168ad4d76be10a7e3bad.tar.gz \
		-C $(@D)/libretro/libco --strip-components=1
	tar -xzf $(LIBRETRO_AMIBERRY_DL_DIR)/76a3d54feb0ee0ce9d59b90aa24694f3782063d3.tar.gz \
		-C $(@D)/libretro/libretro-common --strip-components=1
	test -f $(@D)/libretro/libco/libco.h
	test -f $(@D)/libretro/libco/libco.c
	test -f $(@D)/libretro/libretro-common/file/file_path.c
	mkdir -p $(@D)/libretro/deps
	ln -sfn $(STAGING_DIR)/usr/include/nlohmann $(@D)/libretro/deps/nlohmann
	test -f $(@D)/libretro/deps/nlohmann/json.hpp
	$(TARGET_CONFIGURE_OPTS) $(MAKE) -C $(@D)/libretro \
		platform=unix ARCH=aarch64 \
		CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" \
		CROSS_COMPILE="$(TARGET_CROSS)"
endef

define LIBRETRO_AMIBERRY_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/libretro/amiberry_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/amiberry_libretro.so
	rm -f $(TARGET_DIR)/usr/bin/amiberry \
		$(TARGET_DIR)/usr/share/zlyme/amiberry-whdboot.sh \
		"$(TARGET_DIR)/usr/share/nextui/artbook/tools/Amiga WHDBoot.png"
	rm -rf $(TARGET_DIR)/usr/share/amiberry \
		$(TARGET_DIR)/usr/lib/amiberry \
		"$(TARGET_DIR)/usr/share/nextui/paks/Tools/Amiga WHDBoot.pak"
	mkdir -p $(TARGET_DIR)/usr/share/amiberry
	cp -a $(@D)/whdboot $(TARGET_DIR)/usr/share/amiberry/
endef

$(eval $(generic-package))
