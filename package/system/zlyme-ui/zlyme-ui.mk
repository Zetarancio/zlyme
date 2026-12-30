################################################################################
#
# zlyme-ui
#
# Opt-in tracer and native shell. The product defconfig selects the
# package. The minimal image does not. No init script launches it, so
# NextUI keeps the display. --shell is the development frontend.
# ZLYME_UI_HOST_TEST is defined only by scripts/tests/test_zlyme_ui_host.sh.
# This recipe does not define it, so the script interpreter is not built.
#
################################################################################

ZLYME_UI_VERSION = local
ZLYME_UI_SITE = $(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-ui
ZLYME_UI_SITE_METHOD = local
# Original frontend code is MIT. DejaVu Sans keeps its Bitstream Vera
# notice. Atkinson Hyperlegible is SIL OFL 1.1 (theme/ATKINSON-PROVENANCE).
# The calibration capture follows Joe's Calibrage, MIT (src/joystick-cal).
# Tabler Icons v3.59.0 are MIT (theme/icons/tabler/LICENSE).
ZLYME_UI_LICENSE = MIT, Bitstream-Vera, OFL-1.1
ZLYME_UI_LICENSE_FILES = LICENSE theme/DejaVu-LICENSE theme/Atkinson-OFL.txt theme/icons/tabler/LICENSE theme/TOKYO-NIGHT-LICENSE src/joystick-cal/LICENSE
ZLYME_UI_DEPENDENCIES = rmlui sdl3 sdl3_image freetype libglib2 host-pkgconf zlyme-systems
ZLYME_UI_MODULES = shell_art shell_games shell_settings settings_panel present \
	shell_tools usb_panel tool_menu theme_ids theme_loader shell_appearance \
	shell_appearance_apply appearance_panel \
	collection_store overlays_panel controller_panel \
	shell_prefs idle_blank

define ZLYME_UI_BUILD_CMDS
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src -I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/screenshot.o $(@D)/src/screenshot_path.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/shell-model.o $(@D)/src/shell_model.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/os-status.o $(@D)/src/os_status.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/tool-parse.o $(@D)/src/tool_parse.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/probe-notify.o $(@D)/src/probe_notify.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/library.o $(@D)/src/library.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/launch-record.o $(@D)/src/launch_record.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/text-store.o $(@D)/src/text_store.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/prefs.o $(@D)/src/prefs.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/recents.o $(@D)/src/recents.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/probe-result.o $(@D)/src/probe_result.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/frontend-ready.o $(@D)/src/frontend_ready.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/session-error.o $(@D)/src/session_error.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src -I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/shell-view.o $(@D)/src/shell_view.cpp
	set -e; for module in $(ZLYME_UI_MODULES); do \
		$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
			-DZLYME_UI_HAS_SDL_IMAGE \
			-I$(@D)/src $$($(PKG_CONFIG_HOST_BINARY) --cflags glib-2.0) \
			-c -o $(@D)/$$module.o $(@D)/src/$$module.cpp; \
	done
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=gnu11 \
		-c -o $(@D)/cal-logic.o $(@D)/src/joystick-cal/cal_logic.c
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src -I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/tracer.o $(@D)/src/tracer.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -std=c++17 \
		-DRMLUI_SDL_VERSION_MAJOR=3 \
		-I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/platform.o $(RMLUI_DIR)/Backends/RmlUi_Platform_SDL.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -std=c++17 \
		-DRMLUI_SDL_VERSION_MAJOR=3 \
		-I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/renderer.o $(RMLUI_DIR)/Backends/RmlUi_Renderer_SDL.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -std=c++17 \
		-DRMLUI_SDL_VERSION_MAJOR=3 \
		-I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/backend.o $(RMLUI_DIR)/Backends/RmlUi_Backend_SDL_SDLrenderer.cpp
	$(TARGET_CXX) -o $(@D)/zlyme-ui $(@D)/tracer.o $(@D)/screenshot.o \
		$(@D)/shell-model.o $(@D)/shell-view.o $(@D)/session-error.o $(@D)/os-status.o $(@D)/tool-parse.o \
		$(@D)/library.o $(@D)/launch-record.o $(@D)/text-store.o $(@D)/prefs.o $(@D)/recents.o \
		$(@D)/probe-result.o $(@D)/probe-notify.o $(@D)/frontend-ready.o $(@D)/cal-logic.o \
		$(@D)/platform.o $(@D)/renderer.o $(@D)/backend.o \
		$(addprefix $(@D)/,$(addsuffix .o,$(ZLYME_UI_MODULES))) \
		$(TARGET_LDFLAGS) -lrmlui -lSDL3_image -lSDL3 -lfreetype -lglib-2.0 -pthread
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src -o $(@D)/zlyme-config-check \
		$(@D)/src/config_check.cpp $(@D)/src/shell_prefs.cpp $(@D)/src/prefs.cpp \
		$(@D)/src/recents.cpp $(@D)/src/text_store.cpp $(@D)/src/shell_appearance.cpp \
		$(@D)/src/theme_ids.cpp $(TARGET_LDFLAGS)
endef

ZLYME_UI_THEME_MASKS = \
	rail-games.png rail-tools.png rail-settings.png rail-quick.png \
	status-wifi.png status-wifi-idle.png status-wifi-off.png \
	status-bt.png status-bt-idle.png status-bt-off.png \
	status-battery.png status-charging.png \
	q-wifi.png q-bt.png q-ssh.png q-samba.png q-sync.png \
	q-sleep.png q-power.png q-reboot.png q-volume.png q-bright.png

define ZLYME_UI_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-ui $(TARGET_DIR)/usr/bin/zlyme-ui
	$(INSTALL) -D -m 0755 $(@D)/zlyme-config-check $(TARGET_DIR)/usr/sbin/zlyme-config-check
	$(INSTALL) -D -m 0644 $(@D)/theme/shell.rml $(TARGET_DIR)/usr/share/zlyme/ui/shell.rml
	$(INSTALL) -D -m 0644 $(@D)/theme/shell.rcss $(TARGET_DIR)/usr/share/zlyme/ui/shell.rcss
	$(INSTALL) -D -m 0644 $(@D)/theme/theme.manifest $(TARGET_DIR)/usr/share/zlyme/ui/theme.manifest
	$(INSTALL) -D -m 0644 $(@D)/theme/tokens.rcss $(TARGET_DIR)/usr/share/zlyme/ui/tokens.rcss
	$(INSTALL) -D -m 0755 $(@D)/usb-transfer-launch.sh $(TARGET_DIR)/usr/lib/zlyme/usb-transfer-launch
	set -eu; \
	for mask in $(ZLYME_UI_THEME_MASKS); do \
		$(INSTALL) -D -m 0644 $(@D)/theme/$$mask $(TARGET_DIR)/usr/share/zlyme/ui/$$mask; \
	done
	$(INSTALL) -D -m 0644 $(@D)/theme/DejaVuSans.ttf $(TARGET_DIR)/usr/share/zlyme/ui/DejaVuSans.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/DejaVuSans-Bold.ttf $(TARGET_DIR)/usr/share/zlyme/ui/DejaVuSans-Bold.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/DejaVu-LICENSE $(TARGET_DIR)/usr/share/zlyme/ui/DejaVu-LICENSE
	$(INSTALL) -D -m 0644 $(@D)/theme/AtkinsonHyperlegible-Regular.ttf $(TARGET_DIR)/usr/share/zlyme/ui/AtkinsonHyperlegible-Regular.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/AtkinsonHyperlegible-Bold.ttf $(TARGET_DIR)/usr/share/zlyme/ui/AtkinsonHyperlegible-Bold.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/Atkinson-OFL.txt $(TARGET_DIR)/usr/share/zlyme/ui/Atkinson-OFL.txt
	$(INSTALL) -D -m 0644 $(@D)/theme/icons/tabler/LICENSE $(TARGET_DIR)/usr/share/zlyme/ui/Tabler-LICENSE
	$(INSTALL) -D -m 0644 $(@D)/src/joystick-cal/LICENSE $(TARGET_DIR)/usr/share/zlyme/ui/Joystick-calibration-LICENSE
	$(INSTALL) -D -m 0644 $(@D)/theme/TOKYO-NIGHT-LICENSE $(TARGET_DIR)/usr/share/zlyme/ui/TOKYO-NIGHT-LICENSE
endef

$(eval $(generic-package))
