################################################################################
#
#
# libretro-a5200
################################################################################
# Upstream tip 2026-08-01. Returns NULL when the on-screen keyboard allocation fails.
LIBRETRO_A5200_VERSION = 40c6f2f1ad4a3145b328d5baaf010fae6c7e752b
LIBRETRO_A5200_SITE = $(call github,libretro,a5200,$(LIBRETRO_A5200_VERSION))
LIBRETRO_A5200_LICENSE = GPLv2
LIBRETRO_A5200_DEPENDENCIES += retroarch

LIBRETRO_A5200_PLATFORM = $(LIBRETRO_PLATFORM)

ifeq ($(BR2_arm),y)
LIBRETRO_A5200_PLATFORM = ARCH=armv
else ifeq ($(BR2_aarch64),y)
LIBRETRO_A5200_PLATFORM = ARCH=aarch64
endif

define LIBRETRO_A5200_BUILD_CMDS
	$(TARGET_CONFIGURE_OPTS) $(MAKE) CXX="$(TARGET_CXX)" CC="$(TARGET_CC)" \
	    -C $(@D)/ -f Makefile platform="$(LIBRETRO_A5200_PLATFORM)" \
        GIT_VERSION="-$(shell echo $(LIBRETRO_A5200_VERSION) | cut -c 1-7)"
endef

define LIBRETRO_A5200_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/a5200_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/a5200_libretro.so
endef

$(eval $(generic-package))
