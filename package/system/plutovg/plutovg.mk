################################################################################
#
# plutovg
#
# 1.3.3 is the Buildroot package (2e4036e3). ARMSX2 3.0.2 asks for 1.1.0
# or newer. Examples stay off. The library does not need a font engine.
#
################################################################################

PLUTOVG_VERSION = 1.3.3
PLUTOVG_SITE = $(call github,sammycage,plutovg,v$(PLUTOVG_VERSION))
PLUTOVG_LICENSE = MIT
PLUTOVG_LICENSE_FILES = LICENSE
PLUTOVG_INSTALL_STAGING = YES
PLUTOVG_DEPENDENCIES = host-pkgconf

PLUTOVG_CONF_OPTS = -DPLUTOVG_BUILD_EXAMPLES=OFF

$(eval $(cmake-package))
