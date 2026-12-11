################################################################################
#
# ppsspp
################################################################################

# Official release archive includes the recursively checked-out submodules.
# Upstream tag v2.0 resolves to 30ac244e064748164c2ea4a135a597761aa1ab63.
PPSSPP_VERSION = v2.0
PPSSPP_SOURCE = ppsspp-$(patsubst v%,%,$(PPSSPP_VERSION)).tar.xz
PPSSPP_SITE = https://github.com/hrydgard/ppsspp/releases/download/$(PPSSPP_VERSION)
PPSSPP_LICENSE = GPL-2.0, LGPL-2.1-or-later (vendored FFmpeg)
PPSSPP_LICENSE_FILES = LICENSE.TXT ext/ffmpeg/COPYING.LGPLv2.1 ext/ffmpeg/LICENSE.md
# SDL3_ttf probes Fontconfig and FriBidi and links them when staging
# already has them. Name both so that link does not follow an unrelated
# package's build order.
PPSSPP_DEPENDENCIES = sdl3 sdl3_ttf freetype fontconfig libfribidi libzip zlib libpng
PPSSPP_SUPPORTS_IN_SOURCE_BUILD = NO

PPSSPP_CONF_OPTS += -DCMAKE_BUILD_TYPE=Release
PPSSPP_CONF_OPTS += -DCMAKE_POLICY_VERSION_MINIMUM=3.5
PPSSPP_CONF_OPTS += -DBUILD_SHARED_LIBS=OFF
PPSSPP_CONF_OPTS += -DUSE_SYSTEM_FFMPEG=OFF
PPSSPP_CONF_OPTS += -DUSE_FFMPEG=ON
PPSSPP_CONF_OPTS += -DUSING_FBDEV=ON
PPSSPP_CONF_OPTS += -DUSE_DISCORD=OFF
PPSSPP_CONF_OPTS += -DHEADLESS=OFF
PPSSPP_CONF_OPTS += -DATLAS_TOOL=OFF
PPSSPP_CONF_OPTS += -DUNITTEST=OFF
PPSSPP_CONF_OPTS += -DARM=ON
PPSSPP_CONF_OPTS += -DARM64=ON
PPSSPP_CONF_OPTS += -DUSING_GLES2=ON
# SDL KMSDRM already owns the EGL window and swap. PPSSPP's separate EGL
# path swaps a null FBDEV window surface and leaves the display blank.
PPSSPP_CONF_OPTS += -DUSING_EGL=OFF
ifeq ($(BR2_PACKAGE_VULKAN_HEADERS)$(BR2_PACKAGE_VULKAN_LOADER),yy)
PPSSPP_CONF_OPTS += -DVULKAN=ON
PPSSPP_DEPENDENCIES += vulkan-headers vulkan-loader
else
PPSSPP_CONF_OPTS += -DVULKAN=OFF
endif
PPSSPP_CONF_OPTS += -DUSING_X11_VULKAN=OFF
PPSSPP_CONF_OPTS += -DPPSSPP_NO_X11=ON
PPSSPP_CONF_OPTS += -DCMAKE_DISABLE_FIND_PACKAGE_X11=ON
# Mali's ICD has VK_KHR_display and no Wayland surface. ROCKNIX
# standalone PPSSPP uses the same display extension: the SDL window
# is KMSDRM, and Vulkan presents with vkCreateDisplayPlaneSurfaceKHR.
# Weston cannot provide that surface.
PPSSPP_CONF_OPTS += -DUSE_WAYLAND_WSI=OFF
PPSSPP_CONF_OPTS += -DUSE_VULKAN_DISPLAY_KHR=ON
# SDL3 and SDL3_ttf export CMake targets in staging. Do not retain the
# old SDL2_ttf workaround. Use the existing system FreeType.
PPSSPP_CONF_OPTS += -DUSE_SYSTEM_FREETYPE=ON

PPSSPP_CONF_OPTS += -DCMAKE_C_FLAGS="$(TARGET_CFLAGS) -DEGL_NO_X11=1"
PPSSPP_CONF_OPTS += -DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -DEGL_NO_X11=1"

define PPSSPP_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/buildroot-build/PPSSPPSDL $(TARGET_DIR)/usr/bin/PPSSPPSDL
	if [ -d $(@D)/assets ]; then \
		mkdir -p $(TARGET_DIR)/usr/share/ppsspp; \
		cp -a $(@D)/assets $(TARGET_DIR)/usr/share/ppsspp/; \
	fi
endef

$(eval $(cmake-package))
