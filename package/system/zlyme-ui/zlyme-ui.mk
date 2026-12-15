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
ZLYME_UI_LICENSE = MIT, Bitstream-Vera, OFL-1.1
ZLYME_UI_LICENSE_FILES = LICENSE theme/DejaVu-LICENSE theme/Atkinson-OFL.txt
ZLYME_UI_DEPENDENCIES = rmlui sdl3 sdl3_image freetype zlyme-systems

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
		-c -o $(@D)/prefs.o $(@D)/src/prefs.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src \
		-c -o $(@D)/probe-result.o $(@D)/src/probe_result.cpp
	$(TARGET_CXX) $(TARGET_CXXFLAGS) -Wall -Wextra -Werror -std=c++17 \
		-I$(@D)/src -I$(RMLUI_DIR)/Backends \
		-c -o $(@D)/shell-view.o $(@D)/src/shell_view.cpp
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
		$(@D)/shell-model.o $(@D)/shell-view.o $(@D)/os-status.o $(@D)/tool-parse.o \
		$(@D)/library.o $(@D)/launch-record.o $(@D)/prefs.o $(@D)/probe-result.o $(@D)/probe-notify.o \
		$(@D)/platform.o $(@D)/renderer.o $(@D)/backend.o \
		$(TARGET_LDFLAGS) -lrmlui -lSDL3_image -lSDL3 -lfreetype -pthread
endef

define ZLYME_UI_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-ui $(TARGET_DIR)/usr/bin/zlyme-ui
	$(INSTALL) -D -m 0644 $(@D)/theme/shell.rml $(TARGET_DIR)/usr/share/zlyme/ui/shell.rml
	$(INSTALL) -D -m 0644 $(@D)/theme/shell.rcss $(TARGET_DIR)/usr/share/zlyme/ui/shell.rcss
	$(INSTALL) -D -m 0644 $(@D)/theme/rail-games.png $(TARGET_DIR)/usr/share/zlyme/ui/rail-games.png
	$(INSTALL) -D -m 0644 $(@D)/theme/rail-tools.png $(TARGET_DIR)/usr/share/zlyme/ui/rail-tools.png
	$(INSTALL) -D -m 0644 $(@D)/theme/rail-settings.png $(TARGET_DIR)/usr/share/zlyme/ui/rail-settings.png
	$(INSTALL) -D -m 0644 $(@D)/theme/rail-quick.png $(TARGET_DIR)/usr/share/zlyme/ui/rail-quick.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-wifi.png $(TARGET_DIR)/usr/share/zlyme/ui/status-wifi.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-wifi-idle.png $(TARGET_DIR)/usr/share/zlyme/ui/status-wifi-idle.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-wifi-off.png $(TARGET_DIR)/usr/share/zlyme/ui/status-wifi-off.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-bt.png $(TARGET_DIR)/usr/share/zlyme/ui/status-bt.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-bt-idle.png $(TARGET_DIR)/usr/share/zlyme/ui/status-bt-idle.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-bt-off.png $(TARGET_DIR)/usr/share/zlyme/ui/status-bt-off.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-battery.png $(TARGET_DIR)/usr/share/zlyme/ui/status-battery.png
	$(INSTALL) -D -m 0644 $(@D)/theme/status-charging.png $(TARGET_DIR)/usr/share/zlyme/ui/status-charging.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-wifi.png $(TARGET_DIR)/usr/share/zlyme/ui/q-wifi.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-bt.png $(TARGET_DIR)/usr/share/zlyme/ui/q-bt.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-ssh.png $(TARGET_DIR)/usr/share/zlyme/ui/q-ssh.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-samba.png $(TARGET_DIR)/usr/share/zlyme/ui/q-samba.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-sync.png $(TARGET_DIR)/usr/share/zlyme/ui/q-sync.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-sleep.png $(TARGET_DIR)/usr/share/zlyme/ui/q-sleep.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-power.png $(TARGET_DIR)/usr/share/zlyme/ui/q-power.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-reboot.png $(TARGET_DIR)/usr/share/zlyme/ui/q-reboot.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-volume.png $(TARGET_DIR)/usr/share/zlyme/ui/q-volume.png
	$(INSTALL) -D -m 0644 $(@D)/theme/q-bright.png $(TARGET_DIR)/usr/share/zlyme/ui/q-bright.png
	$(INSTALL) -D -m 0644 $(@D)/theme/DejaVuSans.ttf $(TARGET_DIR)/usr/share/zlyme/ui/DejaVuSans.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/DejaVu-LICENSE $(TARGET_DIR)/usr/share/zlyme/ui/DejaVu-LICENSE
	$(INSTALL) -D -m 0644 $(@D)/theme/AtkinsonHyperlegible-Regular.ttf $(TARGET_DIR)/usr/share/zlyme/ui/AtkinsonHyperlegible-Regular.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/AtkinsonHyperlegible-Bold.ttf $(TARGET_DIR)/usr/share/zlyme/ui/AtkinsonHyperlegible-Bold.ttf
	$(INSTALL) -D -m 0644 $(@D)/theme/Atkinson-OFL.txt $(TARGET_DIR)/usr/share/zlyme/ui/Atkinson-OFL.txt
endef

$(eval $(generic-package))
