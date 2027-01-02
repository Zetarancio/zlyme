#include "library.h"

#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <dirent.h>
#include <fcntl.h>
#include <fstream>
#include <string>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "library: %s\n", msg);
        fails += 1;
    }
}

static void write_file(const std::string& path, const std::string& body) {
    std::ofstream out(path);
    out << body;
}

static void mkpath(const std::string& path) {
    std::string cur;
    for (char ch : path) {
        cur.push_back(ch);
        if (ch == '/')
            mkdir(cur.c_str(), 0755);
    }
    mkdir(path.c_str(), 0755);
}

static void rm_tree(const std::string& path) {
    struct stat st;
    if (lstat(path.c_str(), &st) != 0)
        return;
    if (S_ISLNK(st.st_mode) || !S_ISDIR(st.st_mode)) {
        unlink(path.c_str());
        return;
    }
    DIR* handle = opendir(path.c_str());
    if (handle != nullptr) {
        while (dirent* ent = readdir(handle)) {
            const std::string name = ent->d_name;
            if (name == "." || name == "..")
                continue;
            rm_tree(path + "/" + name);
        }
        closedir(handle);
    }
    rmdir(path.c_str());
}

static int games_named(const zlyme::LibraryView& view, const std::string& name) {
    int count = 0;
    for (const zlyme::GameRow& game : view.games) {
        if (game.name == name)
            count += 1;
    }
    return count;
}

static int rss_kb() {
    std::ifstream in("/proc/self/status");
    std::string line;
    while (std::getline(in, line)) {
        if (line.compare(0, 6, "VmRSS:") == 0) {
            int value = 0;
            for (char ch : line) {
                if (ch >= '0' && ch <= '9')
                    value = value * 10 + (ch - '0');
            }
            return value;
        }
    }
    return -1;
}

