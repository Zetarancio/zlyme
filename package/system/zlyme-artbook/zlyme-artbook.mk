################################################################################
#
# zlyme-artbook
#
# Downloads one pinned Art Book Next archive and composes the overlays
# with the build container's Python and rsvg-convert. Those tools are
# not installed on the Flip.
#
################################################################################

ZLYME_ARTBOOK_VERSION = d772d07109701d9bd7c9fda305bfef6601105ab8
ZLYME_ARTBOOK_SITE = https://github.com/anthonycaccese/art-book-next-es-de/archive
ZLYME_ARTBOOK_SOURCE = $(ZLYME_ARTBOOK_VERSION).tar.gz
ZLYME_ARTBOOK_LICENSE = CC-BY-NC-SA-2.0
ZLYME_ARTBOOK_LICENSE_FILES = README.md

# Debian python3-pil and librsvg2-bin, pinned in the Dockerfile.
# Buildroot's Rust SVG package is not used. Its host Python has no Pillow.
define ZLYME_ARTBOOK_BUILD_CMDS
	/usr/bin/python3 -c 'import PIL'
	/usr/bin/rsvg-convert --version
	/usr/bin/python3 $(ZLYME_ARTBOOK_PKGDIR)/compose.py \
		--upstream $(@D) \
		--out $(@D)/out \
		--map $(ZLYME_ARTBOOK_PKGDIR)/systems.txt \
		--tools $(ZLYME_ARTBOOK_PKGDIR)/tools \
		--paks $(ZLYME_ARTBOOK_PKGDIR)/../zlyme-session/paks/Tools \
		--font $(@D)/_inc/fonts/ChangaOne-Italic.ttf
endef

# These are the firmware defaults in the image staging tree. The whole
# directory is replaced, so a removed picture does not survive an
# incremental rebuild. A person's own pictures are not in this tree.
define ZLYME_ARTBOOK_INSTALL_TARGET_CMDS
	rm -rf $(TARGET_DIR)/usr/share/zlyme/artbook
	$(INSTALL) -d $(TARGET_DIR)/usr/share/zlyme/artbook/system $(TARGET_DIR)/usr/share/zlyme/artbook/ambient $(TARGET_DIR)/usr/share/zlyme/artbook/tools
	$(INSTALL) -D -m 0644 $(ZLYME_ARTBOOK_PKGDIR)/NOTICE.md \
		$(TARGET_DIR)/usr/share/zlyme/artbook/NOTICE.md
	cp -a $(@D)/out/system/. $(TARGET_DIR)/usr/share/zlyme/artbook/system/
	cp -a $(@D)/out/ambient/. $(TARGET_DIR)/usr/share/zlyme/artbook/ambient/
	cp -a $(@D)/out/tools/. $(TARGET_DIR)/usr/share/zlyme/artbook/tools/
endef

$(eval $(generic-package))

# The downloaded archive does not contain the compositor or the system map.
# The build stamp is remade only when their hash changes.
.PHONY: zlyme-artbook-local-inputs-check
$(BUILD_DIR)/zlyme-artbook.local-inputs: zlyme-artbook-local-inputs-check
	mkdir -p $(dir $@)
	find $(ZLYME_ARTBOOK_PKGDIR) -type f ! -name '.*' -print0 \
		| LC_ALL=C sort -z | xargs -0 sha256sum > $@.inputs
	find $(ZLYME_ARTBOOK_PKGDIR)/../zlyme-session/paks/Tools -mindepth 1 -maxdepth 1 -type d -name '*.pak' \
		| LC_ALL=C sort >> $@.inputs
	sha256sum $@.inputs | cut -d' ' -f1 > $@.new
	rm -f $@.inputs
	if ! cmp -s $@.new $@; then mv $@.new $@; else rm -f $@.new; fi

$(ZLYME_ARTBOOK_TARGET_BUILD): $(BUILD_DIR)/zlyme-artbook.local-inputs
