################################################################################
#
# libretro-dolphin
#
# libretro/dolphin 09b3ef04 merges the Dolphin 2609b hotfix. The core
# draws through RetroArch, so the standalone DRM frontend is not built.
#
################################################################################

LIBRETRO_DOLPHIN_VERSION = 09b3ef04d08adc0b57ddc8a52e6366f95cf9de06
LIBRETRO_DOLPHIN_SITE = https://github.com/libretro/dolphin
LIBRETRO_DOLPHIN_SITE_METHOD = git
LIBRETRO_DOLPHIN_GIT_SUBMODULES = YES
LIBRETRO_DOLPHIN_LICENSE = GPL-2.0-or-later
LIBRETRO_DOLPHIN_LICENSE_FILES = COPYING
LIBRETRO_DOLPHIN_SUPPORTS_IN_SOURCE_BUILD = NO

LIBRETRO_DOLPHIN_DEPENDENCIES = libevdev ffmpeg zlib libpng lzo libusb libcurl
LIBRETRO_DOLPHIN_DEPENDENCIES += xz host-xz libdrm retroarch
# The configured core links these. They have to be staged before CMake
# runs, or a clean build picks a vendored copy or skips the feature.
LIBRETRO_DOLPHIN_DEPENDENCIES += bluez5_utils hidapi bzip2 enet zstd

LIBRETRO_DOLPHIN_CONF_OPTS = -DCMAKE_BUILD_TYPE=Release
LIBRETRO_DOLPHIN_CONF_OPTS += -DBUILD_SHARED_LIBS=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DDISTRIBUTOR='zlyme'
LIBRETRO_DOLPHIN_CONF_OPTS += -DLIBRETRO=ON
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_QT=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_NOGUI=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_CLI_TOOL=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_X11=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_WAYLAND=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_EGL=ON
LIBRETRO_DOLPHIN_CONF_OPTS += -DUSE_DISCORD_PRESENCE=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DUSE_MGBA=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DUSE_UPNP=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_TESTS=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_AUTOUPDATE=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_ANALYTICS=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DUSE_SYSTEM_LIBS=AUTO
LIBRETRO_DOLPHIN_CONF_OPTS += -DUSE_SYSTEM_FMT=OFF
LIBRETRO_DOLPHIN_CONF_OPTS += -DUSE_RETRO_ACHIEVEMENTS=ON
# Host CMake 4 dropped policies older than 3.5. pugixml still asks for 3.3.
LIBRETRO_DOLPHIN_CONF_OPTS += -DCMAKE_POLICY_VERSION_MINIMUM=3.5

ifeq ($(BR2_PACKAGE_VULKAN_HEADERS)$(BR2_PACKAGE_VULKAN_LOADER),yy)
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_VULKAN=ON
LIBRETRO_DOLPHIN_DEPENDENCIES += vulkan-headers vulkan-loader
else
LIBRETRO_DOLPHIN_CONF_OPTS += -DENABLE_VULKAN=OFF
endif

LIBRETRO_DOLPHIN_CONF_ENV += LDFLAGS="-Wl,--copy-dt-needed-entries"

# The GC and Wii paks exec start_dolphin. Those files live next to the
# unselected standalone recipe so there is one copy of the launcher.
define LIBRETRO_DOLPHIN_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/buildroot-build/dolphin_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/dolphin_libretro.so
	mkdir -p $(TARGET_DIR)/usr/share/dolphin-emu
	cp -a $(@D)/Data/Sys $(TARGET_DIR)/usr/share/dolphin-emu/
	$(INSTALL) -D -m 0755 $(LIBRETRO_DOLPHIN_PKGDIR)/../dolphin-emu/start_dolphin.sh \
		$(TARGET_DIR)/usr/bin/start_dolphin
	$(INSTALL) -D -m 0644 $(LIBRETRO_DOLPHIN_PKGDIR)/../dolphin-emu/dolphin-binds.sh \
		$(TARGET_DIR)/usr/share/zlyme/dolphin-binds.sh
endef

$(eval $(cmake-package))
