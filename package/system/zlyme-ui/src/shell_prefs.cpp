#include "shell_prefs.h"

#include "text_store.h"

#include <cstdlib>
#include <sstream>

namespace zlyme {
namespace {

int bounded_timeout(int value) {
    if (value < 0)
        return 0;
    if (value > 600)
        return 600;
    return value;
}

bool parse_bool(const std::string& value, bool fallback) {
    if (value == "1" || value == "true" || value == "on")
        return true;
    if (value == "0" || value == "false" || value == "off")
        return false;
    return fallback;
}

}  // namespace

ShellPrefs load_shell_prefs(const std::string& path) {
    std::string use = path;
    if (path == kShellPrefsPath) {
        const char* env = std::getenv("ZLYME_UI_SHELL_PREFS");
        if (env != nullptr && env[0] != '\0')
            use = env;
    }
    ShellPrefs prefs;
    std::string body;
    if (read_regular(use, &body, 4096) != TextRead::Ok)
        return prefs;
    std::istringstream in(body);
    std::string line;
    if (!std::getline(in, line) || line != "zlyme-shell 1")
        return prefs;
    bool ended = false;
    while (std::getline(in, line)) {
        if (line == "end") {
            ended = true;
            break;
        }
        const auto eq = line.find('=');
        if (eq == std::string::npos)
            return ShellPrefs{};
        const std::string key = line.substr(0, eq);
        const std::string value = line.substr(eq + 1);
        if (key == "clock")
            prefs.show_clock = parse_bool(value, prefs.show_clock);
        else if (key == "clock_24h")
            prefs.clock_24h = parse_bool(value, prefs.clock_24h);
        else if (key == "haptics")
            prefs.haptics = parse_bool(value, prefs.haptics);
        else if (key == "show_empty")
            prefs.show_empty = parse_bool(value, prefs.show_empty);
        else if (key == "screen_timeout")
            prefs.screen_timeout = bounded_timeout(std::atoi(value.c_str()));
        else if (key == "suspend_timeout")
            prefs.suspend_timeout = bounded_timeout(std::atoi(value.c_str()));
        else if (key == "notify_save")
            prefs.notify_save = parse_bool(value, prefs.notify_save);
        else if (key == "notify_load")
            prefs.notify_load = parse_bool(value, prefs.notify_load);
        else if (key == "notify_shot")
            prefs.notify_shot = parse_bool(value, prefs.notify_shot);
    }
    return ended ? prefs : ShellPrefs{};
}

bool save_shell_prefs(const ShellPrefs& prefs, const std::string& path) {
    std::string use = path;
    if (path == kShellPrefsPath) {
        const char* env = std::getenv("ZLYME_UI_SHELL_PREFS");
        if (env != nullptr && env[0] != '\0')
            use = env;
    }
    std::ostringstream out;
    out << "zlyme-shell 1\n"
        << "clock=" << (prefs.show_clock ? 1 : 0) << "\n"
        << "clock_24h=" << (prefs.clock_24h ? 1 : 0) << "\n"
        << "haptics=" << (prefs.haptics ? 1 : 0) << "\n"
        << "show_empty=" << (prefs.show_empty ? 1 : 0) << "\n"
        << "screen_timeout=" << bounded_timeout(prefs.screen_timeout) << "\n"
        << "suspend_timeout=" << bounded_timeout(prefs.suspend_timeout) << "\n"
        << "notify_save=" << (prefs.notify_save ? 1 : 0) << "\n"
        << "notify_load=" << (prefs.notify_load ? 1 : 0) << "\n"
        << "notify_shot=" << (prefs.notify_shot ? 1 : 0) << "\n"
        << "end\n";
    std::string current;
    const TextRead live = read_regular(use, &current, 4096);
    std::string error;
    const TextResult published =
        publish_bytes(use, out.str(), use + ".tmp.", live == TextRead::Ok || live == TextRead::Absent,
                      live == TextRead::Unreadable, live == TextRead::Invalid, nullptr, &error);
    return published == TextResult::Published;
}

}  // namespace zlyme
