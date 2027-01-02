################################################################################
#
# rmlui
#
# Pinned commit. Samples and Lua stay off. The SDL backend is compiled by
# zlyme-ui from this source tree; it is not a desktop FetchContent.
#
################################################################################

RMLUI_VERSION = ba95ffe8bfb6370efb2cdcca927eaad4710c5413
RMLUI_SITE = $(call github,mikke89,RmlUi,$(RMLUI_VERSION))
RMLUI_LICENSE = MIT
RMLUI_LICENSE_FILES = LICENSE.txt
RMLUI_INSTALL_STAGING = YES
RMLUI_DEPENDENCIES = freetype
RMLUI_CONF_OPTS = \
	-DBUILD_SHARED_LIBS=ON \
	-DRMLUI_SAMPLES=OFF \
	-DRMLUI_LUA_BINDINGS=OFF \
	-DRMLUI_LOTTIE_PLUGIN=OFF \
	-DRMLUI_SVG_PLUGIN=OFF \
	-DRMLUI_TRACY_PROFILING=OFF \
	-DRMLUI_PRECOMPILED_HEADERS=OFF \
	-DRMLUI_COMPILER_OPTIONS=OFF \
	-DRMLUI_FONT_ENGINE=freetype

$(eval $(cmake-package))
