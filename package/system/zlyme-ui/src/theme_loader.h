#pragma once

#include <array>
#include <cstddef>
#include <string>
#include <string_view>
#include <vector>

namespace Rml {
class Element;
class FileInterface;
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

// Semantic slots the core binds. A theme may move these elements; it may
// not omit them, add scripts, or name an action the core does not own.
const char* const* theme_required_ids(std::size_t* count);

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
    const std::string& root() const { return root_; }
    const std::string& document() const { return document_; }
    const std::string& stylesheet() const { return stylesheet_; }
    // Apply to the packaged document (the RmlUi body element). No reload of
    // the document or any resources. Invalid custom colors leave theme colors
    // in place and return false.
    bool apply(Rml::Element& body, const ShellTheme* palette = nullptr,
               const ThemeColors* custom = nullptr) const;
    bool custom_ok(const ThemeColors& custom) const;
    ThemeColors colors() const;

    void adopt(ThemeInfo info, std::array<std::string, 18> tokens, std::string root,
               std::string document, std::string stylesheet);

private:
    friend class ThemeLoader;
    ThemeInfo info_;
    std::string root_;
    std::string document_;
    std::string stylesheet_;
    // Only the loader may populate this snapshot; theme paths never enter RmlUi.
    std::array<std::string, 18> tokens_;
};

// API 1 adds a bounded vocabulary of colors and corner radii to the trusted
// shell. Each directory has theme.manifest and may have tokens.rcss. The
// packaged default supplies the complete document, stylesheet and tokens.
// An installed package may replace shell.rml and shell.rcss after validation.
// Partial tokens inherit the bundled default. Installed resource paths are
// resolved only inside the theme root or the packaged default.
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
    const std::string& builtin_dir() const { return builtin_dir_; }

private:
    std::string builtin_dir_;
    std::string installed_root_;
    ShellTheme default_;
};

// Named palettes owned by Zlyme. NextUI palette files are not imported.
const ShellTheme* named_palette(std::string_view id);
const char* named_palette_label(std::string_view id);

// Bounded file access for RmlUi. Theme documents and relative assets resolve
// inside the active theme, then the packaged default. Absolute artwork paths
// set by C++ stay readable. Traversal and theme-supplied absolute paths fail.
class ThemeFiles {
public:
    ThemeFiles(std::string builtin, std::string active);
    ~ThemeFiles();
    ThemeFiles(const ThemeFiles&) = delete;
    ThemeFiles& operator=(const ThemeFiles&) = delete;
    void set_active(std::string active);
    Rml::FileInterface& interface();

private:
    struct Impl;
    Impl* impl_;
};

}  // namespace zlyme
