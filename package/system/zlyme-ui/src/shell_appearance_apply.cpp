#include "shell_appearance_apply.h"

#include <RmlUi/Core/Element.h>

#include <string>

namespace zlyme {

bool apply_shell_appearance(Rml::Element& body, const ShellAppearance& appearance,
                            const ShellTheme& theme, const ShellTheme& defaults,
                            std::string_view font_family_override) {
    const ShellTheme* palette = nullptr;
    if (appearance.palette == AppearancePalette::Zlyme)
        palette = &defaults;
    else if (appearance.palette == AppearancePalette::Night)
        palette = named_palette("night");
    else if (appearance.palette == AppearancePalette::Paper)
        palette = named_palette("paper");
    const bool colors = theme.apply(body, palette,
                                    appearance.palette == AppearancePalette::Custom ? &appearance.custom_colors : nullptr);
    const bool weight = body.SetProperty("--selected-font-weight",
                                         appearance.weight == AppearanceWeight::Bold ? "bold" : "normal");
    const bool font = body.SetProperty("font-family", font_family_override.empty() ?
                                         appearance_font_family(appearance.font) : std::string(font_family_override));
    // DejaVu Sans is wider. The stylesheet gives its rail labels a size that fits.
    body.SetClass("wide-font", appearance.font == AppearanceFont::DejaVu && font_family_override.empty());
    return colors && weight && font;
}

}  // namespace zlyme
