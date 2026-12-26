#include "theme_ids.h"

#include <algorithm>

namespace zlyme {
namespace {

constexpr const char* kColorKeys[] = {
    "color-selected", "color-secondary", "color-glyph", "color-text",
    "color-selected-text", "color-hint", "color-background",
};

int hex_digit(char c) {
    if (c >= '0' && c <= '9')
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

}  // namespace

const char* theme_color_key(ThemeColor role) {
    const auto index = static_cast<std::size_t>(role);
    return index < static_cast<std::size_t>(ThemeColor::Count) ? kColorKeys[index] : "";
}

bool theme_color_ok(std::string_view value) {
    if (value.size() != 7 || value.front() != '#')
        return false;
    value.remove_prefix(1);
    return std::all_of(value.begin(), value.end(), [](char ch) { return hex_digit(ch) >= 0; });
}

bool theme_id_ok(std::string_view id) {
    const auto alnum = [](char ch) {
        return (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9');
    };
    return !id.empty() && id.size() <= 48 && alnum(id.front()) && alnum(id.back()) &&
           std::all_of(id.begin(), id.end(), [&](char ch) { return alnum(ch) || ch == '-'; });
}

}  // namespace zlyme
