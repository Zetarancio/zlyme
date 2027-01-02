################################################################################
#
# zlyme-config
#
################################################################################

ZLYME_CONFIG_VERSION = local
ZLYME_CONFIG_SITE = $(ZLYME_CONFIG_PKGDIR)
ZLYME_CONFIG_SITE_METHOD = local
ZLYME_CONFIG_LICENSE = MIT
ZLYME_CONFIG_LICENSE_FILES = LICENSE

define ZLYME_CONFIG_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -std=c11 \
		-o $(@D)/zlyme-tar-inspect $(@D)/zlyme-tar-inspect.c
endef

define ZLYME_CONFIG_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-tar-inspect \
		$(TARGET_DIR)/usr/sbin/zlyme-tar-inspect
	$(INSTALL) -D -m 0644 $(@D)/LICENSE \
		$(TARGET_DIR)/usr/share/zlyme-config/LICENSE
endef

$(eval $(generic-package))
