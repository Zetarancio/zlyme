################################################################################
#
# sdl3_mixer
#
# Adapted from the Buildroot submission and Batocera's sdl3_mixer recipe.
# release-3.2.6 is the newest stable tag that still accepts SDL 3.4.x.
# The recipe stays here until Buildroot carries an equivalent package.
#
################################################################################

SDL3_MIXER_VERSION = release-3.2.6
SDL3_MIXER_SITE = $(call github,libsdl-org,SDL_mixer,$(SDL3_MIXER_VERSION))
SDL3_MIXER_LICENSE = Zlib
SDL3_MIXER_LICENSE_FILES = LICENSE.txt
SDL3_MIXER_INSTALL_STAGING = YES
SDL3_MIXER_DEPENDENCIES = \
	sdl3 libogg flac libvorbis mpg123 opus opusfile

# Link the system decoders. Shared dlopen and the vendored copies would
# fetch or embed a second copy of libraries the image already has.
SDL3_MIXER_CONF_OPTS = \
	-DSDLMIXER_VENDORED=OFF \
	-DSDLMIXER_DEPS_SHARED=OFF \
	-DSDLMIXER_STRICT=ON \
	-DSDLMIXER_TESTS=OFF \
	-DSDLMIXER_EXAMPLES=OFF \
	-DSDLMIXER_INSTALL_MAN=OFF \
	-DSDLMIXER_FLAC=ON \
	-DSDLMIXER_FLAC_LIBFLAC=ON \
	-DSDLMIXER_FLAC_DRFLAC=OFF \
	-DSDLMIXER_MP3=ON \
	-DSDLMIXER_MP3_MPG123=ON \
	-DSDLMIXER_MP3_DRMP3=OFF \
	-DSDLMIXER_VORBIS_VORBISFILE=ON \
	-DSDLMIXER_VORBIS_STB=OFF \
	-DSDLMIXER_VORBIS_TREMOR=OFF \
	-DSDLMIXER_OPUS=ON \
	-DSDLMIXER_MIDI=ON \
	-DSDLMIXER_MIDI_TIMIDITY=OFF \
	-DSDLMIXER_MOD=OFF \
	-DSDLMIXER_GME=OFF \
	-DSDLMIXER_WAVPACK=OFF

ifeq ($(BR2_PACKAGE_FLUIDSYNTH),y)
SDL3_MIXER_DEPENDENCIES += fluidsynth
SDL3_MIXER_CONF_OPTS += -DSDLMIXER_MIDI_FLUIDSYNTH=ON
else
SDL3_MIXER_CONF_OPTS += -DSDLMIXER_MIDI_FLUIDSYNTH=OFF
endif

# Upstream installs its CMake find modules onto the target. Nothing on
# the image configures against them.
define SDL3_MIXER_DROP_TARGET_CMAKE
	rm -rf $(TARGET_DIR)/usr/lib/cmake/SDL3_mixer \
		$(TARGET_DIR)/usr/share/licenses/SDL3_mixer
endef
SDL3_MIXER_POST_INSTALL_TARGET_HOOKS += SDL3_MIXER_DROP_TARGET_CMAKE

$(eval $(cmake-package))
