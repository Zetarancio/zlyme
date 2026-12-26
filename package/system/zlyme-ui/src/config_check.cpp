#include "prefs.h"
#include "recents.h"
#include "shell_appearance.h"
#include "shell_prefs.h"

#include <cstdio>
#include <cstring>
#include <string>

int main(int argc, char** argv) {
    if (argc == 5 && (std::strcmp(argv[1], "merge-prefs") == 0 || std::strcmp(argv[1], "merge-recents") == 0)) {
        std::string error;
        const bool ok = std::strcmp(argv[1], "merge-prefs") == 0
                            ? zlyme::merge_prefs_files(argv[2], argv[3], argv[4], &error)
                            : zlyme::merge_recents_files(argv[2], argv[3], argv[4], &error);
        if (!ok) {
            std::fprintf(stderr, "%s\n", error.c_str());
            return 1;
        }
        return 0;
    }
    if (argc != 3) {
        std::fprintf(stderr, "usage: zlyme-config-check KIND PATH\n");
        return 2;
    }
    const std::string kind = argv[1];
    const std::string path = argv[2];
    if (kind == "shell") {
        const auto file = zlyme::load_shell_prefs_file(path);
        return file.status == zlyme::ShellPrefsStatus::Ready ? 0 : 1;
    }
    if (kind == "appearance") {
        zlyme::ShellAppearanceStore store(path);
        const auto file = store.load();
        return file.status == zlyme::AppearanceStatus::Ready ? 0 : 1;
    }
    if (kind == "prefs") {
        const auto file = zlyme::load_prefs(path);
        return file.status == zlyme::PrefsStatus::Ready ? 0 : 1;
    }
    if (kind == "recents") {
        const auto file = zlyme::load_recents(path);
        return file.status == zlyme::RecentsStatus::Ready ? 0 : 1;
    }
    std::fprintf(stderr, "unknown kind\n");
    return 2;
}
