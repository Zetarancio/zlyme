################################################################################
#
#
# libretro-stella
################################################################################
# ROCKNIX pin, reviewed 2026-12-02. The libretro history was rewritten; this is the commit ROCKNIX builds.
LIBRETRO_STELLA_VERSION = 514efcfea1216d43b0ed9068669a5d456e011c26
LIBRETRO_STELLA_SITE = $(call github,stella-emu,stella,$(LIBRETRO_STELLA_VERSION))
LIBRETRO_STELLA_LICENSE = GPLv2
LIBRETRO_STELLA_DEPENDENCIES += retroarch

LIBRETRO_STELLA_PLATFORM = $(LIBRETRO_PLATFORM)

define LIBRETRO_STELLA_BUILD_CMDS
	$(TARGET_CONFIGURE_OPTS) $(MAKE) CXX="$(TARGET_CXX)" CC="$(TARGET_CC)" -C \
	    $(@D)/src/os/libretro -f Makefile platform="$(LIBRETRO_STELLA_PLATFORM)" \
        GIT_VERSION="-$(shell echo $(LIBRETRO_STELLA_VERSION) | cut -c 1-7)"
endef

define LIBRETRO_STELLA_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/src/os/libretro/stella_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/stella_libretro.so
endef

$(eval $(generic-package))
