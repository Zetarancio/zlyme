#pragma once

#include <string>
#include <vector>

namespace zlyme {

// One system folder on one library root. The same title on two cards stays two rows.
struct SystemRow {
    std::string library;
    std::string folder;
};

// Identity is the library plus the path under that library, not the basename.
struct GameRow {
    std::string library;
    std::string folder;
    std::string name;
    std::string path;
};

struct LibraryView {
    bool registry_ok = false;
    bool empty = true;
    int generation = 0;
    std::vector<SystemRow> systems;
    std::vector<GameRow> games;
};

// registry is the mounted-library list. generation_file is bios-generation.
// Missing or unreadable registry is not an empty card.
LibraryView scan_libraries(const std::string& registry, const std::string& generation_file);

}  // namespace zlyme
