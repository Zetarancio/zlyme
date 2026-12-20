#pragma once

#include <array>
#include <cstddef>
#include <string>
#include <string_view>
#include <vector>

namespace Rml {
class Element;
}

namespace zlyme {

inline constexpr char kDefaultThemeId[] = "default";
inline constexpr char kInstalledThemeRoot[] = "/storage/.config/zlyme-ui/themes";

enum class ThemeColor { Selected, Secondary, Glyph, Text, SelectedText, Hint, Background, Count };
// Empty custom colors inherit the corresponding color of the resolved theme.
using ThemeColors = std::array<std::string, static_cast<std::size_t>(ThemeColor::Count)>;
const char* theme_color_key(ThemeColor role);
bool theme_color_ok(std::string_view value);
bool theme_id_ok(std::string_view id);

struct ThemeInfo {
    std::string id;
    std::string name;
    std::string author;
    std::string license;
    int api = 0;
    std::string layout;
    std::string badge;
};

class ShellTheme {
public:
    const ThemeInfo& info() const { return info_; }
    // Apply to the packaged document (the RmlUi body element). No reload of
    // the document or any resources. Invalid custom colors leave theme colors
    // in place and return false.
    bool apply(Rml::Element& body, const ShellTheme* palette = nullptr,
               const ThemeColors* custom = nullptr) const;
    ThemeColors colors() const;

private:
    friend class ThemeLoader;
    ThemeInfo info_;
    // Only the loader may populate this snapshot; theme paths never enter RmlUi.
    std::array<std::string, 18> tokens_;
};

// API 1 adds a bounded vocabulary of colors and corner radii to the trusted
// shell. Each directory has theme.manifest and may have tokens.rcss; the
// packaged default must supply all tokens. The manifest selects a bundled
// layout and optional badge asset. No installed resource paths are forwarded.
class ThemeLoader {
public:
    explicit ThemeLoader(std::string builtin_dir, std::string installed_root = kInstalledThemeRoot);
    bool load_default(std::string* error = nullptr);
    const ShellTheme& default_theme() const { return default_; }
    // Call after load_default succeeds. Any failure returns the whole default
    // snapshot and sets error; a valid partial palette inherits default tokens.
    ShellTheme resolve(std::string_view id, std::string* error = nullptr) const;
    // Call on demand, not on the first frame. Default first, then valid IDs
    // in sorted order. An absent, unreadable or oversized root adds no entries.
    std::vector<ThemeInfo> themes() const;

private:
    std::string builtin_dir_;
    std::string installed_root_;
    ShellTheme default_;
};

}  // namespace zlyme
