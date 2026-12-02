################################################################################
#
#
# libretro-yabasanshiro
################################################################################
# yabasanshiro tip, 2026-11-25. The AArch64 dynarec is in the upstream makefile.
# Need to use this branch : https://github.com/libretro/yabause/tree/yabasanshiro
LIBRETRO_YABASANSHIRO_BRANCH = yabasanshiro
LIBRETRO_YABASANSHIRO_VERSION = 10f50efbbfed745757ce20d34ced7c80f06c68dd
LIBRETRO_YABASANSHIRO_SITE = $(call github,libretro,yabause,$(LIBRETRO_YABASANSHIRO_VERSION))
LIBRETRO_YABASANSHIRO_LICENSE = GPLv2
LIBRETRO_YABASANSHIRO_DEPENDENCIES += retroarch

# unix selects desktop GL. odroid-c4 is the AArch64 GLES platform and
# enables the SH2 dynarec.
LIBRETRO_YABASANSHIRO_PLATFORM = odroid-c4
LIBRETRO_YABASANSHIRO_TARGET_LDFLAGS = $(TARGET_LDFLAGS)

ifeq ($(BR2_PACKAGE_HAS_LIBMALI),y)
LIBRETRO_YABASANSHIRO_DEPENDENCIES += libmali
LIBRETRO_YABASANSHIRO_TARGET_LDFLAGS += -lmali
endif

# yabause.c calls SH2DynShowSttaics (defined in C++) with no prototype.
define LIBRETRO_YABASANSHIRO_BUILD_CMDS
	$(TARGET_CONFIGURE_OPTS) \
	    CFLAGS="$(TARGET_CFLAGS) -Wno-error=implicit-function-declaration" \
	    LDFLAGS="$(LIBRETRO_YABASANSHIRO_TARGET_LDFLAGS)" \
	    $(MAKE) CXX="$(TARGET_CXX)" CC="$(TARGET_CC)" \
	    -C $(@D)/yabause/src/libretro -f Makefile \
	    platform="$(LIBRETRO_YABASANSHIRO_PLATFORM)" \
	    GIT_VERSION="-$(shell echo $(LIBRETRO_YABASANSHIRO_VERSION) | cut -c 1-7)"
endef

define LIBRETRO_YABASANSHIRO_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/yabause/src/libretro/yabasanshiro_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/yabasanshiro_libretro.so
endef

$(eval $(generic-package))
