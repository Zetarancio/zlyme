################################################################################
#
# zlyme-moonlight-ui
#
# Source-built SDL2/SDL2_ttf launcher UI for /usr/bin/moonlight
# (moonlight-embedded). Uses Zlyme neutral fonts and /storage/.config/moonlight
# without Apostrophe or NextUI dependencies.
#
################################################################################

ZLYME_MOONLIGHT_UI_VERSION = 1.0
ZLYME_MOONLIGHT_UI_SITE = $(ZLYME_MOONLIGHT_UI_PKGDIR)
ZLYME_MOONLIGHT_UI_SITE_METHOD = local
ZLYME_MOONLIGHT_UI_LICENSE = MIT
ZLYME_MOONLIGHT_UI_LICENSE_FILES = LICENSE
ZLYME_MOONLIGHT_UI_DEPENDENCIES = sdl2 sdl2_ttf

define ZLYME_MOONLIGHT_UI_BUILD_CMDS
	$(TARGET_MAKE_ENV) \
	PKG_CONFIG_SYSROOT_DIR="$(STAGING_DIR)" \
	PKG_CONFIG_LIBDIR="$(STAGING_DIR)/usr/lib/pkgconfig" \
	$(TARGET_CC) $(TARGET_CFLAGS) -std=gnu11 -Wall -Wextra -Werror \
		$$($(PKG_CONFIG_HOST_BINARY) --cflags sdl2 SDL2_ttf) \
		-o $(@D)/zlyme-moonlight-ui \
		$(@D)/zlyme-moonlight-ui.c \
		$(@D)/zlyme_moonlight_config.c \
		$(TARGET_LDFLAGS) \
		$$($(PKG_CONFIG_HOST_BINARY) --libs sdl2 SDL2_ttf)
	$(TARGET_STRIP) $(@D)/zlyme-moonlight-ui
endef

define ZLYME_MOONLIGHT_UI_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-moonlight-ui \
		$(TARGET_DIR)/usr/lib/zlyme/moonlight/zlyme-moonlight-ui
	$(INSTALL) -D -m 0644 $(@D)/LICENSE \
		$(TARGET_DIR)/usr/share/licenses/zlyme-moonlight-ui/LICENSE
endef

$(eval $(generic-package))
