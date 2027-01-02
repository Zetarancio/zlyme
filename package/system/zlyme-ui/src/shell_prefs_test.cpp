#include "shell_prefs.h"

#include <cstdio>
#include <fstream>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "shell-prefs: %s\n", msg);
        fails += 1;
    }
}

static void write_file(const std::string& path, const std::string& body) {
    std::ofstream out(path);
    out << body;
}

int main() {
    char dir[] = "/tmp/zlyme-shell-prefs-XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string path = std::string(dir) + "/shell.conf";

    expect(zlyme::load_shell_prefs_file(path).status == zlyme::ShellPrefsStatus::Absent, "missing file was not absent");

    auto fresh = zlyme::load_shell_prefs_file(path);
    expect(fresh.status == zlyme::ShellPrefsStatus::Absent && fresh.value.screen_timeout == 120 &&
               fresh.value.suspend_timeout == 600,
           "a fresh configuration did not use the 120 and 600 second defaults");
    expect(zlyme::update_shell_pref("clock", "0", path), "first field update failed");
    fresh = zlyme::load_shell_prefs_file(path);
    expect(fresh.value.screen_timeout == 120 && fresh.value.suspend_timeout == 600,
           "the first saved field lost the timeout defaults");
    write_file(path, "zlyme-shell 1\nclock=1\nend\n");
    fresh = zlyme::load_shell_prefs_file(path);
    expect(fresh.value.screen_timeout == 0 && fresh.value.suspend_timeout == 0,
           "an existing file without timeouts stopped being Never");
    write_file(path, "zlyme-shell 1\nscreen_timeout=0\nsuspend_timeout=0\nend\n");
    expect(zlyme::update_shell_pref("clock", "0", path), "field update beside Never failed");
    fresh = zlyme::load_shell_prefs_file(path);
    expect(fresh.value.screen_timeout == 0 && fresh.value.suspend_timeout == 0, "a saved Never was not kept");
    unlink(path.c_str());

    zlyme::ShellPrefs prefs;
    prefs.show_empty = true;
    prefs.unknown = {"future_flag=keep"};
    expect(zlyme::save_shell_prefs(prefs, path), "valid save failed");
    auto loaded = zlyme::load_shell_prefs_file(path);
    expect(loaded.status == zlyme::ShellPrefsStatus::Ready && loaded.value.show_empty, "saved prefs were not read");
    expect(loaded.value.unknown.size() == 1 && loaded.value.unknown[0] == "future_flag=keep", "unknown key was dropped");

    write_file(path, "zlyme-shell 1\nclock=1\nclock=0\nend\n");
    expect(zlyme::load_shell_prefs_file(path).status == zlyme::ShellPrefsStatus::Invalid, "duplicate key was accepted");
    expect(!zlyme::save_shell_prefs(prefs, path), "duplicate file was overwritten");

    write_file(path, "zlyme-shell 1\nscreen_timeout=12x\nend\n");
    expect(zlyme::load_shell_prefs_file(path).status == zlyme::ShellPrefsStatus::Invalid, "malformed timeout was accepted");

    write_file(path, "zlyme-shell 2\nclock=1\nend\n");
    expect(zlyme::load_shell_prefs_file(path).status == zlyme::ShellPrefsStatus::Newer, "future schema was not read-only");
    expect(!zlyme::save_shell_prefs(prefs, path), "future schema was overwritten");

    write_file(path, "zlyme-shell 1\nclock=maybe\nend\n");
    expect(zlyme::load_shell_prefs_file(path).status == zlyme::ShellPrefsStatus::Invalid, "malformed bool was accepted");

    write_file(path, "zlyme-shell 1\nclock=1\nsuspend_timeout=60\nkeep_awake_usb=0\nend\n");
    loaded = zlyme::load_shell_prefs_file(path);
    expect(loaded.status == zlyme::ShellPrefsStatus::Ready && loaded.value.suspend_timeout == 60 &&
               !loaded.value.keep_awake_usb,
           "suspend timeout or USB keep-awake was not read");
    write_file(path, "zlyme-shell 1\nclock=1\nend\n");
    loaded = zlyme::load_shell_prefs_file(path);
    expect(loaded.status == zlyme::ShellPrefsStatus::Ready && loaded.value.keep_awake_usb,
           "missing USB keep-awake did not keep the default");

    write_file(path, "zlyme-shell 1\nclock=1\nfuture_flag=keep\nend\n");
    expect(!zlyme::update_shell_pref("clock", "maybe", path), "malformed bool was written");
    expect(zlyme::update_shell_pref("clock", "0", path), "field update failed");
    loaded = zlyme::load_shell_prefs_file(path);
    expect(loaded.status == zlyme::ShellPrefsStatus::Ready && !loaded.value.show_clock, "field update did not apply");
    expect(loaded.value.unknown.size() == 1 && loaded.value.unknown[0] == "future_flag=keep",
           "field update dropped an unknown key");

    unlink(path.c_str());
    rmdir(dir);
    if (fails)
        return 1;
    std::printf("shell prefs ok\n");
    return 0;
}
