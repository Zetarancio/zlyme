################################################################################
#
# zlyme-migrate-45
#
# Converts a zlyme44 card on the first start after the upgrade.
#
################################################################################

ZLYME_MIGRATE_45_VERSION = local
ZLYME_MIGRATE_45_SITE = $(ZLYME_MIGRATE_45_PKGDIR)
ZLYME_MIGRATE_45_SITE_METHOD = local
ZLYME_MIGRATE_45_LICENSE = MIT
ZLYME_MIGRATE_45_LICENSE_FILES = LICENSE

define ZLYME_MIGRATE_45_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-migrate-45 \
		$(TARGET_DIR)/usr/sbin/zlyme-migrate-45
	$(INSTALL) -D -m 0644 $(@D)/LICENSE \
		$(TARGET_DIR)/usr/share/zlyme-migrate-45/LICENSE
endef

$(eval $(generic-package))
