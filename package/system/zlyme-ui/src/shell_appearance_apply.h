#pragma once

#include "shell_appearance.h"
#include "theme_loader.h"

#include <string_view>

namespace Rml {
class Element;
}

namespace zlyme {

// Supply the actual loaded font family when the user's choice cannot be loaded
// (or when a trusted development font is in use). A false result means a
// custom palette could not be applied; a usable theme palette still renders.
bool apply_shell_appearance(Rml::Element& body, const ShellAppearance& appearance,
                            const ShellTheme& theme, const ShellTheme& defaults,
                            std::string_view font_family_override = {});

}  // namespace zlyme
