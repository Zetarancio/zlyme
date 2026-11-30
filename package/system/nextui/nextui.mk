################################################################################
#
# nextui
#
# Zetarancio/NextUI at an exact commit. Branch zlyme is workflow only.
# Image cores are /usr/lib/libretro. zlyme-core-sync copies them into
# the writable core directory. Emu paks exec RetroArch (ra-run).
#
# NextUI: https://github.com/Zetarancio/NextUI
# Upstream LoveRetro/NextUI pin is the fetched UPSTREAM file.
# Originally MinUI by Shaun Inman: https://github.com/shauninman/MinUI
# License: PolyForm Noncommercial 1.0.0
################################################################################

# Settings -> System -> Advanced -> Recovery is in this pin.
# Preloader status is a fixed page of zlyme-preloader status-machine.
# A failed or empty status still opens that page.
# Arm runs prepare-recovery, then arm-recovery. Disarm runs disarm-recovery.
# Restore stays the separate stock-preloader action.
# Reset PortMaster is on the Game page. It calls zlyme-reset portmaster and keeps installed ports.
# A verified Recovery write offers shut down or a normal restart through /tmp/poweroff and /tmp/reboot.
# That write is one-shot until Settings is opened again.
# PAK launches are a ZLYME1 file: launch.sh and an optional ROM.
# A rejected launch removes a leftover /tmp/next and stays in the menu.
NEXTUI_VERSION = 3aff9c42777bf69ff476601b7011b05f753ba8cd
NEXTUI_SITE = https://github.com/Zetarancio/NextUI.git
NEXTUI_SITE_METHOD = git
NEXTUI_LICENSE = LicenseRef-PolyForm-Noncommercial-1.0.0
NEXTUI_LICENSE_FILES = LICENSE NOTICE
NEXTUI_INSTALL_STAGING = YES
NEXTUI_DEPENDENCIES = sdl2 sdl2_image sdl2_ttf libpng freetype zlib libsamplerate openssl libdrm libcurl libglib2 zlyme-artbook zlyme-hdmi

# Workspace directory from the selected device (Config.in). my355 today.
NEXTUI_PLATFORM = $(call qstrip,$(BR2_PACKAGE_NEXTUI_PLATFORM))
ifeq ($(NEXTUI_PLATFORM),)
$(error BR2_PACKAGE_NEXTUI_PLATFORM is empty; select a Zlyme target device)
endif

NEXTUI_CFLAGS = $(TARGET_CFLAGS) -std=gnu99 \
	-DPLATFORM=\"$(NEXTUI_PLATFORM)\" -DUSE_SDL2 -DUSE_GLES \
	-DGL_GLEXT_PROTOTYPES -DEGL_NO_X11=1 \
	-I$(STAGING_DIR)/usr/include/libdrm \
	-I$(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-hdmi
NEXTUI_CXXFLAGS = $(TARGET_CXXFLAGS) -std=c++17 \
	-DPLATFORM=\"$(NEXTUI_PLATFORM)\" -DUSE_SDL2 -DUSE_GLES \
	-DGL_GLEXT_PROTOTYPES -DEGL_NO_X11=1 \
	-I$(@D)/workspace/all/settings \
	-I$(STAGING_DIR)/usr/include/libdrm
NEXTUI_INCLUDES = \
	-I$(@D)/workspace/all/common \
	-I$(@D)/workspace/$(NEXTUI_PLATFORM)/platform \
	-I$(@D)/workspace/$(NEXTUI_PLATFORM)/libmsettings
NEXTUI_LIBS = -L$(@D) -lmsettings -lsamplerate \
	-lSDL2 -lSDL2_image -lSDL2_ttf -lGLESv2 -lEGL \
	-ldl -lpthread -lm -lz -lrt -ldrm

