#pragma once

#include <string>
#include <vector>

namespace zlyme {

inline constexpr char kShellPrefsPath[] = "/storage/.config/zlyme-ui/shell.conf";

enum class ShellPrefsStatus { Absent, Ready, Invalid, Newer, Unreadable };

struct ShellPrefs {
    bool show_clock = true;
    bool clock_24h = true;
    bool haptics = true;
    bool show_empty = false;
    int screen_timeout = 0;
    int suspend_timeout = 0;
    bool keep_awake_usb = true;
    bool notify_save = true;
    bool notify_load = true;
    bool notify_shot = true;
    std::vector<std::string> unknown;
};

struct ShellPrefsFile {
    ShellPrefsStatus status = ShellPrefsStatus::Absent;
    ShellPrefs value;
};

ShellPrefsFile load_shell_prefs_file(const std::string& path = kShellPrefsPath);
ShellPrefs load_shell_prefs(const std::string& path = kShellPrefsPath);
bool save_shell_prefs(const ShellPrefs& prefs, const std::string& path = kShellPrefsPath);
bool update_shell_pref(const std::string& key, const std::string& value, const std::string& path = kShellPrefsPath);

}  // namespace zlyme
