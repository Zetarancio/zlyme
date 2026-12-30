################################################################################
#
# zlyme-session
#
# Frontend lifecycle. NextUI-specific setup inside the script is the
# compatibility adapter and retires at 21J1.
#
################################################################################

ZLYME_SESSION_VERSION = local
ZLYME_SESSION_SITE = $(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-session
ZLYME_SESSION_SITE_METHOD = local
ZLYME_SESSION_LICENSE = MIT
ZLYME_SESSION_LICENSE_FILES = LICENSE ra-run.PROVENANCE stock-sync.PROVENANCE binds.PROVENANCE power.PROVENANCE

define ZLYME_SESSION_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -o $(@D)/zlyme-session-lock \
		$(@D)/session-lock.c
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=gnu99 \
		-I$(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-input \
		-o $(@D)/zlyme-pak-hotkey $(@D)/zlyme-pak-hotkey.c
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=gnu99 \
		-o $(@D)/zlyme-pak-spawn $(@D)/zlyme-pak-spawn.c
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=gnu99 \
		-o $(@D)/zlyme-exec-ack $(@D)/zlyme-exec-ack.c
endef

define ZLYME_SESSION_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-session-lock \
		$(TARGET_DIR)/usr/sbin/zlyme-session
	$(INSTALL) -D -m 0755 $(@D)/zlyme-session \
		$(TARGET_DIR)/usr/share/zlyme/zlyme-session.sh
	$(INSTALL) -D -m 0644 $(@D)/stock-paks.sh \
		$(TARGET_DIR)/usr/share/zlyme/stock-paks.sh
	$(INSTALL) -D -m 0644 $(@D)/launch-prep.sh \
		$(TARGET_DIR)/usr/share/zlyme/launch-prep.sh
	$(INSTALL) -D -m 0755 $(@D)/zlyme-pak-hotkey \
		$(TARGET_DIR)/usr/sbin/zlyme-pak-hotkey
	$(INSTALL) -D -m 0755 $(@D)/zlyme-pak-spawn \
		$(TARGET_DIR)/usr/sbin/zlyme-pak-spawn
	$(INSTALL) -D -m 0755 $(@D)/zlyme-exec-ack \
		$(TARGET_DIR)/usr/bin/zlyme-exec-ack
	$(INSTALL) -D -m 0755 $(@D)/ra-run.sh \
		$(TARGET_DIR)/usr/bin/ra-run
	$(INSTALL) -D -m 0644 $(@D)/exec-emulator.sh \
		$(TARGET_DIR)/usr/share/zlyme/exec-emulator.sh
	$(INSTALL) -D -m 0755 $(@D)/zlyme-stock-seed \
		$(TARGET_DIR)/usr/sbin/zlyme-stock-seed
	$(INSTALL) -D -m 0755 $(@D)/zlyme-core-sync \
		$(TARGET_DIR)/usr/sbin/zlyme-core-sync
	$(INSTALL) -D -m 0755 $(@D)/governor.sh \
		$(TARGET_DIR)/usr/sbin/zlyme-governor
	rm -f $(TARGET_DIR)/usr/share/nextui/bin/governor.sh
	$(INSTALL) -D -m 0755 $(@D)/suspend \
		$(TARGET_DIR)/usr/sbin/zlyme-suspend
	$(INSTALL) -D -m 0755 $(@D)/drm-release.py \
		$(TARGET_DIR)/usr/bin/zlyme-drm-release
	$(INSTALL) -D -m 0644 $(@D)/pak-input.sh \
		$(TARGET_DIR)/usr/share/zlyme/pak-input.sh
	$(INSTALL) -D -m 0644 $(@D)/pak-log.sh \
		$(TARGET_DIR)/usr/share/zlyme/pak-log.sh
	$(INSTALL) -D -m 0644 $(@D)/pak-launch.sh \
		$(TARGET_DIR)/usr/share/zlyme/pak-launch.sh
	$(INSTALL) -D -m 0644 $(@D)/ppsspp-binds.sh \
		$(TARGET_DIR)/usr/share/zlyme/ppsspp-binds.sh
	$(INSTALL) -D -m 0644 $(@D)/flycast-binds.sh \
		$(TARGET_DIR)/usr/share/zlyme/flycast-binds.sh
	rm -f $(TARGET_DIR)/usr/share/nextui/bin/ppsspp-binds.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/flycast-binds.sh
	$(INSTALL) -D -m 0644 $(@D)/zlyme-library.sh \
		$(TARGET_DIR)/usr/share/zlyme/zlyme-library.sh
	$(INSTALL) -D -m 0644 $(@D)/native-launch.sh \
		$(TARGET_DIR)/usr/share/zlyme/native-launch.sh
	$(INSTALL) -D -m 0755 $(@D)/zlyme-library.sh \
		$(TARGET_DIR)/usr/sbin/zlyme-library
	$(INSTALL) -D -m 0755 $(BR2_EXTERNAL_ZLYME_PATH)/package/system/nextui/zlyme/zlyme-game-cleanup.sh \
		$(TARGET_DIR)/usr/sbin/zlyme-game-cleanup
	# The same release resolver serves native Settings and retained NextUI.
	$(INSTALL) -D -m 0755 $(BR2_EXTERNAL_ZLYME_PATH)/package/system/nextui/zlyme/github-release.py \
		$(TARGET_DIR)/usr/share/zlyme/github-release.py
	ln -sfn ../share/zlyme/github-release.py $(TARGET_DIR)/usr/sbin/zlyme-release-preview
	$(INSTALL) -D -m 0755 $(@D)/zlyme-ra-account.py \
		$(TARGET_DIR)/usr/sbin/zlyme-ra-account
	ln -sf zlyme-session $(TARGET_DIR)/usr/sbin/nextui-session
	ln -sf zlyme-session $(TARGET_DIR)/usr/sbin/minui-session
	# Stock paks still source the NextUI bin directory. These links
	# retire at 21J1 with that pak tree.
	$(INSTALL) -d $(TARGET_DIR)/usr/share/nextui/bin
	ln -sfn ../../zlyme/pak-log.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/pak-log.sh
	ln -sfn ../../zlyme/pak-launch.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/pak-launch.sh
	ln -sfn ../../zlyme/zlyme-library.sh \
		$(TARGET_DIR)/usr/share/nextui/bin/zlyme-library.sh
	# One Tools seed for both images. The source tree stays with the
	# existing pak files; NextUI no longer installs them.
	$(INSTALL) -d $(TARGET_DIR)/usr/share/nextui/paks
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Tools
	cp -a $(BR2_EXTERNAL_ZLYME_PATH)/package/system/nextui/paks/Tools \
		$(TARGET_DIR)/usr/share/nextui/paks/
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Tools/Update.pak \
		$(TARGET_DIR)/usr/share/nextui/paks/Tools/Autocal.pak \
		"$(TARGET_DIR)/usr/share/nextui/paks/Tools/Joystick Calibration.pak"
endef

$(eval $(generic-package))
