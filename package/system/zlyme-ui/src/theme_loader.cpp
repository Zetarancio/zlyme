#include "theme_loader.h"

#include "text_store.h"

#include <RmlUi/Core/Element.h>
#include <RmlUi/Core/FileInterface.h>
#include <RmlUi/Core/Property.h>

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <iterator>
#include <memory>
#include <sys/stat.h>
#include <unistd.h>
#include <utility>
#include <vector>

namespace zlyme {
namespace {

constexpr int kThemeApi = 1;
constexpr std::size_t kMaxBytes = 4096;
constexpr std::size_t kMaxDocument = 32768;
constexpr std::size_t kMaxStylesheet = 65536;
constexpr std::size_t kMaxAsset = 65536;
constexpr int kMaxDirectoryEntries = 128;
enum DerivedColor : std::size_t {
    kMuted = static_cast<std::size_t>(ThemeColor::Count),
    kIdleFocus, kInactive, kTrack, kBlockedSurface, kBlockedText, kRaisedSurface, kBorder,
    kColorTokens,
};
constexpr const char* kTokenNames[] = {
    "--color-selected", "--color-secondary", "--color-glyph", "--color-text",
    "--color-selected-text", "--color-hint", "--color-background", "--color-muted",
    "--color-focus-idle", "--color-inactive", "--color-track", "--color-blocked-surface",
    "--color-blocked-text", "--color-surface-raised", "--color-border",
    "--radius-row", "--radius-card", "--radius-dialog",
};
using Tokens = std::array<std::string, std::size(kTokenNames)>;

constexpr const char* kRequiredIds[] = {
    "shell", "rail", "rail-games", "rail-tools", "rail-settings", "rail-quick",
    "rail-status", "rail-clock", "rail-radios", "wifi-icon", "bt-icon", "rail-power",
    "battery-icon", "battery-text", "stage", "canvas", "heading-row", "theme-heading-badge",
    "heading", "count", "home", "row-library", "row-status", "row-quick", "row-settings",
    "library", "system-list", "games", "game-list", "collections", "collection-list",
    "collection", "collection-games", "quick", "quick-body", "tools", "tools-body",
    "settings", "settings-body", "settings-page", "settings-page-body", "appearance",
    "appearance-body", "about", "about-body", "storage", "storage-body", "controllers",
    "controllers-body", "controller-values", "controller-values-body", "status", "volume",
    "brightness", "system-art", "game-art", "footer", "hint-primary", "hint-back",
    "hint-menu", "details", "detail-shade", "detail-panel", "detail-body", "hud",
    "hud-icon", "hud-title", "hud-value", "hud-track", "hud-fill", "game-picker",
    "game-picker-shade", "game-picker-body", "session-error", "session-error-shade",
    "session-error-panel", "session-error-body",
};

class Fd {
public:
    explicit Fd(int fd) : fd_(fd) {}
    ~Fd() {
        if (fd_ >= 0)
            close(fd_);
    }
    Fd(const Fd&) = delete;
    Fd& operator=(const Fd&) = delete;
    int get() const { return fd_; }
    int release() { return std::exchange(fd_, -1); }
    void reset(int fd) {
        if (fd_ >= 0)
            close(fd_);
        fd_ = fd;
    }

private:
    int fd_;
};

int open_root(std::string_view path) {
    if (path.size() <= 1 || path.size() > kMaxBytes || path.front() != '/' ||
        path.find('\0') != std::string_view::npos || path.back() == '/')
        return -1;
    constexpr int flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
    Fd dir(open("/", flags));
    path.remove_prefix(1);
    while (dir.get() >= 0 && !path.empty()) {
        const auto slash = path.find('/');
        const std::string component(path.substr(0, slash));
        if (component.empty() || component == "." || component == "..")
            return -1;
        dir.reset(openat(dir.get(), component.c_str(), flags));
        if (slash == std::string_view::npos)
            break;
        path.remove_prefix(slash + 1);
    }
    return dir.release();
}

int open_theme(int root, const std::string& id) {
    Fd dir(openat(root, id.c_str(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC));
    struct stat root_stat {};
    struct stat dir_stat {};
    if (dir.get() < 0 || fstat(root, &root_stat) != 0 || fstat(dir.get(), &dir_stat) != 0 ||
        dir_stat.st_dev != root_stat.st_dev)
        return -1;
    return dir.release();
}

TextRead read_resource(int dir, const char* name, std::string& bytes, std::size_t cap) {
    bytes.clear();
    struct stat entry {};
    if (fstatat(dir, name, &entry, AT_SYMLINK_NOFOLLOW) != 0)
        return errno == ENOENT ? TextRead::Absent : TextRead::Unreadable;
    if (!S_ISREG(entry.st_mode) || entry.st_nlink != 1 || entry.st_size <= 0 ||
        entry.st_size > static_cast<off_t>(cap))
        return TextRead::Invalid;
    Fd fd(openat(dir, name, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC));
    if (fd.get() < 0)
        return TextRead::Unreadable;
    struct stat opened {};
    struct stat parent {};
    if (fstat(fd.get(), &opened) != 0 || fstat(dir, &parent) != 0 ||
        !S_ISREG(opened.st_mode) || opened.st_nlink != 1 || opened.st_dev != parent.st_dev ||
        opened.st_dev != entry.st_dev || opened.st_ino != entry.st_ino)
        return TextRead::Invalid;
    std::string buffer(cap + 1, '\0');
    std::size_t total = 0;
    while (total < buffer.size()) {
        const ssize_t count = read(fd.get(), buffer.data() + total, buffer.size() - total);
        if (count < 0 && errno == EINTR)
            continue;
        if (count < 0)
            return TextRead::Unreadable;
        if (count == 0) {
            if (total == 0)
                return TextRead::Invalid;
            bytes.assign(buffer.data(), total);
            return TextRead::Ok;
        }
        total += static_cast<std::size_t>(count);
    }
    return TextRead::Invalid;
}

std::string_view trim(std::string_view value) {
    const auto first = value.find_first_not_of(" \t\r\n");
    if (first == std::string_view::npos)
        return {};
    return value.substr(first, value.find_last_not_of(" \t\r\n") - first + 1);
}

bool metadata_ok(const std::string& value) {
    if (value.empty() || value.size() > 96 || !text_utf8_ok(value))
        return false;
    return std::none_of(value.begin(), value.end(), [](unsigned char ch) {
        return ch < 0x20 || ch == 0x7f || ch == '<' || ch == '>';
    });
}

bool parse_manifest(std::string_view bytes, std::string_view id, ThemeInfo& info) {
    bool api_seen = false;
    while (!bytes.empty()) {
        const auto end = bytes.find('\n');
        const auto line = trim(bytes.substr(0, end));
        bytes.remove_prefix(end == std::string_view::npos ? bytes.size() : end + 1);
        if (line.empty())
            continue;
        const auto eq = line.find('=');
        if (eq == std::string_view::npos)
            return false;
        const auto key = trim(line.substr(0, eq));
        const auto value = trim(line.substr(eq + 1));
        if (key == "theme_api") {
            if (api_seen || value != std::to_string(kThemeApi))
                return false;
            api_seen = true;
            info.api = kThemeApi;
        } else {
            std::string* field = key == "id" ? &info.id : key == "name" ? &info.name :
                                 key == "author" ? &info.author : key == "license" ? &info.license :
                                 key == "layout" ? &info.layout : key == "badge" ? &info.badge : nullptr;
            if (!field || !field->empty())
                return false;
            field->assign(value);
            if (!metadata_ok(*field))
                return false;
        }
    }
    return api_seen && theme_id_ok(info.id) && info.id == id && !info.name.empty() &&
           !info.author.empty() && !info.license.empty() &&
           (info.layout.empty() || info.layout == "classic" || info.layout == "compact" ||
            info.layout == "custom") &&
           (info.badge.empty() || info.badge == "none" || info.badge == "gamepad");
}

bool radius_ok(std::string_view value) {
    if (value.size() < 3 || value.size() > 4 || value.substr(value.size() - 2) != "px")
        return false;
    int pixels = 0;
    for (char ch : value.substr(0, value.size() - 2)) {
        if (ch < '0' || ch > '9')
            return false;
        pixels = pixels * 10 + (ch - '0');
    }
    return pixels <= 16;
}

bool parse_tokens(std::string_view bytes, Tokens& overrides) {
    bytes = trim(bytes);
    const auto block = bytes.find('{');
    if (block == std::string_view::npos || trim(bytes.substr(0, block)) != "body" || bytes.back() != '}')
        return false;
    bytes = trim(bytes.substr(block + 1, bytes.size() - block - 2));
    while (!bytes.empty()) {
        const auto end = bytes.find(';');
        if (end == std::string_view::npos)
            return false;
        const auto line = trim(bytes.substr(0, end));
        bytes = trim(bytes.substr(end + 1));
        const auto colon = line.find(':');
        if (colon == std::string_view::npos)
            return false;
        const auto key = trim(line.substr(0, colon));
        const auto value = trim(line.substr(colon + 1));
        const auto* token = std::find(std::begin(kTokenNames), std::end(kTokenNames), key);
        const auto index = static_cast<std::size_t>(token - std::begin(kTokenNames));
        if (index >= overrides.size() || !overrides[index].empty() ||
            !(index < kColorTokens ? theme_color_ok(value) : radius_ok(value)))
            return false;
        overrides[index].assign(value);
    }
    return true;
}

int hex_digit(char c) {
    if (c >= '0' && c <= '9')
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

double luminance(const std::string& value) {
    const auto rgb = [&](std::size_t i) {
        const double channel = (16 * hex_digit(value[i]) + hex_digit(value[i + 1])) / 255.0;
        return channel <= 0.04045 ? channel / 12.92 : std::pow((channel + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * rgb(1) + 0.7152 * rgb(3) + 0.0722 * rgb(5);
}

bool contrast_ok(const Tokens& tokens) {
    const auto ratio = [&](std::size_t a, std::size_t b) {
        const double light1 = luminance(tokens[a]);
        const double light2 = luminance(tokens[b]);
        return (std::max(light1, light2) + 0.05) / (std::min(light1, light2) + 0.05);
    };
    const auto index = [](ThemeColor role) { return static_cast<std::size_t>(role); };
    const auto selected = index(ThemeColor::Selected);
    const auto secondary = index(ThemeColor::Secondary);
    const auto text = index(ThemeColor::Text);
    const auto background = index(ThemeColor::Background);
    return ratio(selected, index(ThemeColor::SelectedText)) >= 4.5 &&
           ratio(text, background) >= 4.5 && ratio(text, secondary) >= 4.5 &&
           ratio(text, kIdleFocus) >= 4.5 && ratio(text, kRaisedSurface) >= 4.5 &&
           ratio(text, kBlockedSurface) >= 4.5 && ratio(selected, background) >= 3 &&
           ratio(selected, secondary) >= 3 && ratio(selected, kIdleFocus) >= 3 &&
           ratio(index(ThemeColor::Glyph), secondary) >= 3 &&
           ratio(index(ThemeColor::Hint), background) >= 3 &&
           ratio(kMuted, background) >= 3 && ratio(kMuted, secondary) >= 3 &&
           ratio(kMuted, kRaisedSurface) >= 3 && ratio(kBlockedText, kBlockedSurface) >= 3;
}

bool asset_name_ok(std::string_view name) {
    if (name.empty() || name.size() > 64 || name.front() == '.' || name.find("..") != name.npos)
        return false;
    return std::all_of(name.begin(), name.end(), [](char ch) {
        return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') ||
               ch == '.' || ch == '-' || ch == '_';
    });
}

bool contains_ci(std::string_view hay, std::string_view needle) {
    if (needle.size() > hay.size())
        return false;
    for (std::size_t i = 0; i + needle.size() <= hay.size(); ++i) {
        bool match = true;
        for (std::size_t j = 0; j < needle.size(); ++j) {
            const char a = hay[i + j];
            const char b = needle[j];
            const char left = a >= 'A' && a <= 'Z' ? static_cast<char>(a - 'A' + 'a') : a;
            const char right = b >= 'A' && b <= 'Z' ? static_cast<char>(b - 'A' + 'a') : b;
            if (left != right) {
                match = false;
                break;
            }
        }
        if (match)
            return true;
    }
    return false;
}

bool stylesheet_ok(std::string_view bytes);

bool name_char(char ch) {
    return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') ||
           ch == '-' || ch == '_' || ch == ':';
}

bool markup_ok(std::string_view bytes) {
    if (bytes.find('\0') != bytes.npos)
        return false;
    std::vector<std::string> ids;
    std::string_view rest = bytes;
    while (!rest.empty()) {
        if (rest.size() >= 4 && rest.substr(0, 4) == "<!--") {
            const auto end = rest.find("-->");
            if (end == rest.npos)
                return false;
            rest.remove_prefix(end + 3);
            continue;
        }
        if (rest.front() != '<') {
            rest.remove_prefix(1);
            continue;
        }
        rest.remove_prefix(1);
        if (rest.empty())
            return false;
        const bool closing = rest.front() == '/';
        if (closing)
            rest.remove_prefix(1);
        if (rest.empty() || rest.front() == '!' || rest.front() == '?') {
            const auto end = rest.find('>');
            if (end == rest.npos)
                return false;
            rest.remove_prefix(end + 1);
            continue;
        }
        std::size_t name_len = 0;
        while (name_len < rest.size() && name_char(rest[name_len]))
            ++name_len;
        if (name_len == 0)
            return false;
        const auto tag = rest.substr(0, name_len);
        if (contains_ci(tag, "script") || contains_ci(tag, "iframe") || contains_ci(tag, "object"))
            return false;
        rest.remove_prefix(name_len);
        if (closing) {
            const auto end = rest.find('>');
            if (end == rest.npos)
                return false;
            rest.remove_prefix(end + 1);
            continue;
        }
        while (!rest.empty() && rest.front() != '>') {
            while (!rest.empty() && (rest.front() == ' ' || rest.front() == '\t' || rest.front() == '\n' ||
                                    rest.front() == '\r' || rest.front() == '/'))
                rest.remove_prefix(1);
            if (rest.empty() || rest.front() == '>')
                break;
            std::size_t attr_len = 0;
            while (attr_len < rest.size() && name_char(rest[attr_len]))
                ++attr_len;
            if (attr_len == 0)
                return false;
            const auto attr = rest.substr(0, attr_len);
            rest.remove_prefix(attr_len);
            while (!rest.empty() && (rest.front() == ' ' || rest.front() == '\t'))
                rest.remove_prefix(1);
            std::string_view value;
            if (!rest.empty() && rest.front() == '=') {
                rest.remove_prefix(1);
                while (!rest.empty() && (rest.front() == ' ' || rest.front() == '\t'))
                    rest.remove_prefix(1);
                if (rest.empty() || (rest.front() != '"' && rest.front() != '\''))
                    return false;
                const char quote = rest.front();
                rest.remove_prefix(1);
                const auto end = rest.find(quote);
                if (end == rest.npos)
                    return false;
                value = rest.substr(0, end);
                rest.remove_prefix(end + 1);
            }
            if (attr.size() > 2 && (attr[0] == 'o' || attr[0] == 'O') &&
                (attr[1] == 'n' || attr[1] == 'N'))
                return false;
            if (attr == "data-event" || contains_ci(value, "javascript:"))
                return false;
            if (attr == "id") {
                if (value.empty())
                    return false;
                if (std::find(ids.begin(), ids.end(), value) != ids.end())
                    return false;
                ids.emplace_back(value);
            }
            if ((attr == "src" || attr == "href") && !asset_name_ok(value))
                return false;
            if (attr == "style" && (contains_ci(value, "url(") || value.find('/') != value.npos))
                return false;
        }
        if (rest.empty() || rest.front() != '>')
            return false;
        rest.remove_prefix(1);
        if (tag == "style") {
            const auto end = bytes.find("</style>", static_cast<std::size_t>(rest.data() - bytes.data()));
            if (end == rest.npos)
                return false;
            const auto css = bytes.substr(static_cast<std::size_t>(rest.data() - bytes.data()),
                                          end - static_cast<std::size_t>(rest.data() - bytes.data()));
            if (!stylesheet_ok(css))
                return false;
            rest = bytes.substr(end + 8);
        }
    }
    for (const char* id : kRequiredIds) {
        if (std::find(ids.begin(), ids.end(), id) == ids.end())
            return false;
    }
    return true;
}

bool stylesheet_ok(std::string_view bytes) {
    if (bytes.find('\0') != bytes.npos || contains_ci(bytes, "@import") ||
        contains_ci(bytes, "javascript:") || contains_ci(bytes, "expression("))
        return false;
    std::string_view rest = bytes;
    while (!rest.empty()) {
        std::size_t at = rest.npos;
        for (std::size_t i = 0; i + 4 <= rest.size(); ++i) {
            const char u = rest[i];
            const char r = rest[i + 1];
            const char l = rest[i + 2];
            if ((u == 'u' || u == 'U') && (r == 'r' || r == 'R') && (l == 'l' || l == 'L') &&
                rest[i + 3] == '(') {
                at = i;
                break;
            }
        }
        if (at == rest.npos)
            break;
        rest.remove_prefix(at + 4);
        while (!rest.empty() && (rest.front() == ' ' || rest.front() == '\'' || rest.front() == '"'))
            rest.remove_prefix(1);
        std::size_t end = 0;
        while (end < rest.size() && rest[end] != ')' && rest[end] != '\'' && rest[end] != '"' &&
               rest[end] != ' ')
            ++end;
        if (!asset_name_ok(rest.substr(0, end)))
            return false;
        rest.remove_prefix(end);
    }
    return true;
}

struct LoadedTheme {
    ThemeInfo info;
    Tokens tokens{};
    std::string root;
    std::string document;
    std::string stylesheet;
};

bool load_layout(int dir, const ThemeInfo& info, const LoadedTheme& fallback, LoadedTheme& theme,
                 std::string* error) {
    const auto fail = [&](const char* reason) {
        if (error)
            *error = reason;
        return false;
    };
    std::string document;
    std::string stylesheet;
    const auto rml = read_resource(dir, "shell.rml", document, kMaxDocument);
    const auto rcss = read_resource(dir, "shell.rcss", stylesheet, kMaxStylesheet);
    const bool custom = info.layout == "custom" || rml == TextRead::Ok || rcss == TextRead::Ok;
    if (!custom) {
        theme.document = fallback.document;
        theme.stylesheet = fallback.stylesheet;
        theme.root = fallback.root;
        return true;
    }
    if (rml != TextRead::Ok || !markup_ok(document))
        return fail("invalid theme document");
    if (rcss != TextRead::Ok || !stylesheet_ok(stylesheet))
        return fail("invalid theme stylesheet");
    theme.document = std::move(document);
    theme.stylesheet = std::move(stylesheet);
    return true;
}

bool load_theme(int dir, std::string_view id, const std::string& root, const LoadedTheme* fallback,
                LoadedTheme& theme, std::string* error) {
    const auto fail = [&](const char* reason) {
        if (error)
            *error = reason;
        return false;
    };
    if (dir < 0)
        return fail("theme directory unavailable");
    std::string bytes;
    if (read_resource(dir, "theme.manifest", bytes, kMaxBytes) != TextRead::Ok ||
        !parse_manifest(bytes, id, theme.info))
        return fail("invalid or incompatible theme manifest");
    const auto read = read_resource(dir, "tokens.rcss", bytes, kMaxBytes);
    Tokens overrides;
    if (read != TextRead::Absent && (read != TextRead::Ok || !parse_tokens(bytes, overrides)))
        return fail("invalid theme tokens");
    for (std::size_t i = 0; i < theme.tokens.size(); ++i) {
        if (!overrides[i].empty())
            theme.tokens[i] = std::move(overrides[i]);
        if (theme.tokens[i].empty())
            return fail("incomplete default theme tokens");
    }
    if (!contrast_ok(theme.tokens))
        return fail("theme colors have insufficient contrast");
    theme.root = root;
    if (fallback == nullptr) {
        if (read_resource(dir, "shell.rml", theme.document, kMaxDocument) != TextRead::Ok ||
            !markup_ok(theme.document))
            return fail("invalid default theme document");
        if (read_resource(dir, "shell.rcss", theme.stylesheet, kMaxStylesheet) != TextRead::Ok ||
            !stylesheet_ok(theme.stylesheet))
            return fail("invalid default theme stylesheet");
        return true;
    }
    return load_layout(dir, theme.info, *fallback, theme, error);
}

void assign_theme(ShellTheme& out, LoadedTheme in) {
    out.adopt(std::move(in.info), std::move(in.tokens), std::move(in.root), std::move(in.document),
              std::move(in.stylesheet));
}

LoadedTheme snapshot(const ShellTheme& theme) {
    LoadedTheme out;
    out.info = theme.info();
    out.root = theme.root();
    out.document = theme.document();
    out.stylesheet = theme.stylesheet();
    return out;
}

Tokens palette_tokens(std::initializer_list<const char*> values) {
    Tokens tokens;
    std::size_t i = 0;
    for (const char* value : values)
        tokens[i++] = value;
    return tokens;
}

const Tokens& night_tokens() {
    static const Tokens tokens = palette_tokens(
        {"#7aa2f7", "#1a1b26", "#c0caf5", "#c0caf5", "#16161e", "#f7768e", "#16161e", "#9aa5ce",
         "#243056", "#565f89", "#3b4261", "#3b2a32", "#f7768e", "#1f2335", "#414868", "5px", "12px",
         "9px"});
    return tokens;
}

const Tokens& paper_tokens() {
    static const Tokens tokens = palette_tokens(
        {"#b45309", "#efe6d6", "#2b2a28", "#2b2a28", "#fff8ee", "#9b2c1a", "#f7f3ea", "#5c584f",
         "#f0d3b0", "#8a8478", "#d9d0c1", "#f3d2c4", "#7a2416", "#fffaf2", "#cfc4b2", "5px", "12px",
         "9px"});
    return tokens;
}

}  // namespace

const char* const* theme_required_ids(std::size_t* count) {
    if (count)
        *count = std::size(kRequiredIds);
    return kRequiredIds;
}

const char* theme_color_key(ThemeColor role) {
    const auto index = static_cast<std::size_t>(role);
    return index < static_cast<std::size_t>(ThemeColor::Count) ? kTokenNames[index] + 2 : "";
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

void ShellTheme::adopt(ThemeInfo info, std::array<std::string, 18> tokens, std::string root,
                       std::string document, std::string stylesheet) {
    info_ = std::move(info);
    tokens_ = std::move(tokens);
    root_ = std::move(root);
    document_ = std::move(document);
    stylesheet_ = std::move(stylesheet);
}

ThemeColors ShellTheme::colors() const {
    ThemeColors result;
    std::copy_n(tokens_.begin(), result.size(), result.begin());
    return result;
}

bool ShellTheme::apply(Rml::Element& body, const ShellTheme* palette, const ThemeColors* custom) const {
    if (info_.api != kThemeApi || (palette && palette->info_.api != kThemeApi))
        return false;
    body.SetClass("compact-theme", info_.layout == "compact");
    body.SetClass("theme-gamepad-badge", info_.badge == "gamepad");
    body.SetClass("custom-theme", info_.layout == "custom");
    Tokens effective = tokens_;
    if (palette)
        std::copy_n(palette->tokens_.begin(), kColorTokens, effective.begin());
    bool accepted = true;
    if (custom) {
        Tokens candidate = effective;
        for (std::size_t i = 0; i < custom->size(); ++i) {
            if ((*custom)[i].empty())
                continue;
            if (!theme_color_ok((*custom)[i])) {
                accepted = false;
                break;
            }
            candidate[i] = (*custom)[i];
        }
        accepted = accepted && contrast_ok(candidate);
        if (accepted)
            effective = std::move(candidate);
    }
    for (std::size_t i = 0; i < effective.size(); ++i) {
        const Rml::Property* current = body.GetLocalProperty(kTokenNames[i]);
        if ((!current || current->Get<Rml::String>() != effective[i]) && !body.SetProperty(kTokenNames[i], effective[i]))
            accepted = false;
    }
    return accepted;
}

bool ShellTheme::custom_ok(const ThemeColors& custom) const {
    Tokens candidate = tokens_;
    for (std::size_t i = 0; i < custom.size(); ++i) {
        if (custom[i].empty())
            continue;
        if (!theme_color_ok(custom[i]))
            return false;
        candidate[i] = custom[i];
    }
    return contrast_ok(candidate);
}

ThemeLoader::ThemeLoader(std::string builtin_dir, std::string installed_root)
    : builtin_dir_(std::move(builtin_dir)), installed_root_(std::move(installed_root)) {}

bool ThemeLoader::load_default(std::string* error) {
    if (error)
        error->clear();
    const Fd dir(open_root(builtin_dir_));
    LoadedTheme candidate;
    if (!load_theme(dir.get(), kDefaultThemeId, builtin_dir_, nullptr, candidate, error))
        return false;
    assign_theme(default_, std::move(candidate));
    return true;
}

ShellTheme ThemeLoader::resolve(std::string_view id, std::string* error) const {
    if (error)
        error->clear();
    if (default_.info_.api != kThemeApi) {
        if (error)
            *error = "default theme not loaded";
        return default_;
    }
    if (id == kDefaultThemeId)
        return default_;
    if (!theme_id_ok(id)) {
        if (error)
            *error = "invalid theme id";
        return default_;
    }
    const Fd root(open_root(installed_root_));
    if (root.get() < 0) {
        if (error)
            *error = "installed theme root unavailable";
        return default_;
    }
    const Fd dir(open_theme(root.get(), std::string(id)));
    LoadedTheme candidate;
    candidate.tokens = default_.tokens_;
    const LoadedTheme fallback = snapshot(default_);
    candidate.tokens = default_.tokens_;
    const std::string theme_root = installed_root_ + "/" + std::string(id);
    if (!load_theme(dir.get(), id, theme_root, &fallback, candidate, error))
        return default_;
    ShellTheme theme;
    assign_theme(theme, std::move(candidate));
    return theme;
}

std::vector<ThemeInfo> ThemeLoader::themes() const {
    if (default_.info_.api != kThemeApi)
        return {};
    std::vector<ThemeInfo> result{default_.info_};
    Fd root(open_root(installed_root_));
    if (root.get() < 0)
        return result;
    DIR* stream = fdopendir(root.get());
    if (!stream)
        return result;
    const int root_fd = root.release();
    int count = 0;
    for (;;) {
        errno = 0;
        const auto* entry = readdir(stream);
        if (!entry) {
            if (errno != 0)
                result.resize(1);
            break;
        }
        const std::string id(entry->d_name);
        if (id == "." || id == "..")
            continue;
        if (++count > kMaxDirectoryEntries) {
            result.resize(1);
            break;
        }
        if (!theme_id_ok(id) || id == kDefaultThemeId)
            continue;
        const Fd dir(open_theme(root_fd, id));
        LoadedTheme theme;
        theme.tokens = default_.tokens_;
        const LoadedTheme fallback = snapshot(default_);
        theme.tokens = default_.tokens_;
        if (load_theme(dir.get(), id, installed_root_ + "/" + id, &fallback, theme, nullptr))
            result.push_back(std::move(theme.info));
    }
    closedir(stream);
    std::sort(result.begin() + 1, result.end(), [](const ThemeInfo& a, const ThemeInfo& b) { return a.id < b.id; });
    return result;
}

const ShellTheme* named_palette(std::string_view id) {
    static ShellTheme night;
    static ShellTheme paper;
    static const bool ready = [] {
        ThemeInfo night_info;
        night_info.id = "night";
        night_info.name = "Night";
        night_info.author = "Zlyme contributors";
        night_info.license = "MIT";
        night_info.api = kThemeApi;
        night.adopt(night_info, night_tokens(), {}, {}, {});
        ThemeInfo paper_info = night_info;
        paper_info.id = "paper";
        paper_info.name = "Paper";
        paper.adopt(paper_info, paper_tokens(), {}, {}, {});
        return contrast_ok(night_tokens()) && contrast_ok(paper_tokens());
    }();
    if (!ready)
        return nullptr;
    if (id == "night")
        return &night;
    if (id == "paper")
        return &paper;
    return nullptr;
}

const char* named_palette_label(std::string_view id) {
    if (id == "night")
        return "Night";
    if (id == "paper")
        return "Paper";
    return "";
}

struct ThemeFiles::Impl : Rml::FileInterface {
    std::string builtin;
    std::string active;
    struct OpenFile {
        int fd = -1;
    };

    explicit Impl(std::string builtin_dir, std::string active_dir)
        : builtin(std::move(builtin_dir)), active(std::move(active_dir)) {}

    static std::string basename(const Rml::String& path) {
        const auto slash = path.find_last_of('/');
        return slash == Rml::String::npos ? path : path.substr(slash + 1);
    }

    static bool artwork_path_ok(const Rml::String& path) {
        if (path.size() < 5 || path.front() != '/' || path.find("/.config/") != Rml::String::npos)
            return false;
        const auto dot = path.find_last_of('.');
        if (dot == Rml::String::npos)
            return false;
        const auto ext = path.substr(dot);
        return ext == ".png" || ext == ".jpg" || ext == ".jpeg";
    }

    int open_in(const std::string& root, const std::string& name) const {
        if (root.empty() || !asset_name_ok(name))
            return -1;
        const Fd dir(open_root(root));
        if (dir.get() < 0)
            return -1;
        struct stat entry {};
        const bool font = name.size() > 4 && name.compare(name.size() - 4, 4, ".ttf") == 0;
        const off_t cap = font ? 2 * 1024 * 1024 : static_cast<off_t>(kMaxStylesheet);
        if (fstatat(dir.get(), name.c_str(), &entry, AT_SYMLINK_NOFOLLOW) != 0 ||
            !S_ISREG(entry.st_mode) || entry.st_nlink != 1 || entry.st_size < 0 ||
            entry.st_size > cap)
            return -1;
        const int fd = openat(dir.get(), name.c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
        if (fd < 0)
            return -1;
        struct stat opened {};
        if (fstat(fd, &opened) != 0 || opened.st_ino != entry.st_ino || opened.st_dev != entry.st_dev) {
            close(fd);
            return -1;
        }
        return fd;
    }

    Rml::FileHandle Open(const Rml::String& path) override {
        if (path.find("..") != Rml::String::npos || path.find('\0') != Rml::String::npos)
            return 0;
        int fd = -1;
        const std::string name = basename(path);
        const bool under_theme = (!active.empty() && path.compare(0, active.size(), active) == 0) ||
                                 (!builtin.empty() && path.compare(0, builtin.size(), builtin) == 0) ||
                                 path.find('/') == Rml::String::npos;
        if (under_theme) {
            fd = open_in(active, name);
            if (fd < 0)
                fd = open_in(builtin, name);
        } else if (artwork_path_ok(path)) {
            fd = open(path.c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
            if (fd >= 0) {
                struct stat opened {};
                if (fstat(fd, &opened) != 0 || !S_ISREG(opened.st_mode) || opened.st_nlink != 1) {
                    close(fd);
                    fd = -1;
                }
            }
        }
        if (fd < 0)
            return 0;
        auto* file = new OpenFile{fd};
        return reinterpret_cast<Rml::FileHandle>(file);
    }

    void Close(Rml::FileHandle handle) override {
        auto* file = reinterpret_cast<OpenFile*>(handle);
        if (!file)
            return;
        if (file->fd >= 0)
            close(file->fd);
        delete file;
    }

    size_t Read(void* buffer, size_t size, Rml::FileHandle handle) override {
        auto* file = reinterpret_cast<OpenFile*>(handle);
        if (!file || file->fd < 0)
            return 0;
        const ssize_t count = read(file->fd, buffer, size);
        return count < 0 ? 0 : static_cast<size_t>(count);
    }

    bool Seek(Rml::FileHandle handle, long offset, int origin) override {
        auto* file = reinterpret_cast<OpenFile*>(handle);
        return file && file->fd >= 0 && lseek(file->fd, offset, origin) >= 0;
    }

    size_t Tell(Rml::FileHandle handle) override {
        auto* file = reinterpret_cast<OpenFile*>(handle);
        if (!file || file->fd < 0)
            return 0;
        const off_t at = lseek(file->fd, 0, SEEK_CUR);
        return at < 0 ? 0 : static_cast<size_t>(at);
    }
};

ThemeFiles::ThemeFiles(std::string builtin, std::string active)
    : impl_(new Impl(std::move(builtin), std::move(active))) {}

ThemeFiles::~ThemeFiles() { delete impl_; }

void ThemeFiles::set_active(std::string active) { impl_->active = std::move(active); }

Rml::FileInterface& ThemeFiles::interface() { return *impl_; }

}  // namespace zlyme
