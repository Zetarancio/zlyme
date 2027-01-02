#include "shell_prefs.h"

#include "text_store.h"

#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

#include <cstdlib>
#include <set>
#include <sstream>

namespace zlyme {
namespace {

constexpr int kSchema = 1;
constexpr std::size_t kMaxFile = 64 * 1024;

std::string prefs_path(const std::string& path) {
    if (path == kShellPrefsPath) {
        const char* env = std::getenv("ZLYME_UI_SHELL_PREFS");
        if (env != nullptr && env[0] != '\0')
            return env;
    }
    return path;
}

bool parse_bool(const std::string& value, bool* out) {
    if (value == "1") {
        *out = true;
        return true;
    }
    if (value == "0") {
        *out = false;
        return true;
    }
    return false;
}

bool parse_timeout(const std::string& value, int* out) {
    if (value.empty() || value.size() > 3)
        return false;
    int number = 0;
    for (char ch : value) {
        if (ch < '0' || ch > '9')
            return false;
        number = number * 10 + (ch - '0');
    }
    if (number > 600)
        return false;
    *out = number;
    return true;
}

bool known_key(const std::string& key) {
    return key == "clock" || key == "clock_24h" || key == "haptics" || key == "show_empty" ||
           key == "screen_timeout" || key == "suspend_timeout" || key == "keep_awake_usb" ||
           key == "notify_save" || key == "notify_load" || key == "notify_shot";
}

ShellPrefsFile marked(ShellPrefsStatus status) {
    ShellPrefsFile file;
    file.status = status;
    return file;
}

ShellPrefsFile parse_prefs(const std::string& body) {
    if (body.size() > kMaxFile || body.find('\0') != std::string::npos || body.find('\r') != std::string::npos)
        return marked(ShellPrefsStatus::Invalid);
    if (!text_utf8_ok(body))
        return marked(ShellPrefsStatus::Invalid);
    if (body.empty() || body.back() != '\n')
        return marked(ShellPrefsStatus::Invalid);
    const auto header = body.find('\n');
    if (header > 1024)
        return marked(ShellPrefsStatus::Invalid);
    const int schema = text_schema_of(body.substr(0, header), "zlyme-shell ");
    if (schema > kSchema)
        return marked(ShellPrefsStatus::Newer);
    if (schema != kSchema)
        return marked(ShellPrefsStatus::Invalid);
    ShellPrefsFile file;
    // A file written before these keys existed ran with both timeouts off.
    file.value.screen_timeout = 0;
    file.value.suspend_timeout = 0;
    file.status = ShellPrefsStatus::Invalid;
    std::set<std::string> seen;
    bool ended = false;
    std::size_t at = header + 1;
    while (at < body.size()) {
        const auto nl = body.find('\n', at);
        if (nl == std::string::npos)
            return marked(ShellPrefsStatus::Invalid);
        const std::string line = body.substr(at, nl - at);
        at = nl + 1;
        if (line.size() > 1024)
            return marked(ShellPrefsStatus::Invalid);
        if (ended)
            return marked(ShellPrefsStatus::Invalid);
        if (line == "end") {
            ended = true;
            continue;
        }
        const auto eq = line.find('=');
        if (eq == std::string::npos || eq == 0)
            return marked(ShellPrefsStatus::Invalid);
        const std::string key = line.substr(0, eq);
        const std::string value = line.substr(eq + 1);
        if (!seen.insert(key).second)
            return marked(ShellPrefsStatus::Invalid);
        if (key == "clock" && !parse_bool(value, &file.value.show_clock))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "clock_24h" && !parse_bool(value, &file.value.clock_24h))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "haptics" && !parse_bool(value, &file.value.haptics))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "show_empty" && !parse_bool(value, &file.value.show_empty))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "screen_timeout" && !parse_timeout(value, &file.value.screen_timeout))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "suspend_timeout" && !parse_timeout(value, &file.value.suspend_timeout))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "keep_awake_usb" && !parse_bool(value, &file.value.keep_awake_usb))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "notify_save" && !parse_bool(value, &file.value.notify_save))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "notify_load" && !parse_bool(value, &file.value.notify_load))
            return marked(ShellPrefsStatus::Invalid);
        else if (key == "notify_shot" && !parse_bool(value, &file.value.notify_shot))
            return marked(ShellPrefsStatus::Invalid);
        else if (!known_key(key))
            file.value.unknown.push_back(line);
    }
    if (!ended)
        return marked(ShellPrefsStatus::Invalid);
    file.status = ShellPrefsStatus::Ready;
    return file;
}

std::string encode(const ShellPrefs& prefs) {
    std::ostringstream out;
    out << "zlyme-shell 1\n"
        << "clock=" << (prefs.show_clock ? 1 : 0) << "\n"
        << "clock_24h=" << (prefs.clock_24h ? 1 : 0) << "\n"
        << "haptics=" << (prefs.haptics ? 1 : 0) << "\n"
        << "show_empty=" << (prefs.show_empty ? 1 : 0) << "\n"
        << "screen_timeout=" << prefs.screen_timeout << "\n"
        << "suspend_timeout=" << prefs.suspend_timeout << "\n"
        << "keep_awake_usb=" << (prefs.keep_awake_usb ? 1 : 0) << "\n"
        << "notify_save=" << (prefs.notify_save ? 1 : 0) << "\n"
        << "notify_load=" << (prefs.notify_load ? 1 : 0) << "\n"
        << "notify_shot=" << (prefs.notify_shot ? 1 : 0) << "\n";
    for (const auto& line : prefs.unknown)
        out << line << "\n";
    out << "end\n";
    return out.str();
}

