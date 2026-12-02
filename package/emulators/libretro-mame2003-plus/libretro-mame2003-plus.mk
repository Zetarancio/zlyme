################################################################################
#
#
# libretro-mame2003-plus
################################################################################
# ROCKNIX pin, reviewed 2026-12-02. Descends from the previous pin, including its GCC 15 rename.
LIBRETRO_MAME2003_PLUS_VERSION = e455f1783a9a3a3cd00d334e39ae35aaf33b1128
LIBRETRO_MAME2003_PLUS_SITE = $(call github,libretro,mame2003-plus-libretro,$(LIBRETRO_MAME2003_PLUS_VERSION))
LIBRETRO_MAME2003_PLUS_LICENSE = MAME
LIBRETRO_MAME2003_PLUS_DEPENDENCIES += retroarch

LIBRETRO_MAME2003_PLUS_PLATFORM = $(LIBRETRO_PLATFORM)

ifeq ($(BR2_aarch64),y)
LIBRETRO_MAME2003_PLUS_PLATFORM = unix
endif

define LIBRETRO_MAME2003_PLUS_BUILD_CMDS
	mkdir -p $(@D)/obj/mame/cpu/ccpu
	$(TARGET_CONFIGURE_OPTS) \
	    CFLAGS="$(TARGET_CFLAGS) -Wno-error=incompatible-pointer-types" \
	    $(MAKE) CXX="$(TARGET_CXX)" CC="$(TARGET_CC)" -C $(@D)/ \
	    -f Makefile platform="$(LIBRETRO_MAME2003_PLUS_PLATFORM)" \
        GIT_VERSION=" $(shell echo $(LIBRETRO_MAME2003_PLUS_VERSION) | cut -c 1-7)"
        rsync -a --exclude mame2003-plus.xml $(@D)/metadata/ $(@D)/metadata-install/
        gzip -9c $(@D)/metadata/mame2003-plus.xml > $(@D)/metadata-install/mame2003-plus.xml.gz
endef

define LIBRETRO_MAME2003_PLUS_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/mame2003_plus_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/mame078plus_libretro.so
	ln -sf mame078plus_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/mame2003_plus_libretro.so

	# Bios
    # Need to think of another way to use these files.
    # They take up a lot of space on tmpfs.
	mkdir -p $(TARGET_DIR)/usr/share/batocera/datainit/bios/mame2003-plus/samples
	cp -r $(@D)/metadata-install/* \
		$(TARGET_DIR)/usr/share/batocera/datainit/bios/mame2003-plus
endef

define LIBRETRO_MAME2003_PLUS_FORCE_O2
	$(SED) 's|O3|O2|g' $(@D)/Makefile
endef

LIBRETRO_MAME2003_PLUS_PRE_BUILD_HOOKS += LIBRETRO_MAME2003_PLUS_FORCE_O2

$(eval $(generic-package))
