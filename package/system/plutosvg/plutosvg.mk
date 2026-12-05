################################################################################
#
# plutosvg
#
# 0.0.8 matches the Buildroot proposal. ARMSX2 3.0.2 asks for 0.0.7 or
# newer. FreeType is on so emoji outlines resolve. Examples stay off.
# The library itself does not call pthread. A threadless ARM toolchain
# failed the proposed recipe while building examples against FreeType;
# this recipe depends on threads so that failure mode stays excluded.
#
################################################################################

PLUTOSVG_VERSION = 0.0.8
PLUTOSVG_SITE = $(call github,sammycage,plutosvg,v$(PLUTOSVG_VERSION))
PLUTOSVG_LICENSE = MIT
PLUTOSVG_LICENSE_FILES = LICENSE
PLUTOSVG_INSTALL_STAGING = YES
PLUTOSVG_DEPENDENCIES = host-pkgconf plutovg freetype

PLUTOSVG_CONF_OPTS = -DPLUTOSVG_BUILD_EXAMPLES=OFF
PLUTOSVG_CONF_OPTS += -DPLUTOSVG_ENABLE_FREETYPE=ON

$(eval $(cmake-package))
