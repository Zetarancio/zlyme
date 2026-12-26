################################################################################
#
# zlyme-keylidmon
#
# Volume, brightness, lid, and power while a pak owns the screen.
################################################################################

ZLYME_KEYLIDMON_VERSION = local
ZLYME_KEYLIDMON_SITE = $(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-keylidmon
ZLYME_KEYLIDMON_SITE_METHOD = local
ZLYME_KEYLIDMON_LICENSE = GPL-2.0
ZLYME_KEYLIDMON_LICENSE_FILES = LICENSE
# The legacy build uses the msettings.h that nextui installs to staging.
# It does not read the NextUI source tree. A configuration without
# NextUI builds the same file without that library.
ifeq ($(BR2_PACKAGE_NEXTUI),y)
ZLYME_KEYLIDMON_DEPENDENCIES = nextui libdrm
ZLYME_KEYLIDMON_CPPFLAGS = -DZLYME_KEYLIDMON_LEGACY
ZLYME_KEYLIDMON_LIBS = -lmsettings -lrt -ldrm
else
ZLYME_KEYLIDMON_CPPFLAGS =
ZLYME_KEYLIDMON_LIBS = -lrt
endif

define ZLYME_KEYLIDMON_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror \
		$(ZLYME_KEYLIDMON_CPPFLAGS) \
		-I$(STAGING_DIR)/usr/include \
		-I$(BR2_EXTERNAL_ZLYME_PATH)/package/system/zlyme-input \
		-o $(@D)/zlyme-keylidmon $(@D)/zlyme-keylidmon.c \
		-L$(STAGING_DIR)/usr/lib $(ZLYME_KEYLIDMON_LIBS)
endef

define ZLYME_KEYLIDMON_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/zlyme-keylidmon \
		$(TARGET_DIR)/usr/sbin/zlyme-keylidmon
	rm -f $(TARGET_DIR)/usr/bin/keymon.elf \
		$(TARGET_DIR)/usr/sbin/zlyme-volmon \
		$(TARGET_DIR)/etc/init.d/S26keymon \
		$(TARGET_DIR)/etc/init.d/S26volmon \
		$(TARGET_DIR)/etc/udev/rules.d/60-zlyme-volume-keys.rules
endef

$(eval $(generic-package))
