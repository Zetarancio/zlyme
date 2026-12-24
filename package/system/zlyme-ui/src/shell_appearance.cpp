#include "shell_appearance.h"

#include <RmlUi/Core/Element.h>

#include <array>
#include <cstdlib>
#include <utility>
#include <vector>

#include <unistd.h>

namespace zlyme {
namespace {

constexpr std::size_t kMaxAppearanceBytes = 4096;
constexpr char kAppearanceSchema[] = "zlyme-appearance ";
constexpr std::array<std::string_view, 7> kKeys{
    "theme", "font", "weight", "palette", "recents", "folder-backgrounds", "prompts",
};
constexpr std::array<std::string_view, 2> kFonts{"atkinson", "dejavu"};
constexpr std::array<std::string_view, 2> kWeights{"normal", "bold"};
constexpr std::array<std::string_view, 5> kPalettes{"theme", "zlyme", "night", "paper", "custom"};
constexpr std::array<std::string_view, 4> kPrompts{"text", "abxy", "cardinals", "shapes"};

template <typename Enum, std::size_t N>
bool read_enum(const std::array<std::string_view, N>& names, std::string_view value, Enum& out) {
    for (std::size_t i = 0; i < names.size(); ++i) {
        if (names[i] == value) {
            out = static_cast<Enum>(i);
            return true;
        }
    }
    return false;
}

template <typename Enum, std::size_t N>
std::string_view enum_name(const std::array<std::string_view, N>& names, Enum value) {
    const auto index = static_cast<std::size_t>(value);
    return index < names.size() ? names[index] : std::string_view{};
}

bool read_on_off(std::string_view value, bool& out) {
    if (value != "on" && value != "off")
        return false;
    out = value == "on";
    return true;
}

bool read_setting(std::size_t index, const std::string& value, ShellAppearance& out) {
    switch (index) {
    case 0:
        if (!theme_id_ok(value))
            return false;
        out.theme_id = value;
        return true;
    case 1:
        return read_enum(kFonts, value, out.font);
    case 2:
        return read_enum(kWeights, value, out.weight);
    case 3:
        return read_enum(kPalettes, value, out.palette);
    case 4:
        return read_on_off(value, out.show_recents);
    case 5:
        return read_on_off(value, out.folder_backgrounds);
    case 6:
        return read_enum(kPrompts, value, out.prompts);
    default:
        const auto color = index - kKeys.size();
        if (color >= out.custom_colors.size() || !theme_color_ok(value))
            return false;
        out.custom_colors[color] = value;
        return true;
    }
}

AppearanceFile decode(const std::string& body) {
    AppearanceFile out;
    out.status = AppearanceStatus::Invalid;
    const auto header = body.find('\n');
    if (header == std::string::npos || body.find('\r') != std::string::npos ||
        body.find('\0') != std::string::npos)
        return out;
    const int schema = text_schema_of(body.substr(0, header), kAppearanceSchema);
    if (schema > 1) {
        out.status = AppearanceStatus::Newer;
        return out;
    }
    if (schema != 1)
        return out;
    ShellAppearance candidate;
    std::array<bool, kKeys.size() + std::tuple_size<ThemeColors>::value> seen{};
    std::vector<std::string> fields;
    for (auto start = header + 1; start < body.size();) {
        const auto end = body.find('\n', start);
        if (end == std::string::npos || end - start > 1024)
            return out;
        const std::string line = body.substr(start, end - start);
        if (line == "end" && end + 1 == body.size())
            return {AppearanceStatus::Ready, std::move(candidate)};
        if (!text_split_fields(line, &fields) || fields.size() != 2)
            return out;
        std::size_t index = 0;
        for (; index < seen.size(); ++index) {
            const std::string_view key = index < kKeys.size() ? kKeys[index] :
                theme_color_key(static_cast<ThemeColor>(index - kKeys.size()));
            if (fields[0] == key)
                break;
        }
        std::string value;
        if (index >= seen.size() || seen[index] || !text_unescape(fields[1], &value) ||
            !read_setting(index, value, candidate))
            return out;
        seen[index] = true;
        start = end + 1;
    }
    return out;
}

std::string encode(const ShellAppearance& value) {
    std::string body = std::string(kAppearanceSchema) + "1\n";
    const auto row = [&](std::string_view name, std::string_view field) {
        body.append(name);
        body += '\t';
        body += text_escape(std::string(field));
        body += '\n';
    };
    const std::array<std::string_view, kKeys.size()> fields{
        value.theme_id, enum_name(kFonts, value.font), enum_name(kWeights, value.weight),
        enum_name(kPalettes, value.palette), value.show_recents ? "on" : "off",
        value.folder_backgrounds ? "on" : "off", enum_name(kPrompts, value.prompts),
    };
    for (std::size_t i = 0; i < kKeys.size(); ++i)
        row(kKeys[i], fields[i]);
    for (std::size_t i = 0; i < value.custom_colors.size(); ++i)
        if (!value.custom_colors[i].empty())
            row(theme_color_key(static_cast<ThemeColor>(i)), value.custom_colors[i]);
    body += "end\n";
    return body;
}

}  // namespace

ShellAppearanceStore::ShellAppearanceStore(std::string path) : path_(std::move(path)) {}

AppearanceFile ShellAppearanceStore::load() const {
    std::string body;
    switch (read_regular(path_, &body, kMaxAppearanceBytes)) {
    case TextRead::Ok:
        return decode(body);
    case TextRead::Absent:
        return {};
    case TextRead::Unreadable:
        return {AppearanceStatus::Unreadable, {}};
    case TextRead::Invalid:
        break;
    }
    return {AppearanceStatus::Invalid, {}};
}

TextResult ShellAppearanceStore::save(const ShellAppearance& value, std::string* error) const {
    const char* restore = std::getenv("ZLYME_CONFIG_RESTORE");
    if ((restore != nullptr && restore[0] != '\0') || access("/run/zlyme/config-restore", F_OK) == 0) {
        if (error)
            *error = "configuration restore is in progress";
        return TextResult::Rejected;
    }
    if (error)
        error->clear();
    if (!theme_id_ok(value.theme_id)) {
        if (error)
            *error = "invalid theme id";
        return TextResult::Rejected;
    }
    for (const auto& color : value.custom_colors) {
        if (!color.empty() && !theme_color_ok(color)) {
            if (error)
                *error = "invalid appearance color";
            return TextResult::Rejected;
        }
    }
    const std::string body = encode(value);
    if (body.size() > kMaxAppearanceBytes || decode(body).status != AppearanceStatus::Ready) {
        if (error)
            *error = "invalid appearance settings";
        return TextResult::Rejected;
    }
    const auto status = load().status;
    return publish_bytes(path_, body, ".appearance.XXXXXX",
                         status == AppearanceStatus::Absent || status == AppearanceStatus::Ready,
                         status == AppearanceStatus::Unreadable,
                         status == AppearanceStatus::Invalid || status == AppearanceStatus::Newer,
                         nullptr, error);
}

const char* appearance_font_family(AppearanceFont font) {
    return font == AppearanceFont::DejaVu ? "DejaVu Sans" : "Atkinson Hyperlegible";
}

std::string_view appearance_prompt(PromptStyle style, std::string_view key) {
    constexpr std::array<std::string_view, 4> letters{"A", "B", "X", "Y"};
    constexpr std::array<std::string_view, 4> glyphs{"[A]", "[B]", "[X]", "[Y]"};
    constexpr std::array<std::string_view, 4> cardinals{"South", "East", "West", "North"};
    constexpr std::array<std::string_view, 4> shapes{"×", "○", "□", "△"};
    for (std::size_t i = 0; i < letters.size(); ++i) {
        if (letters[i] != key)
            continue;
        switch (style) {
        case PromptStyle::ABXY:
            return glyphs[i];
        case PromptStyle::Cardinals:
            return cardinals[i];
        case PromptStyle::Shapes:
            return shapes[i];
        case PromptStyle::Text:
            break;
        }
    }
    return key;
}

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
    return colors && weight && font;
}

}  // namespace zlyme
