################################################################################
#
# amiberry
#
################################################################################

AMIBERRY_VERSION = v8.5.0
AMIBERRY_SITE = $(call github,BlitterStudio,amiberry,$(AMIBERRY_VERSION))
AMIBERRY_LICENSE = GPL-3.0, MIT (imgui), MIT (ImGuiFileDialog), LGPL-2.1+ (mt32emu), ISC (lhasa), MPL-2.0 or GPL-2.0+ (floppybridge), KryoFlux non-commercial (capsimage, not a GPL license)
AMIBERRY_LICENSE_FILES = \
	LICENSE \
	external/imgui/LICENSE.txt \
	external/ImGuiFileDialog/LICENSE \
	external/mt32emu/COPYING.txt \
	external/mt32emu/COPYING.LESSER.txt \
	external/lhasa/COPYING.md \
	external/floppybridge/src/FloppyBridge.h \
	external/capsimage/LICENCE.txt
AMIBERRY_SUPPORTS_IN_SOURCE_BUILD = NO

AMIBERRY_DEPENDENCIES = \
	sdl3 sdl3_image mpg123 libpcap libcurl json-for-modern-cpp libmpeg2 \
	flac libpng libserialport zlib zstd enet libportmidi

# The Flip has KMSDRM and GLES, and no desktop GL. Vulkan stays off.
# FFmpeg, WebP, genlock, and GPIO are not part of this image's Amiga path.
# SDL3 is already installed, so the upstream bundle must not add another copy.
AMIBERRY_CONF_OPTS += -DCMAKE_BUILD_TYPE=Release
AMIBERRY_CONF_OPTS += -DWITH_LTO=OFF
AMIBERRY_CONF_OPTS += -DUSE_OPENGL=OFF
AMIBERRY_CONF_OPTS += -DUSE_VULKAN=OFF
AMIBERRY_CONF_OPTS += -DUSE_FFMPEG=OFF
AMIBERRY_CONF_OPTS += -DUSE_WEBP=OFF
AMIBERRY_CONF_OPTS += -DUSE_VIDEOGRAB=OFF
AMIBERRY_CONF_OPTS += -DUSE_GPIOD=OFF
AMIBERRY_CONF_OPTS += -DBUNDLE_SDL=OFF

define AMIBERRY_INSTALL_TARGET_CMDS
	$(INSTALL) -D $(@D)/buildroot-build/amiberry $(TARGET_DIR)/usr/bin/amiberry
	# Replace these trees. v7 left WHDLoad, JST, and skick RTBs here, and
	# v8.5.0 does not ship them. A merge would keep those files in the image.
	rm -rf $(TARGET_DIR)/usr/share/amiberry/whdboot
	rm -rf $(TARGET_DIR)/usr/share/amiberry/data
	rm -rf $(TARGET_DIR)/usr/share/amiberry/controllers
	rm -rf $(TARGET_DIR)/usr/share/amiberry/roms
	rm -rf $(TARGET_DIR)/usr/lib/amiberry
	mkdir -p $(TARGET_DIR)/usr/share/amiberry/roms $(TARGET_DIR)/usr/lib/amiberry
	cp -a $(@D)/buildroot-build/whdboot $(TARGET_DIR)/usr/share/amiberry/
	cp -a $(@D)/buildroot-build/data $(TARGET_DIR)/usr/share/amiberry/
	cp -a $(@D)/buildroot-build/controllers $(TARGET_DIR)/usr/share/amiberry/
	cp -a $(@D)/buildroot-build/roms/aros-ext.bin \
		$(TARGET_DIR)/usr/share/amiberry/roms/
	cp -a $(@D)/buildroot-build/roms/aros-rom.bin \
		$(TARGET_DIR)/usr/share/amiberry/roms/
	caps=$$(find $(@D)/buildroot-build -name libcapsimage.so -print -quit); \
	bridge=$$(find $(@D)/buildroot-build -name libfloppybridge.so -print -quit); \
	test -n "$$caps"; \
	test -n "$$bridge"; \
	$(INSTALL) -D "$$caps" $(TARGET_DIR)/usr/lib/amiberry/libcapsimage.so; \
	$(INSTALL) -D "$$bridge" $(TARGET_DIR)/usr/lib/amiberry/libfloppybridge.so; \
	$(INSTALL) -D $(@D)/external/capsimage/LICENCE.txt \
		$(TARGET_DIR)/usr/lib/amiberry/LICENCE.txt
endef

$(eval $(cmake-package))
