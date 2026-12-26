#include "library.h"

#include <dirent.h>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <fstream>
#include <map>
#include <utility>
#ifdef ZLYME_UI_HOST_TEST
#include <chrono>
#include <thread>
#endif

namespace zlyme {
namespace {

constexpr int kScanDepth = 8;

std::string lower_copy(std::string text) {
    for (char& ch : text)
        ch = static_cast<char>(std::tolower(static_cast<unsigned char>(ch)));
    return text;
}

bool hidden_name(const std::string& name) {
    if (name.empty() || name[0] == '.' || name[0] == '_')
        return true;
    if (name == "map.txt")
        return true;
    const std::string lower = lower_copy(name);
    const std::string suffix = ".disabled";
    return lower.size() >= suffix.size() &&
           lower.compare(lower.size() - suffix.size(), suffix.size(), suffix) == 0;
}

bool junk_dir(const std::string& name) {
    return name == "Imgs" || name == "imgs" || name == "images" || name == "manuals" ||
           name == "videos" || name == "media" || name == "boxart" || name == "artwork";
}

bool companion_dir_name(const std::string& name) {
    return name == "PSP" || name == "PPSSPP" || name == "SYSTEM" || name == "SAVEDATA" ||
           name == "CHEATS" || name == "TEXTURES" || name == "PPSSPP_STATE";
}

std::string base_name(const std::string& path) {
    const auto slash = path.find_last_of('/');
    if (slash == std::string::npos)
        return path;
    return path.substr(slash + 1);
}

std::string stem_name(const std::string& name) {
    const auto dot = name.find_last_of('.');
    if (dot == std::string::npos)
        return name;
    return name.substr(0, dot);
}

std::string extension_of(const std::string& name) {
    const auto dot = name.find_last_of('.');
    if (dot == std::string::npos || dot + 1 >= name.size())
        return {};
    return lower_copy(name.substr(dot + 1));
}

std::string tag_of(const std::string& name) {
    const auto open = name.rfind('(');
    const auto close = name.rfind(')');
    if (open == std::string::npos || close == std::string::npos || close < open)
        return {};
    return name.substr(open + 1, close - open - 1);
}

bool lstat_at(const std::string& path, struct stat* st) {
    return lstat(path.c_str(), st) == 0;
}

bool is_link(const struct stat& st) {
    return S_ISLNK(st.st_mode);
}

bool regular_file(const std::string& path, struct stat* st) {
    if (!lstat_at(path, st) || is_link(*st))
        return false;
    return S_ISREG(st->st_mode);
}

bool real_dir(const std::string& path) {
    struct stat st;
    if (!lstat_at(path, &st) || is_link(st))
        return false;
    return S_ISDIR(st.st_mode);
}

std::string read_regular(const std::string& path, bool* ok) {
    struct stat st;
    if (!regular_file(path, &st)) {
        *ok = false;
        return {};
    }
    std::ifstream in(path, std::ios::binary);
    if (!in) {
        *ok = false;
        return {};
    }
    std::string body((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    *ok = static_cast<bool>(in) || in.eof();
    return body;
}

GenerationKind parse_generation(const std::string& path, int* value) {
    struct stat st;
    if (!lstat_at(path, &st))
        return GenerationKind::Absent;
    if (is_link(st) || !S_ISREG(st.st_mode))
        return GenerationKind::Invalid;
    std::ifstream in(path, std::ios::binary);
    if (!in)
        return GenerationKind::Invalid;
    std::string body((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    if (body.empty() || body.back() != '\n')
        return GenerationKind::Invalid;
    body.pop_back();
    if (body.empty() || body.find('\n') != std::string::npos)
        return GenerationKind::Invalid;
    if (body.size() > 10 || (body.size() > 1 && body[0] == '0'))
        return GenerationKind::Invalid;
    std::uint64_t parsed = 0;
    for (char ch : body) {
        if (ch < '0' || ch > '9')
            return GenerationKind::Invalid;
        parsed = parsed * 10u + static_cast<unsigned>(ch - '0');
        if (parsed > 2147483647u)
            return GenerationKind::Invalid;
    }
    *value = static_cast<int>(parsed);
    return GenerationKind::Value;
}

struct Catalog {
    bool ok = false;
    std::map<std::string, std::string> titles;
    std::vector<std::string> order;
    std::map<std::string, std::vector<std::string>> extensions;
};

std::map<std::string, std::string> load_map(const std::string& path) {
    std::map<std::string, std::string> out;
    struct stat st;
    if (!regular_file(path, &st))
        return out;
    std::ifstream in(path);
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (line.empty() || line[0] == '#')
            continue;
        const auto tab = line.find('\t');
        if (tab == std::string::npos || tab == 0)
            continue;
        out[line.substr(0, tab)] = line.substr(tab + 1);
    }
    return out;
}

Catalog load_catalog(const std::string& dir) {
    Catalog catalog;
    bool dirs_ok = false;
    const std::string dirs = read_regular(dir + "/rom-dirs.txt", &dirs_ok);
    bool exts_ok = false;
    const std::string exts = read_regular(dir + "/rom-exts.txt", &exts_ok);
    if (!dirs_ok || !exts_ok)
        return catalog;
    std::string line;
    for (char ch : dirs) {
        if (ch == '\n') {
            if (!line.empty() && line[0] != '#') {
                const std::string tag = tag_of(line);
                if (!tag.empty() && catalog.titles.find(tag) == catalog.titles.end()) {
                    catalog.titles[tag] = line;
                    catalog.order.push_back(tag);
                }
            }
            line.clear();
        } else if (ch != '\r') {
            line.push_back(ch);
        }
    }
    line.clear();
    for (char ch : exts) {
        if (ch != '\n') {
            if (ch != '\r')
                line.push_back(ch);
            continue;
        }
        if (!line.empty() && line[0] != '#') {
            const auto colon = line.find(':');
            if (colon != std::string::npos) {
                std::string tag = line.substr(0, colon);
                std::string rest = line.substr(colon + 1);
                std::vector<std::string> list;
                std::string word;
                for (char item : rest) {
                    if (item == ' ' || item == '\t') {
                        if (!word.empty()) {
                            list.push_back(lower_copy(word));
                            word.clear();
                        }
                    } else {
                        word.push_back(item);
                    }
                }
                if (!word.empty())
                    list.push_back(lower_copy(word));
                if (!tag.empty() && !list.empty())
                    catalog.extensions[tag] = std::move(list);
            }
        }
        line.clear();
    }
    catalog.ok = !catalog.titles.empty() && !catalog.extensions.empty();
    return catalog;
}

bool allowed_ext(const Catalog& catalog, const std::string& tag, const std::string& name) {
    const auto found = catalog.extensions.find(tag);
    if (found == catalog.extensions.end())
        return false;
    const std::string ext = extension_of(name);
    if (ext.empty())
        return false;
    return std::find(found->second.begin(), found->second.end(), ext) != found->second.end();
}

bool file_exists(const std::string& path) {
    struct stat st;
    return regular_file(path, &st);
}

bool add_owned_path(std::map<std::string, bool>* owned, const std::string& dir, const std::string& reference) {
    if (reference.empty() || reference.front() == '/' || reference.find('\\') != std::string::npos)
        return false;
    std::string relative;
    std::string piece;
    auto flush = [&] {
        if (piece.empty() || piece == ".") {
            piece.clear();
            return true;
        }
        if (piece == "..")
            return false;
        relative += "/";
        relative += piece;
        piece.clear();
        return true;
    };
    for (char ch : reference) {
        if (ch == '/') {
            if (!flush())
                return false;
        } else {
            piece.push_back(ch);
        }
    }
    if (!flush() || relative.empty())
        return false;
    (*owned)[dir + relative] = true;
    return true;
}

void own_m3u(const std::string& dir, const std::string& path, std::map<std::string, bool>* owned) {
    std::ifstream in(path);
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (line.empty() || line[0] == '#')
            continue;
        add_owned_path(owned, dir, line);
    }
}

void own_cue(const std::string& dir, const std::string& path, std::map<std::string, bool>* owned) {
    std::ifstream in(path);
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        std::string lower = lower_copy(line);
        if (lower.compare(0, 5, "file ") != 0)
            continue;
        std::string rest = line.substr(5);
        while (!rest.empty() && (rest.front() == ' ' || rest.front() == '\t'))
            rest.erase(rest.begin());
        std::string name;
        if (!rest.empty() && rest.front() == '"') {
            const auto end = rest.find('"', 1);
            if (end == std::string::npos)
                continue;
            name = rest.substr(1, end - 1);
        } else {
            const auto end = rest.find_first_of(" \t");
            name = end == std::string::npos ? rest : rest.substr(0, end);
        }
        add_owned_path(owned, dir, name);
    }
}

std::map<std::string, bool> owned_members(const std::string& dir) {
    std::map<std::string, bool> owned;
    DIR* handle = opendir(dir.c_str());
    if (handle == nullptr)
        return owned;
    while (dirent* ent = readdir(handle)) {
        const std::string name = ent->d_name;
        const std::string ext = extension_of(name);
        if (ext != "m3u" && ext != "cue")
            continue;
        const std::string path = dir + "/" + name;
        struct stat st;
        if (!regular_file(path, &st))
            continue;
        if (ext == "m3u")
            own_m3u(dir, path, &owned);
        else
            own_cue(dir, path, &owned);
    }
    closedir(handle);
    return owned;
}

bool companion_folder(const std::string& parent, const std::string& name) {
    if (companion_dir_name(name))
        return true;
    for (const char* ext : {".m3u", ".M3U"}) {
        const std::string playlist = parent + "/" + name + ext;
        if (!file_exists(playlist))
            continue;
        std::map<std::string, bool> owned;
        own_m3u(parent, playlist, &owned);
        if (!owned.empty())
            return true;
    }
    return false;
}

bool easyrpg_dir(const std::string& path, const std::string& name) {
    if (lower_copy(name).size() >= 8 &&
        lower_copy(name).compare(lower_copy(name).size() - 8, 8, ".easyrpg") == 0)
        return true;
    return file_exists(path + "/RPG_RT.ldb") || file_exists(path + "/RPG_RT.LDB");
}

bool pico_bios(const std::string& root) {
    const char* dirs[] = {"/Bios/PICO", "/Bios/PICO/aarch64", "/Bios/PICO-8", "/Bios"};
    for (const char* rel : dirs) {
        const std::string dir = root + rel;
        if (file_exists(dir + "/pico8_64") && file_exists(dir + "/pico8.dat"))
            return true;
    }
    return false;
}

bool pico_cart_name(const std::string& name) {
    if (name.empty() || name[0] == '.' || name.compare(0, 5, "temp-") == 0)
        return false;
    const std::string lower = lower_copy(name);
    return (lower.size() >= 3 && lower.compare(lower.size() - 3, 3, ".p8") == 0) ||
           (lower.size() >= 7 && lower.compare(lower.size() - 7, 7, ".p8.png") == 0);
}

bool pico_shard_name(const std::string& name) {
    if (name.empty())
        return false;
    for (char ch : name) {
        if (ch < '0' || ch > '9')
            return false;
    }
    return true;
}

std::string pico_bbs_root() {
    if (const char* env = std::getenv("ZLYME_PICO_BBS")) {
        if (env[0] != '\0')
            return env;
    }
    if (const char* shared = std::getenv("SHARED_USERDATA_PATH")) {
        if (shared[0] != '\0')
            return std::string(shared) + "/Pico-8-native/bbs";
    }
    return "/storage/.config/nextui/shared/Pico-8-native/bbs";
}

struct Collected {
    std::vector<GameRow> games;
    bool unreadable = false;
};

void add_pico_bbs_dir(const std::string& library, const std::string& dir, Collected* out) {
    if (!real_dir(dir))
        return;
    DIR* handle = opendir(dir.c_str());
    if (handle == nullptr)
        return;
    while (dirent* ent = readdir(handle)) {
        const std::string name = ent->d_name;
        if (!pico_cart_name(name))
            continue;
        const std::string path = dir + "/" + name;
        struct stat st;
        if (!lstat_at(path, &st) || is_link(st) || !S_ISREG(st.st_mode))
            continue;
        if (path.compare(0, library.size(), library) != 0 || path.size() <= library.size() ||
            path[library.size()] != '/')
            continue;
        GameRow game;
        game.library = library;
        game.relative = path.substr(library.size() + 1);
        game.tag = "PICO";
        game.path = path;
        game.name = name;
        game.bytes = static_cast<std::uint64_t>(st.st_size);
        game.mtime = static_cast<std::int64_t>(st.st_mtime);
        out->games.push_back(std::move(game));
    }
    closedir(handle);
}

void add_pico_bbs_carts(const std::vector<RootReport>& roots, Collected* out) {
    const std::string bbs = pico_bbs_root();
    std::string owner;
    for (const RootReport& root : roots) {
        if (bbs.compare(0, root.path.size(), root.path) == 0 &&
            (bbs.size() == root.path.size() || bbs[root.path.size()] == '/')) {
            owner = root.path;
            break;
        }
    }
    if (owner.empty())
        return;
    add_pico_bbs_dir(owner, bbs + "/carts", out);
    if (!real_dir(bbs))
        return;
    DIR* handle = opendir(bbs.c_str());
    if (handle == nullptr)
        return;
    while (dirent* ent = readdir(handle)) {
        if (!pico_shard_name(ent->d_name))
            continue;
        add_pico_bbs_dir(owner, bbs + "/" + ent->d_name, out);
    }
    closedir(handle);
}

void scan_tree(const Catalog& catalog, const std::string& library, const std::string& dir,
               const std::string& relative, const std::string& tag, int depth, Collected* out,
               std::atomic<bool>* cancel) {
    if (depth > kScanDepth || (cancel != nullptr && cancel->load()))
        return;
    DIR* handle = opendir(dir.c_str());
    if (handle == nullptr) {
        out->unreadable = true;
        return;
    }
    const auto aliases = load_map(dir + "/map.txt");
    while (dirent* ent = readdir(handle)) {
        if (cancel != nullptr && cancel->load())
            break;
        const std::string name = ent->d_name;
        if (name.empty() || name == "." || name == ".." || hidden_name(name))
            continue;
        const std::string path = dir + "/" + name;
        const std::string rel = relative.empty() ? name : relative + "/" + name;
        struct stat st;
        if (!lstat_at(path, &st) || is_link(st))
            continue;
        if (S_ISDIR(st.st_mode)) {
            if (junk_dir(name) || companion_folder(dir, name))
                continue;
            if (tag == "PORTS")
                continue;
            if (tag == "EASYRPG" && easyrpg_dir(path, name)) {
                GameRow game;
                game.library = library;
                game.relative = rel;
                game.tag = tag;
                game.path = path;
                game.name = name;
                const auto alias = aliases.find(name);
                if (alias != aliases.end())
                    game.name = alias->second;
                if (!hidden_name(game.name)) {
                    game.bytes = 0;
                    game.mtime = static_cast<std::int64_t>(st.st_mtime);
                    out->games.push_back(std::move(game));
                }
                continue;
            }
            scan_tree(catalog, library, path, rel, tag, depth + 1, out, cancel);
            continue;
        }
        if (!S_ISREG(st.st_mode))
            continue;
        if (!allowed_ext(catalog, tag, name))
            continue;
        GameRow game;
        game.library = library;
        game.relative = rel;
        game.tag = tag;
        game.path = path;
        game.name = name;
        const auto alias = aliases.find(name);
        if (alias != aliases.end())
            game.name = alias->second;
        if (hidden_name(game.name))
            continue;
        game.bytes = static_cast<std::uint64_t>(st.st_size);
        game.mtime = static_cast<std::int64_t>(st.st_mtime);
        out->games.push_back(std::move(game));
    }
    closedir(handle);
    const auto owned = owned_members(dir);
    if (owned.empty())
        return;
    out->games.erase(std::remove_if(out->games.begin(), out->games.end(),
                                     [&](const GameRow& game) {
                                         const std::string ext = extension_of(base_name(game.path));
                                         if (ext == "m3u" || ext == "cue")
                                             return false;
                                         return owned.find(game.path) != owned.end();
                                     }),
                     out->games.end());
}

std::string roms_dir(const std::string& root) {
    for (const char* spelling : {"Roms", "roms", "ROMS"}) {
        const std::string path = root + "/" + spelling;
        if (real_dir(path))
            return path;
    }
    return {};
}

std::string folder_of(const std::string& relative) {
    const auto slash = relative.find_last_of('/');
    if (slash == std::string::npos)
        return relative;
    return relative.substr(0, slash);
}

void mark_distinctions(std::vector<GameRow>* games) {
    std::map<std::pair<std::string, std::string>, int> counts;
    for (const GameRow& game : *games)
        counts[{game.tag, lower_copy(game.name)}] += 1;
    for (GameRow& game : *games) {
        if (counts[{game.tag, lower_copy(game.name)}] < 2)
            continue;
        const std::string base = base_name(game.library);
        game.distinction = (base.empty() ? game.library : base) + " " + folder_of(game.relative);
    }
    std::map<std::tuple<std::string, std::string, std::string>, int> labels;
    for (const GameRow& game : *games) {
        if (!game.distinction.empty())
            labels[{game.tag, lower_copy(game.name), game.distinction}] += 1;
    }
    for (GameRow& game : *games) {
        if (game.distinction.empty())
            continue;
        if (labels[{game.tag, lower_copy(game.name), game.distinction}] > 1)
            game.distinction = game.library + " " + folder_of(game.relative);
    }
}

bool game_less(const GameRow& a, const GameRow& b) {
    const std::string an = lower_copy(a.name);
    const std::string bn = lower_copy(b.name);
    if (an != bn)
        return an < bn;
    if (a.library != b.library)
        return a.library < b.library;
    return a.relative < b.relative;
}

}  // namespace

std::string publication_lock_path(const std::string& generation_file) {
    const auto slash = generation_file.find_last_of('/');
    if (slash == std::string::npos)
        return "generation.lock";
    return generation_file.substr(0, slash) + "/generation.lock";
}

struct VolumeTable {
    SidecarKind kind = SidecarKind::Missing;
    std::map<std::string, std::string> ids;
};

VolumeTable parse_sidecar(const std::string& body, bool present) {
    VolumeTable table;
    if (!present) {
        table.kind = SidecarKind::Missing;
        return table;
    }
    if (body.empty()) {
        table.kind = SidecarKind::Empty;
        return table;
    }
    std::map<std::string, int> uses;
    std::string line;
    bool any = false;
    auto finish = [&](const std::string& row) {
        if (row.empty())
            return true;
        any = true;
        const auto tab = row.find('\t');
        if (tab == std::string::npos || tab == 0 || row.find('\t', tab + 1) != std::string::npos)
            return false;
        const std::string root = row.substr(0, tab);
        const std::string id = row.substr(tab + 1);
        if (id.empty() || table.ids.find(root) != table.ids.end())
            return false;
        table.ids.emplace(root, id);
        if (id != "-")
            uses[id] += 1;
        return true;
    };
    for (char ch : body) {
        if (ch == '\r')
            continue;
        if (ch != '\n') {
            line.push_back(ch);
            continue;
        }
        if (!finish(line)) {
            table.kind = SidecarKind::Malformed;
            table.ids.clear();
            return table;
        }
        line.clear();
    }
    if (!line.empty() || !any) {
        table.kind = line.empty() ? SidecarKind::Empty : SidecarKind::Malformed;
        table.ids.clear();
        return table;
    }
    for (auto& item : table.ids) {
        if (item.second != "-" && uses[item.second] > 1)
            item.second = "ambiguous";
    }
    table.kind = SidecarKind::Present;
    return table;
}

Publication read_publication(const std::string& registry, const std::string& generation_file) {
    Publication publication;
    const int fd = open(publication_lock_path(generation_file).c_str(),
                        O_RDWR | O_CREAT | O_CLOEXEC | O_NOCTTY, 0644);
    if (fd < 0 || flock(fd, LOCK_SH | LOCK_NB) != 0) {
        if (fd >= 0)
            close(fd);
        publication.kind = GenerationKind::Busy;
        return publication;
    }
    bool ok = false;
    publication.registry = read_regular(registry, &ok);
    publication.registry_ok = ok;
    publication.kind = parse_generation(generation_file, &publication.generation);
    bool volumes_ok = false;
    publication.volumes = read_regular(library_volumes_path(registry), &volumes_ok);
    if (!volumes_ok)
        publication.volumes.clear();
    publication.sidecar = parse_sidecar(publication.volumes, volumes_ok).kind;
    flock(fd, LOCK_UN);
    close(fd);
    return publication;
}

std::string library_volumes_path(const std::string& registry) {
    if (const char* env = std::getenv("ZLYME_LIBRARY_VOLUMES")) {
        if (env[0] != '\0')
            return env;
    }
    const auto slash = registry.find_last_of('/');
    if (slash == std::string::npos)
        return "library-volumes";
    return registry.substr(0, slash) + "/library-volumes";
}

std::string volume_id_from(const Publication& publication, const std::string& library) {
    const VolumeTable table = parse_sidecar(publication.volumes, publication.sidecar != SidecarKind::Missing);
    if (table.kind != SidecarKind::Present)
        return {};
    const auto found = table.ids.find(library);
    if (found == table.ids.end())
        return {};
    return found->second;
}

std::string volume_id_of(const std::string& volumes_file, const std::string& library) {
    bool ok = false;
    const std::string body = read_regular(volumes_file, &ok);
    Publication publication;
    publication.volumes = ok ? body : std::string();
    publication.sidecar = parse_sidecar(publication.volumes, ok).kind;
    return volume_id_from(publication, library);
}

bool same_publication(const Publication& a, const Publication& b) {
    return a.kind == b.kind && a.generation == b.generation && a.registry_ok == b.registry_ok &&
           a.sidecar == b.sidecar && a.registry == b.registry && a.volumes == b.volumes;
}

LibraryView scan_libraries(const std::string& registry, const std::string& generation_file,
                           const std::string& systems_dir, std::atomic<bool>* cancel, bool show_empty) {
    LibraryView view;
    const Publication started = read_publication(registry, generation_file);
    view.seen = started;
    view.generation_kind = started.kind;
    view.generation = started.generation;
    view.registry_ok = started.registry_ok;
    if (started.kind == GenerationKind::Busy) {
        view.stale = true;
        return view;
    }
    const Catalog catalog = load_catalog(systems_dir);
    view.catalog_ok = catalog.ok;
    if (!started.registry_ok || !catalog.ok) {
        view.partial = !catalog.ok;
        view.stale = !same_publication(started, read_publication(registry, generation_file));
        view.seen = read_publication(registry, generation_file);
        return view;
    }
    bool pico = false;
    std::string registry_text = started.registry;
    if (!registry_text.empty() && registry_text.back() != '\n')
        registry_text.push_back('\n');
    std::string line;
    for (char ch : registry_text) {
        if (ch != '\n') {
            if (ch != '\r')
                line.push_back(ch);
            continue;
        }
        if (!line.empty()) {
            RootReport report;
            report.path = line;
            if (cancel != nullptr && cancel->load()) {
                view.cancelled = true;
                break;
            }
            struct stat st;
            if (!lstat_at(line, &st)) {
                report.state = "missing";
                view.partial = true;
            } else if (is_link(st) || !S_ISDIR(st.st_mode)) {
                report.state = is_link(st) ? "symlink" : "unreadable";
                view.partial = true;
            } else {
                if (pico_bios(line))
                    pico = true;
                const std::string roms = roms_dir(line);
                if (roms.empty()) {
                    report.state = "empty";
                } else {
                    DIR* handle = opendir(roms.c_str());
                    if (handle == nullptr) {
                        report.state = "unreadable";
                        view.partial = true;
                    } else {
                        report.state = "ok";
                        while (dirent* ent = readdir(handle)) {
                            if (cancel != nullptr && cancel->load()) {
                                view.cancelled = true;
                                break;
                            }
                            const std::string folder = ent->d_name;
                            if (hidden_name(folder))
                                continue;
                            const std::string path = roms + "/" + folder;
                            struct stat folder_st;
                            if (!lstat_at(path, &folder_st) || is_link(folder_st) || !S_ISDIR(folder_st.st_mode))
                                continue;
                            const std::string tag = tag_of(folder);
                            if (catalog.titles.find(tag) == catalog.titles.end())
                                continue;
                            Collected collected;
                            const std::string relative = base_name(roms) + "/" + folder;
                            scan_tree(catalog, line, path, relative, tag, 0, &collected, cancel);
                            if (collected.unreadable)
                                view.partial = true;
                            view.games.insert(view.games.end(), collected.games.begin(), collected.games.end());
                        }
                        closedir(handle);
                    }
                }
            }
            view.roots.push_back(std::move(report));
        }
        line.clear();
        if (view.cancelled)
            break;
    }
    if (!pico) {
        view.games.erase(std::remove_if(view.games.begin(), view.games.end(),
                                         [](const GameRow& game) { return game.tag == "PICO"; }),
                         view.games.end());
    } else {
        Collected bbs;
        add_pico_bbs_carts(view.roots, &bbs);
        view.games.insert(view.games.end(), bbs.games.begin(), bbs.games.end());
    }
    mark_distinctions(&view.games);
    std::sort(view.games.begin(), view.games.end(), game_less);
    for (const std::string& tag : catalog.order) {
        const bool any = std::any_of(view.games.begin(), view.games.end(),
                                      [&](const GameRow& game) { return game.tag == tag; });
        if (!any && !show_empty)
            continue;
        if (!any && catalog.titles.find(tag) == catalog.titles.end())
            continue;
        SystemRow system;
        system.tag = tag;
        system.title = catalog.titles.at(tag);
        view.systems.push_back(std::move(system));
    }
    const VolumeTable volumes = parse_sidecar(started.volumes, started.sidecar != SidecarKind::Missing);
    for (GameRow& game : view.games) {
        if (volumes.kind != SidecarKind::Present)
            continue;
        const auto found = volumes.ids.find(game.library);
        if (found != volumes.ids.end())
            game.volume_id = found->second;
    }
    for (const RootReport& root : view.roots) {
        if (root.state != "ok" && root.state != "empty")
            continue;
        const std::string folder = root.path + "/Collections";
        if (!real_dir(folder))
            continue;
        DIR* handle = opendir(folder.c_str());
        if (handle == nullptr)
            continue;
        std::vector<std::string> files;
        while (dirent* ent = readdir(handle)) {
            const std::string name = ent->d_name;
            if (hidden_name(name) || extension_of(name) != "txt")
                continue;
            const std::string path = folder + "/" + name;
            struct stat st;
            if (regular_file(path, &st))
                files.push_back(name);
        }
        closedir(handle);
        std::sort(files.begin(), files.end());
        for (const std::string& name : files) {
            std::ifstream in(folder + "/" + name);
            std::string line;
            const std::string collection = stem_name(name);
            while (std::getline(in, line)) {
                if (!line.empty() && line.back() == '\r')
                    line.pop_back();
                if (line.empty() || line.find('\n') != std::string::npos)
                    continue;
                CollectionEntry entry;
                entry.collection = collection;
                entry.owner = root.path;
                entry.line = line;
                if (volumes.kind == SidecarKind::Present) {
                    const auto owned = volumes.ids.find(root.path);
                    if (owned != volumes.ids.end())
                        entry.owner_volume = owned->second;
                }
                int matches = 0;
                const GameRow* found = nullptr;
                for (const GameRow& game : view.games) {
                    const bool hit = (!line.empty() && line.front() == '/' && game.path == line) ||
                                     (line.front() != '/' && game.library == root.path && game.relative == line);
                    if (!hit)
                        continue;
                    matches += 1;
                    found = &game;
                }
                if (matches == 1 && found != nullptr) {
                    entry.library = found->library;
                    entry.relative = found->relative;
                    entry.name = found->name;
                    entry.volume_id = found->volume_id;
                } else if (matches > 1) {
                    entry.ambiguous = true;
                    entry.name = line;
                } else {
                    entry.missing = true;
                    entry.name = line;
                }
                view.collections.push_back(std::move(entry));
            }
        }
    }
    view.empty = view.games.empty();
    const Publication ended = read_publication(registry, generation_file);
    view.stale = !same_publication(started, ended);
    view.seen = ended;
    view.generation_kind = ended.kind;
    view.generation = ended.generation;
    view.registry_ok = ended.registry_ok;
    return view;
}

int find_system(const LibraryView& view, const std::string& tag) {
    for (int i = 0; i < static_cast<int>(view.systems.size()); ++i) {
        if (view.systems[static_cast<size_t>(i)].tag == tag)
            return i;
    }
    return -1;
}

int find_game_row(const LibraryView& view, const std::string& tag, const std::string& library,
                  const std::string& relative, const std::string& volume_id, bool generation_changed) {
    int row = 0;
    for (const GameRow& game : view.games) {
        if (game.tag != tag)
            continue;
        if (game.library == library && game.relative == relative) {
            if (generation_changed) {
                if (volume_id.empty() || volume_id == "-" || volume_id == "ambiguous" ||
                    game.volume_id != volume_id)
                    return -1;
            }
            return row;
        }
        row += 1;
    }
    return -1;
}

bool durable_volume(const std::string& id) {
    return !id.empty() && id != "-" && id != "ambiguous";
}

namespace {

bool path_inside(const std::string& root, const std::string& path) {
    return path.size() > root.size() && path.compare(0, root.size(), root) == 0 &&
           path[root.size()] == '/';
}

bool no_symlink_under(const std::string& root, const std::string& path) {
    if (!path_inside(root, path) && path != root)
        return false;
    std::string walk = root;
    std::string rest = path.size() == root.size() ? std::string() : path.substr(root.size() + 1);
    while (!rest.empty()) {
        const auto slash = rest.find('/');
        const std::string piece = slash == std::string::npos ? rest : rest.substr(0, slash);
        walk += "/";
        walk += piece;
        struct stat st;
        if (lstat(walk.c_str(), &st) != 0 || S_ISLNK(st.st_mode))
            return false;
        if (slash == std::string::npos)
            break;
        rest = rest.substr(slash + 1);
    }
    return true;
}

}  // namespace

#ifdef ZLYME_UI_HOST_TEST
void playlist_host_hold(const std::string& path) {
    const char* hold = std::getenv("ZLYME_UI_PLAYLIST_HOLD");
    if (hold == nullptr || hold[0] == '\0')
        return;
    std::ifstream in(hold);
    std::string wanted;
    if (!std::getline(in, wanted) || wanted != path)
        return;
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(20);
    while (std::chrono::steady_clock::now() < deadline) {
        std::ifstream again(hold);
        std::string current;
        if (!std::getline(again, current) || current != path)
            return;
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
}
#endif

PlaylistView playlist_view(const GameRow& game) {
    PlaylistView view;
#ifdef ZLYME_UI_HOST_TEST
    playlist_host_hold(game.path);
#endif
    if (!durable_volume(game.volume_id))
        return view;
    const std::string name = base_name(game.path);
    if (extension_of(name) != "m3u")
        return view;
    struct stat playlist_st;
    if (!regular_file(game.path, &playlist_st)) {
        view.unreadable = true;
        return view;
    }
    if (!path_inside(game.library, game.path) || !no_symlink_under(game.library, game.path)) {
        view.unreadable = true;
        return view;
    }
    if (playlist_st.st_size < 0 || static_cast<std::size_t>(playlist_st.st_size) > kPlaylistMaxBytes) {
        view.too_large = true;
        return view;
    }
    const auto slash = game.path.find_last_of('/');
    if (slash == std::string::npos) {
        view.unreadable = true;
        return view;
    }
    const std::string dir = game.path.substr(0, slash);
    std::ifstream in(game.path, std::ios::binary);
    if (!in) {
        view.unreadable = true;
        return view;
    }
    std::string body(static_cast<std::size_t>(playlist_st.st_size), '\0');
    if (playlist_st.st_size > 0 &&
        !in.read(&body[0], static_cast<std::streamsize>(playlist_st.st_size))) {
        view.unreadable = true;
        return view;
    }
    std::string line;
    int examined = 0;
    auto take_line = [&](bool last) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (line.size() > kPlaylistMaxLine) {
            view.malformed = true;
            line.clear();
            return false;
        }
        if (line.empty() || line[0] == '#') {
            line.clear();
            return true;
        }
        examined += 1;
        if (examined > kPlaylistMaxExamine) {
            view.truncated = true;
            line.clear();
            return false;
        }
        std::map<std::string, bool> owned;
        if (add_owned_path(&owned, dir, line) && !owned.empty()) {
            const std::string target = owned.begin()->first;
            struct stat st;
            if (regular_file(target, &st) && path_inside(game.library, target) &&
                no_symlink_under(game.library, target))
                view.discs.push_back(line);
        }
        line.clear();
        (void)last;
        return true;
    };
    for (char ch : body) {
        if (ch == '\n') {
            if (!take_line(false))
                break;
        } else if (ch != '\0') {
            line.push_back(ch);
            if (line.size() > kPlaylistMaxLine && !(line.size() == kPlaylistMaxLine + 1 && line.back() == '\r')) {
                view.malformed = true;
                break;
            }
        } else {
            view.malformed = true;
            break;
        }
    }
    if (!view.malformed && !view.truncated && !line.empty())
        take_line(true);
    if (view.malformed || view.too_large || view.unreadable)
        view.discs.clear();
    return view;
}

std::string collection_entry_key(const CollectionEntry& entry) {
    if (!entry.missing && !entry.ambiguous && !entry.relative.empty()) {
        const std::string id = durable_volume(entry.volume_id) ? entry.volume_id : std::string("-");
        return id + "\n" + entry.library + "\n" + entry.relative;
    }
    return std::string("line\n") + entry.name;
}

int find_collection_entry(const LibraryView& view, const std::string& owner,
                          const std::string& collection, const std::string& key, int occurrence,
                          const std::string& owner_volume, bool generation_changed) {
    if (occurrence < 0 || key.empty() || owner.empty() || collection.empty())
        return -1;
    if (generation_changed && !durable_volume(owner_volume))
        return -1;
    int index = 0;
    int seen = 0;
    for (const CollectionEntry& entry : view.collections) {
        if (entry.owner != owner || entry.collection != collection)
            continue;
        if ((generation_changed || durable_volume(owner_volume)) && entry.owner_volume != owner_volume)
            continue;
        if (collection_entry_key(entry) == key) {
            if (seen == occurrence)
                return index;
            seen += 1;
        }
        index += 1;
    }
    return -1;
}

}  // namespace zlyme
