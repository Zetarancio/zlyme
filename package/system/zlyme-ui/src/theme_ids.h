#pragma once

#include <array>
#include <cstddef>
#include <string>
#include <string_view>

namespace zlyme {

inline constexpr char kDefaultThemeId[] = "default";

enum class ThemeColor { Selected, Secondary, Glyph, Text, SelectedText, Hint, Background, Count };
// Empty custom colors inherit the corresponding color of the resolved theme.
using ThemeColors = std::array<std::string, static_cast<std::size_t>(ThemeColor::Count)>;
const char* theme_color_key(ThemeColor role);
bool theme_color_ok(std::string_view value);
bool theme_id_ok(std::string_view id);

}  // namespace zlyme
