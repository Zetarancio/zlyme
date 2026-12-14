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
ZLYME_SESSION_LICENSE_FILES = LICENSE

define ZLYME_SESSION_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -o $(@D)/zlyme-session-lock \
		$(@D)/session-lock.c
endef

define ZLYME_SESSION_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-session-lock \
		$(TARGET_DIR)/usr/sbin/zlyme-session
	$(INSTALL) -D -m 0755 $(@D)/zlyme-session \
		$(TARGET_DIR)/usr/share/zlyme/zlyme-session.sh
	$(INSTALL) -D -m 0644 $(@D)/launch-prep.sh \
		$(TARGET_DIR)/usr/share/zlyme/launch-prep.sh
	ln -sf zlyme-session $(TARGET_DIR)/usr/sbin/nextui-session
	ln -sf zlyme-session $(TARGET_DIR)/usr/sbin/minui-session
endef

$(eval $(generic-package))