define NEXTUI_BUILD_CMDS
	printf '%s\n' $(NEXTUI_VERSION) > $(@D)/workspace/hash.txt
	$(TARGET_CC) $(NEXTUI_CFLAGS) -fPIC -shared \
		-o $(@D)/libmsettings.so \
		$(@D)/workspace/$(NEXTUI_PLATFORM)/libmsettings/msettings.c \
		$(TARGET_LDFLAGS) -lrt -ldrm
	$(TARGET_CC) $(NEXTUI_CFLAGS) $(NEXTUI_INCLUDES) \
		-o $(@D)/zlyme-bcsh \
		$(NEXTUI_PKGDIR)/zlyme/zlyme-bcsh.c \
		-L$(@D) -lmsettings $(TARGET_LDFLAGS) -lrt -ldrm
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=gnu99 \
		-I$(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-input \
		-o $(@D)/zlyme-pak-hotkey \
		$(NEXTUI_PKGDIR)/zlyme/zlyme-pak-hotkey.c
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=gnu99 \
		-o $(@D)/zlyme-pak-spawn \
		$(NEXTUI_PKGDIR)/zlyme/zlyme-pak-spawn.c
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra \
		-I$(NEXTUI_PKGDIR)/zlyme/gamepad-ff \
		-o $(@D)/zlyme-gamepad-ff \
		$(NEXTUI_PKGDIR)/zlyme/gamepad-ff/zlyme-gamepad-ff.c \
		$(NEXTUI_PKGDIR)/zlyme/gamepad-ff/ff_gain.c
	$(foreach src,scaler utils config api palette,\
		$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
			-o $(@D)/$(src).o $(@D)/workspace/all/common/$(src).c$(sep))
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-o $(@D)/platform.o \
		$(@D)/workspace/$(NEXTUI_PLATFORM)/platform/platform.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-o $(@D)/hdmi_mode.o \
		$(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-hdmi/hdmi_mode.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-o $(@D)/hdmi_apply.o \
		$(@D)/workspace/$(NEXTUI_PLATFORM)/platform/hdmi_apply.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-I$(@D)/workspace/all/nextui \
		-o $(@D)/launch_queue.o $(@D)/workspace/all/nextui/launch_queue.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-I$(@D)/workspace/all/nextui \
		-o $(@D)/zlyme_thumbpath.o $(@D)/workspace/all/nextui/zlyme_thumbpath.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-I$(@D)/workspace/all/nextui \
		-o $(@D)/list_width.o $(@D)/workspace/all/nextui/list_width.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-I$(@D)/workspace/all/nextui \
		-o $(@D)/zlyme_artbook.o $(@D)/workspace/all/nextui/zlyme_artbook.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-I$(@D)/workspace/all/nextui \
		-I$(NEXTUI_PKGDIR)/zlyme \
		-o $(@D)/nextui.o $(@D)/workspace/all/nextui/nextui.c
	$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
		-I$(NEXTUI_PKGDIR)/zlyme \
		-o $(@D)/zlyme_prefs.o $(NEXTUI_PKGDIR)/zlyme/zlyme_prefs.c
	$(TARGET_CC) $(TARGET_CFLAGS) -o $(@D)/nextui.elf \
		$(@D)/nextui.o $(@D)/zlyme_thumbpath.o $(@D)/list_width.o $(@D)/zlyme_artbook.o $(@D)/launch_queue.o $(@D)/scaler.o $(@D)/utils.o $(@D)/config.o \
		$(@D)/api.o $(@D)/palette.o $(@D)/platform.o $(@D)/hdmi_mode.o $(@D)/hdmi_apply.o $(@D)/zlyme_prefs.o \
		$(TARGET_LDFLAGS) $(NEXTUI_LIBS)
	$(foreach src,http ra_auth ra_offline ra_sync ra_event_queue,\
		$(TARGET_CC) $(NEXTUI_CFLAGS) -c $(NEXTUI_INCLUDES) \
			-o $(@D)/$(src).o $(@D)/workspace/all/common/$(src).c$(sep))
	$(TARGET_CXX) $(NEXTUI_CXXFLAGS) $(NEXTUI_INCLUDES) \
		-DHAS_BTAGENT -pthread \
		-I$(STAGING_DIR)/usr/include/glib-2.0 \
		-I$(STAGING_DIR)/usr/lib/glib-2.0/include \
		-I$(NEXTUI_PKGDIR)/zlyme/joystick-cal \
		-I$(NEXTUI_PKGDIR)/zlyme/gamepad-ff \
		-o $(@D)/settings.elf \
		$(@D)/workspace/all/settings/settings.cpp \
		$(@D)/workspace/all/settings/menu.cpp \
		$(@D)/workspace/all/settings/colorpickermenu.cpp \
		$(@D)/workspace/all/settings/palettemenu.cpp \
		$(@D)/workspace/all/settings/fnbuttonmenu.cpp \
		$(@D)/workspace/all/settings/wifimenu.cpp \
		$(@D)/workspace/all/settings/btmenu.cpp \
		$(@D)/workspace/all/settings/btagent.cpp \
		$(@D)/workspace/all/settings/keyboardprompt.cpp \
		$(@D)/workspace/all/settings/zlymemenu.cpp \
		$(@D)/workspace/all/settings/aboutcreds.cpp \
		$(@D)/workspace/all/settings/sambasettings.cpp \
		$(@D)/workspace/all/settings/zlymeupdate.cpp \
		$(@D)/workspace/all/settings/zlymejoystick.cpp \
		$(NEXTUI_PKGDIR)/zlyme/joystick-cal/cal_logic.c \
		$(NEXTUI_PKGDIR)/zlyme/gamepad-ff/ff_gain.c \
		$(@D)/utils.o $(@D)/api.o $(@D)/config.o $(@D)/scaler.o \
		$(@D)/palette.o $(@D)/http.o $(@D)/ra_auth.o $(@D)/ra_offline.o \
		$(@D)/ra_sync.o $(@D)/ra_event_queue.o $(@D)/platform.o $(@D)/hdmi_mode.o $(@D)/hdmi_apply.o \
		$(TARGET_LDFLAGS) $(NEXTUI_LIBS) -lcurl -lcrypto -lstdc++ \
		-lgio-2.0 -lgobject-2.0 -lglib-2.0
	$(TARGET_CC) $(TARGET_CFLAGS) -o $(@D)/show.elf \
		$(NEXTUI_PKGDIR)/zlyme/show.c \
		$(TARGET_LDFLAGS) -lSDL2 -lSDL2_ttf
	$(TARGET_CC) $(NEXTUI_CFLAGS) $(NEXTUI_INCLUDES) \
		-o $(@D)/nextval.elf \
		$(NEXTUI_PKGDIR)/zlyme/nextval.c \
		$(@D)/config.o $(@D)/palette.o $(@D)/utils.o \
		$(TARGET_LDFLAGS) -lm
endef

define NEXTUI_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/nextui.elf $(TARGET_DIR)/usr/bin/nextui.elf
	$(INSTALL) -D -m 0755 $(@D)/settings.elf $(TARGET_DIR)/usr/bin/settings.elf
	$(INSTALL) -D -m 0755 $(@D)/show.elf $(TARGET_DIR)/usr/bin/show.elf
	$(INSTALL) -D -m 0755 $(@D)/nextval.elf $(TARGET_DIR)/usr/bin/nextval.elf
	$(INSTALL) -D -m 0755 $(@D)/libmsettings.so $(TARGET_DIR)/usr/lib/libmsettings.so
	$(INSTALL) -D -m 0755 $(@D)/zlyme-bcsh $(TARGET_DIR)/usr/sbin/zlyme-bcsh
	$(INSTALL) -D -m 0755 $(@D)/zlyme-pak-hotkey $(TARGET_DIR)/usr/sbin/zlyme-pak-hotkey
	$(INSTALL) -D -m 0755 $(@D)/zlyme-pak-spawn $(TARGET_DIR)/usr/sbin/zlyme-pak-spawn
	$(INSTALL) -D -m 0755 $(@D)/zlyme-gamepad-ff $(TARGET_DIR)/usr/sbin/zlyme-gamepad-ff
	rm -f $(TARGET_DIR)/usr/bin/keymon.elf \
		$(TARGET_DIR)/usr/bin/minarch.elf \
		$(TARGET_DIR)/usr/bin/gametimectl.elf
	ln -sf nextui.elf $(TARGET_DIR)/usr/bin/minui.elf
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/nextui-session \
		$(TARGET_DIR)/usr/sbin/nextui-session
	ln -sf nextui-session $(TARGET_DIR)/usr/sbin/minui-session
	$(INSTALL) -d $(TARGET_DIR)/usr/share/nextui/res
	cp -a $(NEXTUI_PKGDIR)/res/. $(TARGET_DIR)/usr/share/nextui/res/
	# branding/ is splash and README source. The rasterizer reads the
	# package tree. Nothing in the running frontend opens this directory.
	rm -rf $(TARGET_DIR)/usr/share/nextui/res/branding
	$(INSTALL) -d $(TARGET_DIR)/usr/share/nextui/paks
	# These directories are image content. Recreate them so a pak removed
	# from the package does not survive an incremental output tree.
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Emus \
		$(TARGET_DIR)/usr/share/nextui/paks/Tools
	cp -a $(NEXTUI_PKGDIR)/paks/Emus $(TARGET_DIR)/usr/share/nextui/paks/
	cp -a $(NEXTUI_PKGDIR)/paks/Tools $(TARGET_DIR)/usr/share/nextui/paks/
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Tools/Update.pak \
		$(TARGET_DIR)/usr/share/nextui/paks/Tools/Autocal.pak \
		"$(TARGET_DIR)/usr/share/nextui/paks/Tools/Joystick Calibration.pak" \
		$(TARGET_DIR)/usr/share/nextui/paks/Emus/RUFFLE.pak
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/rom-dirs.txt \
		$(TARGET_DIR)/usr/share/nextui/rom-dirs.txt
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/rom-exts.txt \
		$(TARGET_DIR)/usr/share/nextui/rom-exts.txt
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/ra-run.sh \
		$(TARGET_DIR)/usr/bin/ra-run
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/zlyme-stock-seed \
		$(TARGET_DIR)/usr/sbin/zlyme-stock-seed
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/zlyme-core-sync \
		$(TARGET_DIR)/usr/sbin/zlyme-core-sync
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/pak-input.sh \
		$(TARGET_DIR)/usr/share/zlyme/pak-input.sh
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/amiberry-whdboot.sh \
		$(TARGET_DIR)/usr/share/zlyme/amiberry-whdboot.sh
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/drm-release.py \
		$(TARGET_DIR)/usr/bin/zlyme-drm-release
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/pak-log.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/pak-log.sh
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/pak-launch.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/pak-launch.sh
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/ppsspp-binds.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/ppsspp-binds.sh
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/flycast-binds.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/flycast-binds.sh
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/gamecontrollerdb.txt \
		$(TARGET_DIR)/usr/lib/gamecontrollerdb.txt
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/gamecontrollerdb.txt \
		$(TARGET_DIR)/usr/share/zlyme/gamecontrollerdb.txt
	$(INSTALL) -D -m 0644 $(@D)/UPSTREAM \
		$(TARGET_DIR)/usr/share/nextui/UPSTREAM
	$(INSTALL) -D -m 0644 $(@D)/LICENSE \
		$(TARGET_DIR)/usr/share/nextui/LICENSE
	$(INSTALL) -D -m 0644 $(@D)/NOTICE \
		$(TARGET_DIR)/usr/share/nextui/NOTICE
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/CREDITS \
		$(TARGET_DIR)/usr/share/nextui/CREDITS
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/joystick-cal/LICENSE \
		$(TARGET_DIR)/usr/share/nextui/joystick-calibration-LICENSE
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/../../../scripts/fetch-test-roms.sh \
		$(TARGET_DIR)/usr/sbin/fetch-test-roms
	printf '%s\n' $(NEXTUI_VERSION) > $(TARGET_DIR)/usr/share/nextui/version.txt
	sh $(NEXTUI_PKGDIR)/paks-version.sh \
		$(TARGET_DIR)/usr/share/nextui/paks \
		$(TARGET_DIR)/usr/share/nextui/paks-version.txt
	date -u +%Y-%m-%d > $(TARGET_DIR)/usr/share/nextui/build-date.txt
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/github-release.py \
		$(TARGET_DIR)/usr/share/zlyme/github-release.py
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/wifi_init.sh \
		$(TARGET_DIR)/usr/share/nextui/etc/wifi/wifi_init.sh
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/bt_init.sh \
		$(TARGET_DIR)/usr/share/nextui/etc/bluetooth/bt_init.sh
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/governor.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/governor.sh
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/suspend \
		$(TARGET_DIR)/usr/share/nextui/bin/suspend
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/governor.sh \
		$(TARGET_DIR)/usr/sbin/zlyme-governor
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/emu-alts.txt \
		$(TARGET_DIR)/usr/share/nextui/emu-alts.txt
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/emu-defaults.txt \
		$(TARGET_DIR)/usr/share/nextui/emu-defaults.txt
	$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/zlyme-library.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/zlyme-library.sh
	rm -f $(TARGET_DIR)/usr/share/nextui/bin/zlyme-migrate-tree.sh
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/zlyme-library.sh \
		$(TARGET_DIR)/usr/sbin/zlyme-library
	$(INSTALL) -D -m 0755 $(NEXTUI_PKGDIR)/zlyme/zlyme-game-cleanup.sh \
		$(TARGET_DIR)/usr/sbin/zlyme-game-cleanup
	$(INSTALL) -D -m 0755 $(@D)/show.elf \
		$(TARGET_DIR)/usr/share/nextui/bin/show.elf
	$(INSTALL) -D -m 0755 $(@D)/nextval.elf \
		$(TARGET_DIR)/usr/share/nextui/bin/nextval.elf
	if [ -f $(NEXTUI_PKGDIR)/zlyme/zone.tab ]; then \
		$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/zone.tab \
			$(TARGET_DIR)/usr/share/nextui/zone.tab; \
		$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/zone.tab \
			$(TARGET_DIR)/usr/share/zoneinfo/zone.tab; \
		$(INSTALL) -D -m 0644 $(NEXTUI_PKGDIR)/zlyme/timezone-representatives.txt \
			$(TARGET_DIR)/usr/share/nextui/timezone-representatives.txt; \
	elif [ -f /usr/share/zoneinfo/zone.tab ]; then \
		$(INSTALL) -D -m 0644 /usr/share/zoneinfo/zone.tab \
			$(TARGET_DIR)/usr/share/nextui/zone.tab; \
		$(INSTALL) -D -m 0644 /usr/share/zoneinfo/zone.tab \
			$(TARGET_DIR)/usr/share/zoneinfo/zone.tab; \
	fi
	rm -rf $(TARGET_DIR)/usr/share/minui
	ln -sfn nextui $(TARGET_DIR)/usr/share/minui
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/MinUI.pak
	rm -f $(TARGET_DIR)/usr/share/nextui/system.cfg
	rm -f $(TARGET_DIR)/usr/lib/libretro/parallel_n64_libretro.so \
		$(TARGET_DIR)/usr/lib/libretro/melondsds_libretro.so \
		$(TARGET_DIR)/usr/share/libretro/info/parallel_n64_libretro.info \
		$(TARGET_DIR)/usr/share/libretro/info/melondsds_libretro.info
endef

define NEXTUI_INSTALL_STAGING_CMDS
	$(INSTALL) -D -m 0755 $(@D)/libmsettings.so $(STAGING_DIR)/usr/lib/libmsettings.so
	$(INSTALL) -D -m 0644 $(@D)/workspace/$(NEXTUI_PLATFORM)/libmsettings/msettings.h \
		$(STAGING_DIR)/usr/include/msettings.h
endef

$(eval $(generic-package))
