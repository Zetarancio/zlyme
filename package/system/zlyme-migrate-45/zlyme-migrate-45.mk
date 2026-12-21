################################################################################
#
# zlyme-migrate-45 (Phase 21H isolated migration tool; dormant in coexistence)
#
################################################################################

ZLYME_MIGRATE_45_VERSION = 1.0
ZLYME_MIGRATE_45_LICENSE = MIT
ZLYME_MIGRATE_45_LICENSE_FILES = LICENSE

define ZLYME_MIGRATE_45_EXTRACT_CMDS
	cp $(ZLYME_MIGRATE_45_PKGDIR)/LICENSE $(@D)/LICENSE
endef

define ZLYME_MIGRATE_45_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(ZLYME_MIGRATE_45_PKGDIR)/zlyme-migrate-45 \
		$(TARGET_DIR)/usr/sbin/zlyme-migrate-45
	$(INSTALL) -D -m 0644 $(ZLYME_MIGRATE_45_PKGDIR)/LICENSE \
		$(TARGET_DIR)/usr/share/zlyme-migrate-45/LICENSE
endef

$(eval $(generic-package))
