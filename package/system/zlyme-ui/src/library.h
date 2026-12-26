#pragma once

#include <atomic>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace zlyme {

// Absent: the generation file is not there. Invalid: it is not the
// integer zlyme-storage publishes. Value includes a real zero.
// Busy: the publication lock was not taken, so the bytes were not read.
enum class GenerationKind { Absent, Invalid, Value, Busy };

// Missing: no sidecar file. Empty: the file has no rows. Malformed: a
// row is not one root and one id. Present: the rows were parsed.
// A repeated UUID is Present and the id is "ambiguous", not a second root.
enum class SidecarKind { Missing, Empty, Malformed, Present };

struct Publication {
    GenerationKind kind = GenerationKind::Absent;
    int generation = 0;
    bool registry_ok = false;
    std::string registry;
    SidecarKind sidecar = SidecarKind::Missing;
    // Bytes of library-volumes copied under the same lock as the registry.
    // Empty when the file is absent. A change here makes the publication different.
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
    // Library root that owns the collection file. The same name on
    // another card is a different collection.
    std::string owner;
    // UUID of that library. Empty, "-", and "ambiguous" are not durable.
    std::string owner_volume;
    // UUID of the resolved game. Empty when the line did not resolve.
    std::string volume_id;
    std::string library;
    std::string relative;
    std::string name;
    // Exact collection-file line, including an absolute or missing path.
    std::string line;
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

// Empty when the sidecar has no row, is missing, or is malformed.
// "-" when the publisher could not read an id.
// "ambiguous" when that UUID is used by more than one root.
std::string volume_id_of(const std::string& volumes_file, const std::string& library);
std::string volume_id_from(const Publication& publication, const std::string& library);

// systems_dir holds rom-dirs.txt and rom-exts.txt. A missing registry
// is not an empty card. Symlinks are not followed. The scan is stale
// when the registry bytes or the generation change before it returns.
LibraryView scan_libraries(const std::string& registry, const std::string& generation_file,
                           const std::string& systems_dir, std::atomic<bool>* cancel = nullptr,
                           bool show_empty = false);

int find_system(const LibraryView& view, const std::string& tag);

// Index among that system's games, or -1. A generation change restores
// the row only when the volume id is present, unique, and unchanged.
int find_game_row(const LibraryView& view, const std::string& tag, const std::string& library,
                  const std::string& relative, const std::string& volume_id, bool generation_changed);

// A unique filesystem UUID. Empty, "-", and "ambiguous" are not one.
bool durable_volume(const std::string& id);

// Bounded M3U read. The playlist path stays the game identity.
constexpr std::size_t kPlaylistMaxBytes = 64 * 1024;
constexpr std::size_t kPlaylistMaxLine = 1024;
constexpr int kPlaylistMaxExamine = 256;
constexpr int kPlaylistMaxShow = 4;

struct PlaylistView {
    std::vector<std::string> discs;
    bool truncated = false;
    bool unreadable = false;
    bool too_large = false;
    bool malformed = false;
};

// Validated M3U members for one playlist on its own library. A cue is
// not a playlist. Absolute paths, traversal, symlinks, missing targets,
// and a non-durable volume produce no entry. An oversized, unreadable,
// or malformed playlist yields no members and the matching flag.
PlaylistView playlist_view(const GameRow& game);

// Index within one collection, or -1. key distinguishes a resolved game
// from a missing line and includes that game's volume when it is durable.
// occurrence is the nth identical key, so repeated lines stay distinct.
// Same-name collections on another owner do not match. After a generation
// change, a path match without the same durable owner volume does not match.
int find_collection_entry(const LibraryView& view, const std::string& owner,
                          const std::string& collection, const std::string& key, int occurrence,
                          const std::string& owner_volume, bool generation_changed);
std::string collection_entry_key(const CollectionEntry& entry);

}  // namespace zlyme
