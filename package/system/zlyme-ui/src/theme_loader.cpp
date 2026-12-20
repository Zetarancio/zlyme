#include "theme_loader.h"

#include "text_store.h"

#include <RmlUi/Core/Element.h>

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <dirent.h>
#include <fcntl.h>
#include <iterator>
#include <sys/stat.h>
#include <unistd.h>
#include <utility>

namespace zlyme {
namespace {

constexpr int kThemeApi = 1;
constexpr std::size_t kMaxBytes = 4096;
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
    // Pin each directory before opening its child. Checking a resolved path
    // and subsequently reopening it by name would allow a replacement race.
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

TextRead read_resource(int dir, const char* name, std::string& bytes) {
    bytes.clear();
    struct stat entry {};
    if (fstatat(dir, name, &entry, AT_SYMLINK_NOFOLLOW) != 0)
        return errno == ENOENT ? TextRead::Absent : TextRead::Unreadable;
    if (!S_ISREG(entry.st_mode) || entry.st_nlink != 1 || entry.st_size <= 0 ||
        entry.st_size > static_cast<off_t>(kMaxBytes))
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
    char buffer[kMaxBytes + 1];
    std::size_t total = 0;
    while (total < sizeof buffer) {
        const ssize_t count = read(fd.get(), buffer + total, sizeof buffer - total);
        if (count < 0 && errno == EINTR)
            continue;
        if (count < 0)
            return TextRead::Unreadable;
        if (count == 0) {
            if (total == 0)
                return TextRead::Invalid;
            bytes.assign(buffer, total);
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
           (info.layout.empty() || info.layout == "classic" || info.layout == "compact") &&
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
    // Keep an installed palette from making core focus or recovery text
    // disappear. Preserve the supplied values or reject the combination.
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

bool load_theme(int dir, std::string_view id, ThemeInfo& info, Tokens& tokens, std::string* error) {
    const auto fail = [&](const char* reason) {
        if (error)
            *error = reason;
        return false;
    };
    if (dir < 0)
        return fail("theme directory unavailable");
    std::string bytes;
    if (read_resource(dir, "theme.manifest", bytes) != TextRead::Ok ||
        !parse_manifest(bytes, id, info))
        return fail("invalid or incompatible theme manifest");
    const auto read = read_resource(dir, "tokens.rcss", bytes);
    Tokens overrides;
    if (read != TextRead::Absent && (read != TextRead::Ok || !parse_tokens(bytes, overrides)))
        return fail("invalid theme tokens");
    for (std::size_t i = 0; i < tokens.size(); ++i) {
        if (!overrides[i].empty())
            tokens[i] = std::move(overrides[i]);
        if (tokens[i].empty())
            return fail("incomplete default theme tokens");
    }
    if (!contrast_ok(tokens))
        return fail("theme colors have insufficient contrast");
    return true;
}

}  // namespace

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

ThemeLoader::ThemeLoader(std::string builtin_dir, std::string installed_root)
    : builtin_dir_(std::move(builtin_dir)), installed_root_(std::move(installed_root)) {}

bool ThemeLoader::load_default(std::string* error) {
    if (error)
        error->clear();
    const Fd dir(open_root(builtin_dir_));
    ShellTheme candidate;
    if (!load_theme(dir.get(), kDefaultThemeId, candidate.info_, candidate.tokens_, error))
        return false;
    default_ = std::move(candidate);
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
    ShellTheme candidate;
    candidate.tokens_ = default_.tokens_;
    if (!load_theme(dir.get(), id, candidate.info_, candidate.tokens_, error))
        return default_;
    return candidate;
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
        ThemeInfo info;
        Tokens tokens = default_.tokens_;
        if (load_theme(dir.get(), id, info, tokens, nullptr))
            result.push_back(std::move(info));
    }
    closedir(stream);
    std::sort(result.begin() + 1, result.end(), [](const ThemeInfo& a, const ThemeInfo& b) { return a.id < b.id; });
    return result;
}

}  // namespace zlyme
