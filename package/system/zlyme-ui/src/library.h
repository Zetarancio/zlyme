#pragma once

#include <atomic>
#include <cstdint>
#include <string>
#include <vector>

namespace zlyme {

// Absent: the generation file is not there. Invalid: it is not the
// integer zlyme-storage publishes. Value includes a real zero.
enum class GenerationKind { Absent, Invalid, Value };

struct Publication {
    GenerationKind kind = GenerationKind::Absent;
    int generation = 0;
    bool registry_ok = false;
    std::string registry;
    // Bytes of library-volumes at the same moment. Empty when the file
    // is absent. A change here makes the publication different.
    std::string volumes;
};

// One logical system. Folders with the same tag share this row.
// Each game keeps its own library and path.
struct SystemRow {
    std::string tag;
    std::string title;
};

// library + relative is the path on the current mount. volume_id is the
// filesystem UUID from library-volumes when that id is unique. "-" and
// "ambiguous" are not durable identities. Size and mtime are not.
struct GameRow {
    std::string library;
    std::string relative;
    std::string tag;
    std::string name;
    std::string path;
    std::string distinction;
    std::string volume_id;
    std::uint64_t bytes = 0;
    std::int64_t mtime = 0;
};

// One line of a collection file, in file order. A missing or ambiguous
// path is not replaced with another game.
struct CollectionEntry {
    std::string collection;
    std::string library;
    std::string relative;
    std::string name;
    bool missing = false;
    bool ambiguous = false;
};

struct RootReport {
    std::string path;
    // ok, missing, unreadable, symlink, empty
    std::string state;
};

struct LibraryView {
    bool registry_ok = false;
    bool catalog_ok = false;
    bool empty = true;
    bool partial = false;
    bool stale = false;
    bool cancelled = false;
    GenerationKind generation_kind = GenerationKind::Absent;
    int generation = 0;
    Publication seen;
    std::vector<RootReport> roots;
    std::vector<SystemRow> systems;
    std::vector<GameRow> games;
    std::vector<CollectionEntry> collections;
};

Publication read_publication(const std::string& registry, const std::string& generation_file);
bool same_publication(const Publication& a, const Publication& b);

// Default is the library-volumes file beside the registry. ZLYME_LIBRARY_VOLUMES overrides it.
std::string library_volumes_path(const std::string& registry);

// Empty when the sidecar has no row. "-" when the publisher could not read an id.
// "ambiguous" when that UUID is used by more than one root.
std::string volume_id_of(const std::string& volumes_file, const std::string& library);

// systems_dir holds rom-dirs.txt and rom-exts.txt. A missing registry
// is not an empty card. Symlinks are not followed. The scan is stale
// when the registry bytes or the generation change before it returns.
LibraryView scan_libraries(const std::string& registry, const std::string& generation_file,
                           const std::string& systems_dir, std::atomic<bool>* cancel = nullptr);

int find_system(const LibraryView& view, const std::string& tag);

// Index among that system's games, or -1. A generation change restores
// the row only when the volume id is present, unique, and unchanged.
int find_game_row(const LibraryView& view, const std::string& tag, const std::string& library,
                  const std::string& relative, const std::string& volume_id, bool generation_changed);

}  // namespace zlyme
