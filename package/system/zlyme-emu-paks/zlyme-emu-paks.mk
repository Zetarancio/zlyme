################################################################################
#
# zlyme-emu-paks
#
# One owner for /usr/share/nextui/paks/Emus. The install replaces that
# directory. zlyme-session installs the Tools seed.
#
################################################################################

ZLYME_EMU_PAKS_VERSION = local
ZLYME_EMU_PAKS_SITE = $(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-emu-paks
ZLYME_EMU_PAKS_SITE_METHOD = local
ZLYME_EMU_PAKS_LICENSE = LicenseRef-PolyForm-Noncommercial-1.0.0, MIT
ZLYME_EMU_PAKS_LICENSE_FILES = \
	paks/Emus/GB.pak/LICENSE \
	paks/Emus/GC.pak/LICENSE \
	paks/Emus/NDS.pak/LICENSE \
	paks/Emus/PICO.pak/LICENSE \
	paks/Emus/PORTS.pak/LICENSE \
	paks/Emus/PS2.pak/LICENSE \
	paks/Emus/FLASH.pak/LICENSE \
	NOTICE \
	PROVENANCE

define ZLYME_EMU_PAKS_INSTALL_TARGET_CMDS
	set -e; \
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Emus; \
	mkdir -p $(TARGET_DIR)/usr/share/nextui/paks; \
	cp -a $(@D)/paks/Emus $(TARGET_DIR)/usr/share/nextui/paks/
	$(INSTALL) -D -m 0644 $(@D)/NOTICE \
		$(TARGET_DIR)/usr/share/zlyme/emu-paks/NOTICE
	$(INSTALL) -D -m 0644 $(@D)/PROVENANCE \
		$(TARGET_DIR)/usr/share/zlyme/emu-paks/PROVENANCE
endef

$(eval $(generic-package))
