#include "library.h"

#include <dirent.h>
#include <sys/stat.h>

#include <fstream>
#include <sstream>

namespace zlyme {
namespace {

bool is_regular(const std::string& path) {
    struct stat st;
    if (stat(path.c_str(), &st) != 0)
        return false;
    return S_ISREG(st.st_mode);
}

bool is_dir(const std::string& path) {
    struct stat st;
    if (stat(path.c_str(), &st) != 0)
        return false;
    return S_ISDIR(st.st_mode);
}

int read_generation(const std::string& path) {
    std::ifstream in(path);
    if (!in)
        return 0;
    std::string line;
    if (!std::getline(in, line))
        return 0;
    if (line.empty() || line.size() > 10)
        return 0;
    int value = 0;
    for (char ch : line) {
        if (ch < '0' || ch > '9')
            return 0;
        value = value * 10 + (ch - '0');
    }
    if (value < 0 || value > 2147483647)
        return 0;
    return value;
}

void scan_system(const std::string& library, const std::string& folder, LibraryView* view) {
    const std::string dir = library + "/" + folder;
    DIR* handle = opendir(dir.c_str());
    if (handle == nullptr)
        return;
    view->systems.push_back(SystemRow{library, folder});
    while (dirent* ent = readdir(handle)) {
        const std::string name = ent->d_name;
        if (name.empty() || name[0] == '.')
            continue;
        const std::string path = dir + "/" + name;
        if (!is_regular(path))
            continue;
        view->games.push_back(GameRow{library, folder, name, path});
        view->empty = false;
    }
    closedir(handle);
}

void scan_root(const std::string& library, LibraryView* view) {
    for (const char* roms : {"Roms", "roms"}) {
        const std::string base = library + "/" + roms;
        if (!is_dir(base))
            continue;
        DIR* handle = opendir(base.c_str());
        if (handle == nullptr)
            continue;
        while (dirent* ent = readdir(handle)) {
            const std::string folder = ent->d_name;
            if (folder.empty() || folder[0] == '.')
                continue;
            const std::string path = base + "/" + folder;
            if (!is_dir(path))
                continue;
            scan_system(library, roms + std::string("/") + folder, view);
        }
        closedir(handle);
    }
}

}  // namespace

LibraryView scan_libraries(const std::string& registry, const std::string& generation_file) {
    LibraryView view;
    view.generation = read_generation(generation_file);
    std::ifstream in(registry);
    if (!in) {
        view.registry_ok = false;
        return view;
    }
    view.registry_ok = true;
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (line.empty())
            continue;
        scan_root(line, &view);
    }
    return view;
}

}  // namespace zlyme
