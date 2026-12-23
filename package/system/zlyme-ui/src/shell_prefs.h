#pragma once

#include <string>

namespace zlyme {

inline constexpr char kShellPrefsPath[] = "/storage/.config/zlyme-ui/shell.conf";

struct ShellPrefs {
    bool show_clock = true;
    bool clock_24h = true;
    bool haptics = true;
    bool show_empty = false;
    int screen_timeout = 0;
    int suspend_timeout = 0;
    bool notify_save = true;
    bool notify_load = true;
    bool notify_shot = true;
};

ShellPrefs load_shell_prefs(const std::string& path = kShellPrefsPath);
bool save_shell_prefs(const ShellPrefs& prefs, const std::string& path = kShellPrefsPath);

}  // namespace zlyme