int lock_file(const std::string& path) {
    const std::string lock = path + ".lock";
    const int fd = open(lock.c_str(), O_RDWR | O_CREAT, 0600);
    if (fd < 0)
        return -1;
    if (flock(fd, LOCK_EX) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

}  // namespace

ShellPrefsFile load_shell_prefs_file(const std::string& path) {
    const std::string use = prefs_path(path);
    std::string body;
    const TextRead got = read_regular(use, &body, kMaxFile);
    if (got == TextRead::Absent)
        return marked(ShellPrefsStatus::Absent);
    if (got == TextRead::Unreadable)
        return marked(ShellPrefsStatus::Unreadable);
    if (got != TextRead::Ok)
        return marked(ShellPrefsStatus::Invalid);
    return parse_prefs(body);
}

ShellPrefs load_shell_prefs(const std::string& path) {
    const ShellPrefsFile file = load_shell_prefs_file(path);
    if (file.status == ShellPrefsStatus::Ready || file.status == ShellPrefsStatus::Absent)
        return file.value;
    return ShellPrefs{};
}

bool save_shell_prefs(const ShellPrefs& prefs, const std::string& path) {
    const char* restore = std::getenv("ZLYME_CONFIG_RESTORE");
    if ((restore != nullptr && restore[0] != '\0') || access("/run/zlyme/config-restore", F_OK) == 0)
        return false;
    const std::string use = prefs_path(path);
    const int lock = lock_file(use);
    if (lock < 0)
        return false;
    const ShellPrefsFile live = load_shell_prefs_file(use);
    if (live.status == ShellPrefsStatus::Invalid || live.status == ShellPrefsStatus::Newer ||
        live.status == ShellPrefsStatus::Unreadable) {
        flock(lock, LOCK_UN);
        close(lock);
        return false;
    }
    ShellPrefs next = prefs;
    if (next.unknown.empty() && live.status == ShellPrefsStatus::Ready)
        next.unknown = live.value.unknown;
    std::string error;
    const TextResult published =
        publish_bytes(use, encode(next), ".shell.XXXXXX",
                      live.status == ShellPrefsStatus::Ready || live.status == ShellPrefsStatus::Absent, false,
                      false, nullptr, &error);
    flock(lock, LOCK_UN);
    close(lock);
    return published == TextResult::Published;
}

bool update_shell_pref(const std::string& key, const std::string& value, const std::string& path) {
    const char* restore = std::getenv("ZLYME_CONFIG_RESTORE");
    if ((restore != nullptr && restore[0] != '\0') || access("/run/zlyme/config-restore", F_OK) == 0)
        return false;
    const std::string use = prefs_path(path);
    const int lock = lock_file(use);
    if (lock < 0)
        return false;
    const ShellPrefsFile live = load_shell_prefs_file(use);
    if (live.status == ShellPrefsStatus::Invalid || live.status == ShellPrefsStatus::Newer ||
        live.status == ShellPrefsStatus::Unreadable) {
        flock(lock, LOCK_UN);
        close(lock);
        return false;
    }
    ShellPrefs next = live.status == ShellPrefsStatus::Ready ? live.value : ShellPrefs{};
    if (key == "clock" || key == "clock_24h" || key == "haptics" || key == "show_empty") {
        if (value != "0" && value != "1") {
            flock(lock, LOCK_UN);
            close(lock);
            return false;
        }
    }
    if (key == "clock")
        next.show_clock = value == "1";
    else if (key == "clock_24h")
        next.clock_24h = value == "1";
    else if (key == "haptics")
        next.haptics = value == "1";
    else if (key == "show_empty")
        next.show_empty = value == "1";
    else if (key == "screen_timeout") {
        int timeout = 0;
        if (!parse_timeout(value, &timeout)) {
            flock(lock, LOCK_UN);
            close(lock);
            return false;
        }
        next.screen_timeout = timeout;
    } else if (key == "suspend_timeout") {
        int timeout = 0;
        if (!parse_timeout(value, &timeout)) {
            flock(lock, LOCK_UN);
            close(lock);
            return false;
        }
        next.suspend_timeout = timeout;
    } else if (key == "keep_awake_usb") {
        if (value != "0" && value != "1") {
            flock(lock, LOCK_UN);
            close(lock);
            return false;
        }
        next.keep_awake_usb = value == "1";
    } else {
        flock(lock, LOCK_UN);
        close(lock);
        return false;
    }
    std::string error;
    const TextResult published =
        publish_bytes(use, encode(next), ".shell.XXXXXX",
                      live.status == ShellPrefsStatus::Ready || live.status == ShellPrefsStatus::Absent, false,
                      false, nullptr, &error);
    flock(lock, LOCK_UN);
    close(lock);
    return published == TextResult::Published;
}

}  // namespace zlyme
