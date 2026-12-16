################################################################################
#
# zlyme-emu-paks
#
# One owner for /usr/share/nextui/paks/Emus. NextUI may install
# FLASH.pak into that directory. It must not remove the directory.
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
	NOTICE \
	PROVENANCE

define ZLYME_EMU_PAKS_INSTALL_TARGET_CMDS
	mkdir -p $(TARGET_DIR)/usr/share/nextui/paks/Emus
	set -e; \
	owned=$$(mktemp); \
	trap 'rm -f "$$owned"' EXIT; \
	for pak in $(@D)/paks/Emus/*.pak; do \
		name=$$(basename "$$pak"); \
		printf '%s\n' "$$name" >> "$$owned"; \
		rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Emus/$$name; \
		cp -a "$$pak" $(TARGET_DIR)/usr/share/nextui/paks/Emus/; \
	done; \
	for installed in $(TARGET_DIR)/usr/share/nextui/paks/Emus/*.pak; do \
		name=$$(basename "$$installed"); \
		[ "$$name" = FLASH.pak ] && continue; \
		grep -qx "$$name" "$$owned" && continue; \
		rm -rf "$$installed"; \
	done; \
	rm -f "$$owned"
	rm -rf $(TARGET_DIR)/usr/share/nextui/paks/Emus/RUFFLE.pak
	$(INSTALL) -D -m 0644 $(@D)/NOTICE \
		$(TARGET_DIR)/usr/share/zlyme/emu-paks/NOTICE
	$(INSTALL) -D -m 0644 $(@D)/PROVENANCE \
		$(TARGET_DIR)/usr/share/zlyme/emu-paks/PROVENANCE
endef

$(eval $(generic-package))
