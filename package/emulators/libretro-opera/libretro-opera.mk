################################################################################
#
#
# libretro-opera
################################################################################
# Version: Commits on Jan 13, 2024
LIBRETRO_OPERA_VERSION = 54fe4f3754e9b69c83ff50b5def5d6c60fef06ce
LIBRETRO_OPERA_SITE = $(call github,libretro,opera-libretro,$(LIBRETRO_OPERA_VERSION))
LIBRETRO_OPERA_LICENSE = LGPL/Non-commercial
LIBRETRO_OPERA_DEPENDENCIES += retroarch

LIBRETRO_OPERA_PLATFORM=$(LIBRETRO_PLATFORM)

define LIBRETRO_OPERA_BUILD_CMDS
	$(TARGET_CONFIGURE_OPTS) $(MAKE) CXX="$(TARGET_CXX)" CC="$(TARGET_CC)" -C $(@D)/ \
	    platform="$(LIBRETRO_OPERA_PLATFORM)" HAVE_CDROM=0 \
	    GIT_VERSION="-$(shell echo $(LIBRETRO_OPERA_VERSION) | cut -c 1-7)"
endef

define LIBRETRO_OPERA_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/opera_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/opera_libretro.so
endef

$(eval $(generic-package))
