################################################################################
#
#
# libretro-prosystem
################################################################################
# Version: Commits on Aug 22, 2026
LIBRETRO_PROSYSTEM_VERSION = 8a88014287c7a01cd568067e5a557d0a2b2a051f
LIBRETRO_PROSYSTEM_SITE = $(call github,libretro,prosystem-libretro,$(LIBRETRO_PROSYSTEM_VERSION))
LIBRETRO_PROSYSTEM_LICENSE = GPL-2.0-or-later
LIBRETRO_PROSYSTEM_LICENSE_FILES = License.txt
LIBRETRO_PROSYSTEM_DEPENDENCIES += retroarch

LIBRETRO_PROSYSTEM_PLATFORM = $(LIBRETRO_PLATFORM)

ifeq ($(BR2_PACKAGE_FLIP_NEVER),y)
LIBRETRO_PROSYSTEM_PLATFORM = armv
else ifeq ($(BR2_PACKAGE_FLIP_NEVER),y)
LIBRETRO_PROSYSTEM_PLATFORM = rpi1
else ifeq ($(BR2_PACKAGE_FLIP_NEVER),y)
LIBRETRO_PROSYSTEM_PLATFORM = rpi2
else ifeq ($(BR2_PACKAGE_FLIP_NEVER),y)
LIBRETRO_PROSYSTEM_PLATFORM = rpi3_64
else ifeq ($(BR2_PACKAGE_FLIP_NEVER),y)
LIBRETRO_PROSYSTEM_PLATFORM = rpi4
else ifeq ($(BR2_PACKAGE_FLIP_NEVER),y)
LIBRETRO_PROSYSTEM_PLATFORM = rpi5
else ifeq ($(BR2_aarch64),y)
LIBRETRO_PROSYSTEM_PLATFORM = unix
endif

define LIBRETRO_PROSYSTEM_BUILD_CMDS
	$(TARGET_CONFIGURE_OPTS) $(MAKE) CXX="$(TARGET_CXX)" CC="$(TARGET_CC)" -C $(@D)/ \
	    -f Makefile platform="$(LIBRETRO_PROSYSTEM_PLATFORM)" \
        GIT_VERSION="-$(shell echo $(LIBRETRO_PROSYSTEM_VERSION) | cut -c 1-7)"
endef

define LIBRETRO_PROSYSTEM_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/prosystem_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/prosystem_libretro.so
endef

$(eval $(generic-package))
