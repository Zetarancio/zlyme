################################################################################
#
# zlyme-systems
#
# One copy of the system, extension, and emulator tables. NextUI's
# package installs compatibility copies from the symlinks beside it.
#
################################################################################

ZLYME_SYSTEMS_VERSION = local
ZLYME_SYSTEMS_SITE = $(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-systems
ZLYME_SYSTEMS_SITE_METHOD = local
ZLYME_SYSTEMS_LICENSE = MIT
ZLYME_SYSTEMS_LICENSE_FILES = LICENSE PROVENANCE rom-exts.txt

define ZLYME_SYSTEMS_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0644 $(@D)/rom-dirs.txt $(TARGET_DIR)/usr/share/zlyme/systems/rom-dirs.txt
	$(INSTALL) -D -m 0644 $(@D)/rom-exts.txt $(TARGET_DIR)/usr/share/zlyme/systems/rom-exts.txt
	$(INSTALL) -D -m 0644 $(@D)/emu-paks.txt $(TARGET_DIR)/usr/share/zlyme/systems/emu-paks.txt
	$(INSTALL) -D -m 0644 $(@D)/emu-defaults.txt $(TARGET_DIR)/usr/share/zlyme/systems/emu-defaults.txt
	$(INSTALL) -D -m 0644 $(@D)/emu-alts.txt $(TARGET_DIR)/usr/share/zlyme/systems/emu-alts.txt
	$(INSTALL) -D -m 0644 $(@D)/LICENSE $(TARGET_DIR)/usr/share/zlyme/systems/LICENSE
	$(INSTALL) -D -m 0644 $(@D)/PROVENANCE $(TARGET_DIR)/usr/share/zlyme/systems/PROVENANCE
endef

$(eval $(generic-package))
