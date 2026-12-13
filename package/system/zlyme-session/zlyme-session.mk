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

define ZLYME_SESSION_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-session \
		$(TARGET_DIR)/usr/sbin/zlyme-session
	ln -sf zlyme-session $(TARGET_DIR)/usr/sbin/nextui-session
	ln -sf zlyme-session $(TARGET_DIR)/usr/sbin/minui-session
endef

$(eval $(generic-package))
