################################################################################
#
# music-player
#
# nborodikhin/nextui-music-player v1.17.0
# commit a77cdf69cd19e3313dc2b906e19b5be34715375a
# Built with the Zlyme toolchain and package/system/music-player/zlyme_shim
# (SDL2 video/input + neutral zlyme-audio/zlyme-brightness/zlyme-wifi
# commands). Audio is SDL. The pak launcher disables the in-app updater
# and does not write cpufreq. No NextUI SDK or libmsettings dependency.
#
################################################################################

MUSIC_PLAYER_VERSION = 1.17.0
MUSIC_PLAYER_SITE = https://github.com/nborodikhin/nextui-music-player/archive/refs/tags
MUSIC_PLAYER_SOURCE = v$(MUSIC_PLAYER_VERSION).tar.gz
MUSIC_PLAYER_LICENSE = MIT
MUSIC_PLAYER_LICENSE_FILES = LICENSE
MUSIC_PLAYER_DEPENDENCIES = sdl2 sdl2_image sdl2_ttf fdk-aac libzip \
	libsamplerate opus alsa-lib

define MUSIC_PLAYER_BUILD_CMDS
	$(TARGET_MAKE_ENV) \
	PKG_CONFIG_SYSROOT_DIR="$(STAGING_DIR)" \
	PKG_CONFIG_LIBDIR="$(STAGING_DIR)/usr/lib/pkgconfig" \
	$(MAKE) -C $(@D)/src -f $(MUSIC_PLAYER_PKGDIR)/Makefile.zlyme \
		PLATFORM=my355 KIND=release \
		ZLYME_SHIM="$(MUSIC_PLAYER_PKGDIR)/zlyme_shim" \
		CROSS_COMPILE="$(TARGET_CROSS)" \
		CC="$(TARGET_CC)" \
		AR="$(TARGET_AR)" \
		PREFIX="$(STAGING_DIR)/usr"
	# The staging module is SDL2_image.pc. A failed pkg-config query must
	# stop the helper link instead of dropping SDL, samplerate and Opus.
	$(TARGET_MAKE_ENV) \
	PKG_CONFIG_SYSROOT_DIR="$(STAGING_DIR)" \
	PKG_CONFIG_LIBDIR="$(STAGING_DIR)/usr/lib/pkgconfig" \
	$(PKG_CONFIG_HOST_BINARY) --exists sdl2 SDL2_image samplerate opus
	$(TARGET_MAKE_ENV) \
	PKG_CONFIG_SYSROOT_DIR="$(STAGING_DIR)" \
	PKG_CONFIG_LIBDIR="$(STAGING_DIR)/usr/lib/pkgconfig" \
	$(TARGET_CC) $(TARGET_CFLAGS) -std=gnu99 -O2 \
		-I$(@D)/src -I$(@D)/src/audio -I$(@D)/src/include \
		-I$(@D)/src/include/libogg/include -I$(@D)/src/include/libopus/include \
		-I$(@D)/src/include/opusfile/include \
		-I$(MUSIC_PLAYER_PKGDIR)/zlyme_shim \
		-o $(@D)/bin/my355/zlyme-music \
		$(MUSIC_PLAYER_PKGDIR)/zlyme_music.c \
		$(MUSIC_PLAYER_PKGDIR)/zlyme_music_stubs.c \
		$(@D)/src/player.c $(@D)/src/playlist.c $(@D)/src/settings.c \
		$(@D)/src/include/libogg/src/bitwise.c $(@D)/src/include/libogg/src/framing.c \
		$(@D)/src/include/opusfile/src/info.c $(@D)/src/include/opusfile/src/internal.c \
		$(@D)/src/include/opusfile/src/opusfile.c $(@D)/src/include/opusfile/src/stream.c \
		$(TARGET_LDFLAGS) \
		$$($(PKG_CONFIG_HOST_BINARY) --libs sdl2 SDL2_image samplerate opus) \
		-lfdk-aac -lm -lpthread
endef

define MUSIC_PLAYER_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/bin/my355/musicplayer.elf \
		$(TARGET_DIR)/usr/lib/zlyme/music-player/musicplayer.elf
	$(INSTALL) -D -m 0755 $(@D)/bin/my355/zlyme-music \
		$(TARGET_DIR)/usr/lib/zlyme/music-player/zlyme-music
	$(INSTALL) -D -m 0644 $(@D)/LICENSE \
		$(TARGET_DIR)/usr/share/licenses/music-player/LICENSE
endef

$(eval $(generic-package))
