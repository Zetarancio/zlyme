#pragma once

#include "text_store.h"
#include "theme_loader.h"

#include <string>
#include <string_view>

namespace zlyme {

inline constexpr char kAppearancePath[] = "/storage/.config/zlyme-ui/appearance.tsv";

enum class AppearanceFont { Atkinson, DejaVu };
enum class AppearanceWeight { Normal, Bold };
enum class AppearancePalette { Theme, Zlyme, Night, Paper, Custom };
enum class PromptStyle { Text, ABXY, Cardinals, Shapes };

struct ShellAppearance {
    std::string theme_id = kDefaultThemeId;
    AppearanceFont font = AppearanceFont::Atkinson;
    AppearanceWeight weight = AppearanceWeight::Bold;
    AppearancePalette palette = AppearancePalette::Theme;
    bool show_recents = true;
    bool folder_backgrounds = true;
    PromptStyle prompts = PromptStyle::Text;
    ThemeColors custom_colors;
};

enum class AppearanceStatus { Absent, Ready, Invalid, Newer, Unreadable };
struct AppearanceFile {
    AppearanceStatus status = AppearanceStatus::Absent;
    ShellAppearance value;
};

// Sole writer of appearance.tsv. Keep disk operations serialized in the shell
// owner; loading never rewrites data. Reset is save(ShellAppearance{}).
class ShellAppearanceStore {
public:
    explicit ShellAppearanceStore(std::string path = kAppearancePath);
    AppearanceFile load() const;
    TextResult save(const ShellAppearance& value, std::string* error = nullptr) const;

private:
    std::string path_;
};

const char* appearance_font_family(AppearanceFont font);
// Text preserves existing captions. Other styles change face buttons only;
// core's action IDs and shoulder/arrow/MENU captions remain untouched.
std::string_view appearance_prompt(PromptStyle style, std::string_view key);

// Supply the actual loaded font family when the user's choice cannot be loaded
// (or when a trusted development font is in use). A false result means a
// custom palette could not be applied; a usable theme palette still renders.
bool apply_shell_appearance(Rml::Element& body, const ShellAppearance& appearance,
                            const ShellTheme& theme, const ShellTheme& defaults,
                            std::string_view font_family_override = {});

}  // namespace zlyme