int main() {
    const char* systems = std::getenv("ZLYME_SYSTEMS_DIR");
    if (systems == nullptr || systems[0] == '\0')
        return 1;
    char dir[] = "/tmp/zlyme-lib-XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string root(dir);
    const std::string a = root + "/card-a";
    const std::string b = root + "/card-b";
    mkpath(a + "/Roms/Game Boy (GB)");
    mkpath(b + "/Roms/Game Boy (GB)");
    mkpath(a + "/Roms/Empty (E)");
    mkpath(a + "/roms/Other (GB)");
    mkpath(a + "/Roms/Sony PlayStation (PS)");
    mkpath(a + "/Roms/Game Boy (GB)/Imgs");
    mkpath(a + "/Roms/Game Boy (GB)/nested");
    write_file(a + "/Roms/Game Boy (GB)/same.gb", "a");
    write_file(a + "/Roms/Game Boy (GB)/nested/same.gb", "a2");
    write_file(b + "/Roms/Game Boy (GB)/same.gb", "bbbb");
    write_file(a + "/Roms/Game Boy (GB)/.hidden.gb", "no");
    write_file(a + "/Roms/Game Boy (GB)/_skip.gb", "no");
    write_file(a + "/Roms/Game Boy (GB)/skip.gb.disabled", "no");
    write_file(a + "/Roms/Game Boy (GB)/note.txt", "no");
    write_file(a + "/Roms/Game Boy (GB)/map.txt", "renamed.gb\tRenamed\n");
    write_file(a + "/Roms/Game Boy (GB)/renamed.gb", "r");
    write_file(a + "/roms/Other (GB)/extra.gb", "no");
    write_file(a + "/Roms/Sony PlayStation (PS)/Game.cue", "FILE \"Other.img\" BINARY\n");
    write_file(a + "/Roms/Sony PlayStation (PS)/Other.img", "disc");
    write_file(a + "/Roms/Sony PlayStation (PS)/Game.img", "bin");
    write_file(a + "/Roms/Sony PlayStation (PS)/Bad.cue", "this is not a cue\n");
    write_file(a + "/Roms/Sony PlayStation (PS)/Bad.img", "keep");
    write_file(a + "/Roms/Sony PlayStation (PS)/List.m3u", "Weird Name.img\n../nope.img\n./Game.img\n");
    mkpath(a + "/Roms/Sony PlayStation (PS)/sub");
    write_file(a + "/Roms/Sony PlayStation (PS)/sub/Nested.img", "nest");
    write_file(a + "/Roms/Sony PlayStation (PS)/Nest.m3u", "sub/Nested.img\n");
    write_file(a + "/Roms/Sony PlayStation (PS)/Weird Name.img", "disc");
    write_file(a + "/Roms/Game Boy (GB)/Imgs/shot.png", "png");
    mkpath(a + "/Roms/Game Boy (GB)/not-a-rom");
    write_file(root + "/libraries", a + "\n" + b + "\n" + root + "/missing-card\n");
    write_file(root + "/library-volumes", a + "\tuuid-a\n" + b + "\tuuid-b\n");
    write_file(root + "/bios-generation", "3\n");
    mkpath(a + "/Collections");
    write_file(a + "/Collections/Mine.txt", a + "/Roms/Game Boy (GB)/same.gb\nmissing.bin\n");

    const zlyme::LibraryView view =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    expect(view.registry_ok && view.catalog_ok, "registry or catalog was not read");
    expect(view.generation_kind == zlyme::GenerationKind::Value && view.generation == 3,
           "generation 3 was not a value");
    expect(!view.empty, "games were missed");
    expect(view.partial, "a missing card was ignored");
    expect(view.systems.size() == 2, "systems were not grouped by tag");
    expect(games_named(view, "same.gb") == 3, "a repeated title was collapsed");
    int labels = 0;
    std::string first_label;
    bool labels_differ = false;
    for (const zlyme::GameRow& game : view.games) {
        if (game.name != "same.gb")
            continue;
        labels += 1;
        if (first_label.empty())
            first_label = game.distinction;
        else if (game.distinction != first_label)
            labels_differ = true;
        expect(!game.distinction.empty(), "a repeated title had no distinction");
    }
    expect(labels == 3 && labels_differ, "repeated titles on one card looked identical");
    expect(games_named(view, "extra.gb") == 0, "a second ROM spelling was scanned");
    expect(games_named(view, "note.txt") == 0, "a text file was a game");
    expect(games_named(view, "Renamed") == 1, "map.txt did not rename the game");
    expect(games_named(view, "Other.img") == 0 && games_named(view, "Game.cue") == 1,
           "a cue did not hide the file it names");
    expect(games_named(view, "Bad.img") == 1, "a cue without FILE hid a rom");
    expect(games_named(view, "Weird Name.img") == 0, "an m3u did not hide its member");
    expect(games_named(view, "Game.img") == 0, "a ./ reference did not hide its file");
    expect(games_named(view, "Nested.img") == 0, "a subdirectory member stayed listed");
    const zlyme::GameRow* playlist = nullptr;
    const zlyme::GameRow* cue = nullptr;
    for (const zlyme::GameRow& game : view.games) {
        if (game.name == "List.m3u")
            playlist = &game;
        if (game.name == "Game.cue")
            cue = &game;
    }
    expect(playlist != nullptr, "the playlist row was missing");
    expect(cue != nullptr, "the cue row was missing");
    if (playlist != nullptr) {
        const zlyme::PlaylistView listed = zlyme::playlist_view(*playlist);
        expect(listed.discs.size() == 2, "the playlist disc list was not the validated members");
        expect(listed.discs.size() == 2 && listed.discs[0] == "Weird Name.img" && listed.discs[1] == "./Game.img",
               "the playlist disc list changed member order or kept a rejected path");
        zlyme::GameRow ambiguous = *playlist;
        ambiguous.volume_id = "ambiguous";
        expect(zlyme::playlist_view(ambiguous).discs.empty(), "an ambiguous card still listed discs");
        zlyme::GameRow missing = *playlist;
        missing.volume_id.clear();
        expect(zlyme::playlist_view(missing).discs.empty(), "a missing volume still listed discs");
    }
    if (cue != nullptr)
        expect(zlyme::playlist_view(*cue).discs.empty(), "a cue listed its tracks as discs");
    const zlyme::GameRow* nested = nullptr;
    for (const zlyme::GameRow& game : view.games) {
        if (game.name == "Nest.m3u")
            nested = &game;
    }
    expect(nested != nullptr, "the nested playlist row was missing");
    if (nested != nullptr) {
        const zlyme::PlaylistView listed = zlyme::playlist_view(*nested);
        expect(listed.discs.size() == 1 && listed.discs[0] == "sub/Nested.img",
               "a nested directory member was dropped");
    }
    write_file(a + "/Roms/Sony PlayStation (PS)/Gone.m3u", "Missing.img\n");
    write_file(a + "/Roms/Sony PlayStation (PS)/Link.img", "disc");
    if (symlink((a + "/Roms/Sony PlayStation (PS)/Link.img").c_str(),
                (a + "/Roms/Sony PlayStation (PS)/Alias.img").c_str()) != 0)
        expect(false, "the disc symlink fixture was not created");
    write_file(a + "/Roms/Sony PlayStation (PS)/Unsafe.m3u",
               "Missing.img\nAlias.img\n/tmp/abs.img\n../nope.img\nLink.img\n");
    const zlyme::LibraryView again =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    const zlyme::GameRow* unsafe = nullptr;
    for (const zlyme::GameRow& game : again.games) {
        if (game.name == "Unsafe.m3u")
            unsafe = &game;
    }
    expect(unsafe != nullptr, "the unsafe playlist row was missing");
    if (unsafe != nullptr) {
        const zlyme::PlaylistView listed = zlyme::playlist_view(*unsafe);
        expect(listed.discs.size() == 1 && listed.discs[0] == "Link.img",
               "a missing, symlink, absolute, or traversal entry was listed");
    }
    std::string long_line(zlyme::kPlaylistMaxLine + 1, 'a');
    write_file(a + "/Roms/Sony PlayStation (PS)/LongLine.m3u", long_line + "\nLink.img\n");
    std::string huge(zlyme::kPlaylistMaxBytes + 1, 'x');
    write_file(a + "/Roms/Sony PlayStation (PS)/Huge.m3u", huge);
    std::string many;
    for (int i = 0; i < zlyme::kPlaylistMaxExamine + 2; ++i)
        many += "Link.img\n";
    write_file(a + "/Roms/Sony PlayStation (PS)/Many.m3u", many);
    const zlyme::LibraryView bounded =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    const zlyme::GameRow* long_row = nullptr;
    const zlyme::GameRow* huge_row = nullptr;
    const zlyme::GameRow* many_row = nullptr;
    for (const zlyme::GameRow& game : bounded.games) {
        if (game.name == "LongLine.m3u")
            long_row = &game;
        if (game.name == "Huge.m3u")
            huge_row = &game;
        if (game.name == "Many.m3u")
            many_row = &game;
    }
    expect(long_row != nullptr && zlyme::playlist_view(*long_row).malformed &&
               zlyme::playlist_view(*long_row).discs.empty(),
           "an overlong playlist line was accepted");
    std::string crlf_line(zlyme::kPlaylistMaxLine, 'b');
    write_file(a + "/Roms/Sony PlayStation (PS)/Crlf.m3u", crlf_line + "\r\nLink.img\n");
    const zlyme::LibraryView crlf =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    const zlyme::GameRow* crlf_row = nullptr;
    for (const zlyme::GameRow& game : crlf.games) {
        if (game.name == "Crlf.m3u")
            crlf_row = &game;
    }
    expect(crlf_row != nullptr && !zlyme::playlist_view(*crlf_row).malformed,
           "a 1024-byte CRLF playlist line was treated as malformed");
    expect(huge_row != nullptr && zlyme::playlist_view(*huge_row).too_large &&
               zlyme::playlist_view(*huge_row).discs.empty(),
           "an oversized playlist was read");
    expect(many_row != nullptr && zlyme::playlist_view(*many_row).truncated,
           "an overlong playlist was not marked truncated");
    if (many_row != nullptr)
        expect(static_cast<int>(zlyme::playlist_view(*many_row).discs.size()) == zlyme::kPlaylistMaxExamine,
               "the examined-entry bound dropped or kept the wrong members");
    int distinguished = 0;
    for (const zlyme::GameRow& game : view.games) {
        if (game.name == "same.gb" && !game.distinction.empty())
            distinguished += 1;
        expect(game.path.find(game.library) == 0, "the launch path left its library");
        expect(game.relative.find(game.name == "Renamed" ? "renamed.gb" : game.name) != std::string::npos ||
                   game.name == "Renamed",
               "the relative path lost the file");
    }
    expect(distinguished == 3, "repeated titles were not distinguished");
    expect(zlyme::find_system(view, "GB") == 0 || zlyme::find_system(view, "PS") >= 0, "tags were dropped");
    const int gb = zlyme::find_system(view, "GB");
    expect(gb >= 0, "GB was not a system");
    int resolved = 0;
    int missing_entries = 0;
    for (const zlyme::CollectionEntry& entry : view.collections) {
        if (entry.collection == "Mine" && !entry.missing && !entry.ambiguous &&
            entry.relative == "Roms/Game Boy (GB)/same.gb")
            resolved += 1;
        if (entry.missing)
            missing_entries += 1;
        expect(!entry.ambiguous || entry.relative.empty(), "an ambiguous collection picked a game");
    }
    expect(resolved == 1 && missing_entries == 1, "the collection was not resolved in order");
    const int same_row = zlyme::find_game_row(view, "GB", a, "Roms/Game Boy (GB)/same.gb", "uuid-a", false);
    expect(same_row >= 0, "the path identity was not found");
    const zlyme::GameRow* same = nullptr;
    int seen = 0;
    for (const zlyme::GameRow& game : view.games) {
        if (game.tag != "GB")
            continue;
        if (seen == same_row)
            same = &game;
        seen += 1;
    }
    expect(same != nullptr && same->bytes == 1, "the saved size was wrong");
    if (same != nullptr) {
        expect(same->volume_id == "uuid-a", "the volume id was not kept");
        expect(zlyme::find_game_row(view, "GB", a, same->relative, "uuid-a", true) == same_row,
               "the same volume was dropped after a generation change");
        expect(zlyme::find_game_row(view, "GB", a, same->relative, "", true) == -1,
               "a missing volume id survived a generation change");
        expect(zlyme::find_game_row(view, "GB", a, same->relative, "uuid-other", true) == -1,
               "a replaced card resolved to the old row");
        expect(zlyme::find_game_row(view, "GB", a, "Roms/Game Boy (GB)/gone.gb", "uuid-a", false) == -1,
               "a removed game resolved to another row");
        const int again = zlyme::find_game_row(view, "GB", a, same->relative, "uuid-a", false);
        expect(again == same_row && again != zlyme::find_game_row(view, "GB", b, "Roms/Game Boy (GB)/same.gb",
                                                                  "uuid-b", false),
               "the same filename on two cards collapsed to one row");
    }
    mkpath(b + "/Collections");
    write_file(b + "/Collections/Mine.txt", "missing-b.bin\n");
    const zlyme::LibraryView named =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    int mine_owners = 0;
    std::string mine_owner;
    bool mine_split = false;
    for (const zlyme::CollectionEntry& entry : named.collections) {
        if (entry.collection != "Mine")
            continue;
        if (!mine_owner.empty() && mine_owner != entry.owner)
            mine_split = true;
        mine_owner = entry.owner;
        mine_owners += 1;
    }
    expect(mine_owners >= 2 && mine_split, "same-name collections on two libraries were merged");
    const std::string mine_key = "uuid-a\n" + a + "\nRoms/Game Boy (GB)/same.gb";
    int mine_hits = 0;
    std::string mine_volume;
    for (const zlyme::CollectionEntry& entry : named.collections) {
        if (entry.owner == a && entry.collection == "Mine" && zlyme::collection_entry_key(entry) == mine_key) {
            mine_hits += 1;
            mine_volume = entry.owner_volume;
        }
    }
    expect(mine_hits == 1 && mine_volume == "uuid-a", "the collection entry key was not stable");
    expect(zlyme::find_collection_entry(named, a, "Mine", mine_key, 0, "uuid-a", false) == 0,
           "the first collection entry was not found by identity");
    expect(zlyme::find_collection_entry(named, a, "Mine", mine_key, 1, "uuid-a", false) == -1,
           "a missing repeat of a collection entry was invented");
    expect(zlyme::find_collection_entry(named, b, "Mine", mine_key, 0, "uuid-b", false) == -1,
           "a collection entry was found on the other card");
    expect(zlyme::find_collection_entry(named, a, "Mine", mine_key, 0, "uuid-new", true) == -1,
           "a replacement card at the same path kept the old collection");
    zlyme::LibraryView replaced = named;
    for (zlyme::CollectionEntry& entry : replaced.collections) {
        if (entry.owner != a)
            continue;
        entry.owner_volume = "uuid-new";
        if (entry.volume_id == "uuid-a")
            entry.volume_id = "uuid-new";
    }
    expect(zlyme::find_collection_entry(replaced, a, "Mine", mine_key, 0, "uuid-a", true) == -1,
           "the old volume matched a replacement card's game");
    expect(zlyme::find_collection_entry(named, a, "Mine", mine_key, 0, "", true) == -1,
           "a generation change restored a collection without a volume");
    write_file(a + "/Collections/Mine.txt",
               a + "/Roms/Game Boy (GB)/same.gb\n" + a + "/Roms/Game Boy (GB)/same.gb\nmissing.bin\n");
    const zlyme::LibraryView repeated =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    int repeats = 0;
    for (const zlyme::CollectionEntry& entry : repeated.collections) {
        if (entry.owner == a && entry.collection == "Mine" && zlyme::collection_entry_key(entry) == mine_key)
            repeats += 1;
    }
    expect(repeats == 2, "a repeated collection line was collapsed");
    expect(zlyme::find_collection_entry(repeated, a, "Mine", mine_key, 0, "uuid-a", false) == 0 &&
               zlyme::find_collection_entry(repeated, a, "Mine", mine_key, 1, "uuid-a", false) == 1,
           "repeated collection entries were not distinct");

    const zlyme::LibraryView missing =
        zlyme::scan_libraries(root + "/absent", root + "/bios-generation", systems);
    expect(!missing.registry_ok && missing.games.empty(), "a missing registry invented games");

    write_file(root + "/empty-list", "");
    const zlyme::LibraryView empty =
        zlyme::scan_libraries(root + "/empty-list", root + "/missing-gen", systems);
    expect(empty.registry_ok && empty.empty && !empty.partial, "an empty registry was not empty");
    expect(empty.generation_kind == zlyme::GenerationKind::Absent, "a missing generation looked like zero");

    write_file(root + "/zero", "0\n");
    const zlyme::Publication zero = zlyme::read_publication(root + "/empty-list", root + "/zero");
    expect(zero.kind == zlyme::GenerationKind::Value && zero.generation == 0, "zero was invalid");
    write_file(root + "/bad-zero", "00\n");
    write_file(root + "/overflow", "2147483648\n");
    write_file(root + "/max", "2147483647\n");
    write_file(root + "/text", "nope\n");
    write_file(root + "/nonewline", "3");
    expect(zlyme::read_publication(root + "/empty-list", root + "/bad-zero").kind ==
               zlyme::GenerationKind::Invalid,
           "leading zeros were a generation");
    expect(zlyme::read_publication(root + "/empty-list", root + "/overflow").kind ==
               zlyme::GenerationKind::Invalid,
           "an overflowing generation was accepted");
    expect(zlyme::read_publication(root + "/empty-list", root + "/max").generation == 2147483647,
           "the last generation was rejected");
    expect(zlyme::read_publication(root + "/empty-list", root + "/text").kind == zlyme::GenerationKind::Invalid,
           "text was a generation");
    expect(zlyme::read_publication(root + "/empty-list", root + "/nonewline").kind ==
               zlyme::GenerationKind::Invalid,
           "a generation without a newline was accepted");

    mkpath(root + "/linked-card/real/Game Boy (GB)");
    write_file(root + "/linked-card/real/Game Boy (GB)/link.gb", "l");
    symlink("real", (root + "/linked-card/Roms").c_str());
    write_file(root + "/link-libraries", root + "/linked-card\n");
    write_file(root + "/link-gen", "1\n");
    const zlyme::LibraryView linked =
        zlyme::scan_libraries(root + "/link-libraries", root + "/link-gen", systems);
    expect(games_named(linked, "link.gb") == 0, "a symlinked ROM directory was walked");

    mkpath(root + "/only-caps/ROMS/Game Boy (GB)");
    write_file(root + "/only-caps/ROMS/Game Boy (GB)/caps.gb", "c");
    write_file(root + "/caps-libraries", root + "/only-caps\n");
    const zlyme::LibraryView caps =
        zlyme::scan_libraries(root + "/caps-libraries", root + "/link-gen", systems);
    expect(games_named(caps, "caps.gb") == 1, "ROMS was not a supported spelling");

    write_file(root + "/bios-generation", "4\n");
    expect(!zlyme::same_publication(view.seen, zlyme::read_publication(root + "/libraries", root + "/bios-generation")),
           "a generation change still matched the scan");

    std::atomic<bool> cancel{true};
    const zlyme::LibraryView stopped =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems, &cancel);
    expect(stopped.cancelled && stopped.games.empty(), "a cancelled scan kept going");

    mkpath(root + "/wide/Roms/Game Boy (GB)");
    for (int i = 0; i < 2000; ++i) {
        char name[32];
        std::snprintf(name, sizeof name, "g%04d.gb", i);
        write_file(root + "/wide/Roms/Game Boy (GB)/" + name, "x");
    }
    write_file(root + "/wide-libraries", root + "/wide\n");
    write_file(root + "/wide-gen", "2\n");
    const int before = rss_kb();
    const auto started = std::chrono::steady_clock::now();
    const zlyme::LibraryView wide =
        zlyme::scan_libraries(root + "/wide-libraries", root + "/wide-gen", systems);
    const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                             std::chrono::steady_clock::now() - started)
                             .count();
    const int after = rss_kb();
    expect(wide.games.size() == 2000 && wide.systems.size() == 1, "the large library was incomplete");
    std::printf("library large host_ms=%lld rss_before_kb=%d rss_after_kb=%d games=%zu\n",
                static_cast<long long>(elapsed), before, after, wide.games.size());

    write_file(root + "/library-volumes", "not-a-row\n");
    write_file(root + "/side-gen", "1\n");
    const zlyme::Publication malformed = zlyme::read_publication(root + "/empty-list", root + "/side-gen");
    expect(malformed.sidecar == zlyme::SidecarKind::Malformed, "a sidecar without a tab was accepted");
    expect(zlyme::volume_id_from(malformed, root + "/wide").empty(), "a malformed sidecar produced an id");
    write_file(root + "/library-volumes", std::string(root + "/wide") + "\tuuid\n" + root + "/other\tuuid\n");
    const zlyme::Publication dup = zlyme::read_publication(root + "/empty-list", root + "/side-gen");
    expect(zlyme::volume_id_from(dup, root + "/wide") == "ambiguous", "a repeated UUID was treated as unique");

    const pid_t holder = fork();
    if (holder == 0) {
        const int fd = open((root + "/generation.lock").c_str(), O_RDWR | O_CREAT, 0644);
        if (fd < 0 || flock(fd, LOCK_EX) != 0)
            _exit(1);
        sleep(2);
        _exit(0);
    }
    expect(holder > 0, "the lock holder did not start");
    bool held = false;
    for (int i = 0; i < 50 && !held; ++i) {
        const int fd = open((root + "/generation.lock").c_str(), O_RDWR);
        if (fd >= 0) {
            if (flock(fd, LOCK_SH | LOCK_NB) != 0)
                held = true;
            else
                flock(fd, LOCK_UN);
            close(fd);
        }
        if (!held)
            usleep(10000);
    }
    const zlyme::Publication busy = zlyme::read_publication(root + "/empty-list", root + "/side-gen");
    expect(held && busy.kind == zlyme::GenerationKind::Busy && !busy.registry_ok,
           "a locked publication was read");
    if (holder > 0) {
        kill(holder, SIGTERM);
        waitpid(holder, nullptr, 0);
    }

    mkpath(a + "/Roms/Nintendo Entertainment System (FC)");
    const zlyme::LibraryView hidden =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    const zlyme::LibraryView shown =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems, nullptr, true);
    expect(shown.systems.size() > hidden.systems.size(), "empty systems stayed hidden when asked to show");

    mkpath(a + "/Bios/PICO");
    write_file(a + "/Bios/PICO/pico8_64", "bin");
    write_file(a + "/Bios/PICO/pico8.dat", "dat");
    mkpath(a + "/Pico-8-native/bbs/carts");
    write_file(a + "/Pico-8-native/bbs/carts/splore.p8", "cart");
    write_file(a + "/Pico-8-native/bbs/carts/temp-skip.p8", "tmp");
    setenv("ZLYME_PICO_BBS", (a + "/Pico-8-native/bbs").c_str(), 1);
    const zlyme::LibraryView pico =
        zlyme::scan_libraries(root + "/libraries", root + "/bios-generation", systems);
    expect(games_named(pico, "splore.p8") == 1, "a finished Splore cart was not listed");
    expect(games_named(pico, "temp-skip.p8") == 0, "a partial Splore cart was listed");
    unsetenv("ZLYME_PICO_BBS");

    rm_tree(root);
    if (fails)
        return 1;
    std::printf("library scan ok\n");
    return 0;
}
