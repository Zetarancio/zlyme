################################################################################
#
# libretro-armsx2
#
# ARMSX2 3.0.2, commit bcfb7fdd. The libretro core is the PS2 backend.
# Qt, the SDL frontend, tests, X11, and Wayland stay off. Vulkan stays
# off for this build: Shaderc is not packaged, and the product GLES
# path is Panfrost or Mali. Host Clang 22 cross-compiles against the
# Buildroot sysroot and the GCC 15 runtime. LTO stays off until a
# package-specific link is known to work. 3.0.2 already sets the ARM64
# page size and cache-line padding, so the ROCKNIX 2.9.5 detection
# patch is not imported.
#
################################################################################

LIBRETRO_ARMSX2_VERSION = bcfb7fdd66f31248555e01a447b8b63795b059b2
LIBRETRO_ARMSX2_SITE = $(call github,ARMSX2,ARMSX2,$(LIBRETRO_ARMSX2_VERSION))
LIBRETRO_ARMSX2_LICENSE = GPL-3.0-or-later, Apache-2.0, OFL-1.1
LIBRETRO_ARMSX2_LICENSE_FILES = \
	COPYING.GPLv3 \
	bin/resources/fonts/Roboto-Regular-copyright \
	bin/resources/fonts/Twemoji.Mozilla-license \
	bin/resources/fonts/promptfont-license \
	bin/resources/fonts/Font-Awesome-OFL-1.1.txt
LIBRETRO_ARMSX2_SUPPORTS_IN_SOURCE_BUILD = NO

LIBRETRO_ARMSX2_DEPENDENCIES = host-clang \
	sdl3 libpng jpeg zlib zstd lz4 webp freetype fontconfig \
	plutovg plutosvg libcurl libpcap dbus eudev retroarch

# Buildroot turns shared libraries on. The core has to be one object:
# the internal pieces are archives, and the system libraries stay dynamic.
LIBRETRO_ARMSX2_CONF_OPTS = -DBUILD_SHARED_LIBS=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_POSITION_INDEPENDENT_CODE=ON
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_BUILD_TYPE=Release
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DLTO_PCSX2_CORE=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_QT_UI=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_SDL_FRONTEND=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_LIBRETRO=ON
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_GSRUNNER=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_VURUNNER=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_TESTS=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_RECOMPILER_TEST_HOOKS=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DENABLE_SETCAP=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DUSE_BACKTRACE=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DX11_API=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DWAYLAND_API=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DUSE_VULKAN=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DUSE_OPENGL=ON
LIBRETRO_ARMSX2_CONF_OPTS += -DUSE_GLES=ON
# The core otherwise downloads an unpinned patches.zip during configure.
LIBRETRO_ARMSX2_CONF_OPTS += -DARMSX2_EMBED_PATCHES=OFF
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON
# The Buildroot toolchain file names the system "Buildroot" and selects
# GCC unless the compiler is already defined. This package is the only
# Clang consumer. The linker stays the target GNU ld.
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_SYSTEM_NAME=Linux
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_C_COMPILER=$(HOST_DIR)/bin/clang
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_CXX_COMPILER=$(HOST_DIR)/bin/clang++
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_C_COMPILER_TARGET=aarch64-buildroot-linux-gnu
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_CXX_COMPILER_TARGET=aarch64-buildroot-linux-gnu
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_AR=$(HOST_DIR)/bin/llvm-ar
LIBRETRO_ARMSX2_CONF_OPTS += -DCMAKE_RANLIB=$(HOST_DIR)/bin/llvm-ranlib
# Clang's shared link line does not pull the GCC C++ runtime on its own.
# --no-undefined fails the link if a required symbol is still missing.
LIBRETRO_ARMSX2_CONF_OPTS += \
	-DCMAKE_SHARED_LINKER_FLAGS="-Wl,--no-undefined -lstdc++ -lgcc_s -lm"

# fa-solid-900.ttf identifies itself as Font Awesome 7 Free Solid 7.2.0.
# The OFL text is Font Awesome's 7.2.0 LICENSE.txt. The TTF is the copy
# shipped in the ARMSX2 tree, not a second download of the font.
define LIBRETRO_ARMSX2_ADD_FONT_LICENSE
	$(INSTALL) -D -m 0644 $(LIBRETRO_ARMSX2_PKGDIR)/Font-Awesome-OFL-1.1.txt \
		$(@D)/bin/resources/fonts/Font-Awesome-OFL-1.1.txt
endef
LIBRETRO_ARMSX2_POST_PATCH_HOOKS += LIBRETRO_ARMSX2_ADD_FONT_LICENSE

define LIBRETRO_ARMSX2_INSTALL_TARGET_CMDS
	so=$$(find $(@D)/buildroot-build -name armsx2_libretro.so -type f); \
	test -n "$$so"; \
	$(INSTALL) -D -m 0755 $$so \
		$(TARGET_DIR)/usr/lib/libretro/armsx2_libretro.so
	rm -rf $(TARGET_DIR)/usr/share/armsx2
	mkdir -p $(TARGET_DIR)/usr/share/armsx2/resources
	cp -a $(@D)/bin/resources/. $(TARGET_DIR)/usr/share/armsx2/resources/
	$(INSTALL) -D -m 0644 $(@D)/bin/resources-overlay/armsx2_overrides.yaml \
		$(TARGET_DIR)/usr/share/armsx2/resources/armsx2_overrides.yaml
	$(INSTALL) -D -m 0644 $(LIBRETRO_ARMSX2_PKGDIR)/Font-Awesome-OFL-1.1.txt \
		$(TARGET_DIR)/usr/share/armsx2/resources/fonts/Font-Awesome-OFL-1.1.txt
	$(INSTALL) -D -m 0755 $(LIBRETRO_ARMSX2_PKGDIR)/start_armsx2.sh \
		$(TARGET_DIR)/usr/bin/start_armsx2
endef

$(eval $(cmake-package))
