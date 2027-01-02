#include "prefs.h"

#include <cstdio>
#include <fstream>
#include <string>
#include <unistd.h>

#include <sys/stat.h>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "prefs: %s\n", msg);
        fails += 1;
    }
}

static std::string read_all(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    return std::string((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
}

static void write_raw(const std::string& path, const std::string& body) {
    std::ofstream out(path, std::ios::binary | std::ios::trunc);
    out << body;
}

int main() {
    char dir[] = "/tmp/zlyme-prefs-XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string root(dir);
    const std::string path = root + "/prefs.tsv";
    std::string error;

    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Absent, "a missing file was not absent");
    expect(zlyme::preference_key_ok("uuid-a", "Roms/GB/One.gb"), "a durable key was rejected");
    expect(!zlyme::preference_key_ok("", "Roms/GB/One.gb"), "an empty volume was accepted");
    expect(!zlyme::preference_key_ok("-", "Roms/GB/One.gb"), "a dash volume was accepted");
    expect(!zlyme::preference_key_ok("ambiguous", "Roms/GB/One.gb"), "an ambiguous volume was accepted");
    expect(!zlyme::preference_key_ok("uuid-a", "/Roms/One.gb"), "an absolute path was accepted");
    expect(!zlyme::preference_key_ok("uuid-a", "Roms/../One.gb"), "a parent segment was accepted");

    zlyme::PrefsRow one{"uuid-a", "Roms/GB/One.gb", "gambatte", {}};
    zlyme::PrefsRow two{"uuid-b", "Roms/GB/One.gb", "mgba", {"kept"}};
    zlyme::PrefsRow escaped{"uuid-a", "Roms/GB/A\tB.gb", "sameboy", {}};
    expect(zlyme::publish_prefs(path, {one, two, escaped}, &error) == zlyme::PublishResult::Published,
           "a valid file was not published");
    const std::string live = read_all(path);
    expect(live.find("zlyme-prefs 1\n") == 0, "the schema line was not first");
    expect(live.size() >= 4 && live.compare(live.size() - 4, 4, "end\n") == 0, "the end line was missing");
    expect(live.find("A\\tB.gb") != std::string::npos, "a tab was not escaped");
    expect(live.find("\tkept\n") != std::string::npos, "an unknown field was dropped");
    const zlyme::PrefsFile round = zlyme::load_prefs(path);
    expect(round.status == zlyme::PrefsStatus::Ready && round.rows.size() == 3, "the round trip changed the rows");
    const zlyme::PrefsRow* found = zlyme::find_pref(round, "uuid-b", "Roms/GB/One.gb");
    expect(found != nullptr && found->emulator == "mgba" && found->extra.size() == 1 && found->extra[0] == "kept",
           "a second card with the same relative path did not stay distinct");
    expect(zlyme::find_pref(round, "uuid-a", "Roms/GB/A\tB.gb") != nullptr, "an escaped relative path did not load");
    zlyme::PrefsRow folder{"uuid-a", "Roms/GB/Folder", "inherit", {"governor=play"}};
    zlyme::PrefsRow nested{"uuid-a", "Roms/GB/Folder/Game.gb", "mgba", {}};
    zlyme::PrefsRow system{"uuid-a", "Roms/GB", "gambatte", {"governor=heavy"}};
    expect(zlyme::publish_prefs(path, {folder, nested, system}, &error) == zlyme::PublishResult::Published,
           "inherited preference rows were not published");
    const zlyme::PrefsFile inherited = zlyme::load_prefs(path);
    const zlyme::PrefsRow* rom = zlyme::resolve_pref(inherited, "uuid-a", "Roms/GB/Folder/Game.gb", "Roms/GB");
    expect(rom != nullptr && rom->emulator == "mgba", "a ROM override did not win inheritance");
    const zlyme::PrefsRow* parent =
        zlyme::resolve_pref(inherited, "uuid-a", "Roms/GB/Folder/Other.gb", "Roms/GB");
    expect(parent != nullptr && zlyme::pref_governor(*parent) == "play",
           "the nearest folder governor was not inherited");
    const zlyme::PrefsRow* tag = zlyme::resolve_pref(inherited, "uuid-a", "Roms/GB/Direct.gb", "Roms/GB");
    expect(tag != nullptr && tag->emulator == "gambatte" && zlyme::pref_governor(*tag) == "heavy",
           "the system override was not inherited");
    zlyme::PrefsRow cleared{"uuid-a", "Roms/GB/Folder/Game.gb", "inherit", {}};
    expect(zlyme::publish_prefs(path, {folder, cleared, system}, &error) == zlyme::PublishResult::Published,
           "an inherit ROM row was not published");
    const zlyme::PrefsFile skipped = zlyme::load_prefs(path);
    expect(zlyme::resolve_emulator(skipped, "uuid-a", "Roms/GB/Folder/Game.gb", "Roms/GB") == "gambatte",
           "an inherit ROM row hid the system emulator");
    expect(zlyme::resolve_governor(skipped, "uuid-a", "Roms/GB/Folder/Game.gb", "Roms/GB") == "play",
           "an inherit ROM row hid the folder governor");
    expect(!zlyme::governor_ok("turbo"), "an unsupported governor was accepted");
    expect(zlyme::governor_ok("smart"), "a supported governor was rejected");
    write_raw(path, live);

    write_raw(path + ".tmp", "zlyme-prefs 1\nuuid-a\tRoms/GB/Other.gb\tmgba\nend\n");
    expect(zlyme::find_pref(zlyme::load_prefs(path), "uuid-a", "Roms/GB/Other.gb") == nullptr,
           "a temporary file was loaded");
    expect(read_all(path) == live, "loading a temporary file changed the live file");

    const std::string before = read_all(path);
    write_raw(path, "zlyme-prefs 1\nuuid-a\tRoms/GB/One.gb\tgambatte\n");
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Invalid, "a missing end line was accepted");
    expect(zlyme::publish_prefs(path, {one}, &error) == zlyme::PublishResult::Rejected, "an invalid file was replaced");
    expect(read_all(path) == "zlyme-prefs 1\nuuid-a\tRoms/GB/One.gb\tgambatte\n", "a rejected write changed an invalid file");

    write_raw(path, "zlyme-prefs 2\nuuid-a\tRoms/GB/One.gb\tgambatte\nend\n");
    const zlyme::PrefsFile newer = zlyme::load_prefs(path);
    expect(newer.status == zlyme::PrefsStatus::Newer && zlyme::find_pref(newer, "uuid-a", "Roms/GB/One.gb") != nullptr,
           "a newer schema was not readable");
    expect(zlyme::publish_prefs(path, {one}, &error) == zlyme::PublishResult::Rejected, "a newer schema was rewritten");
    expect(read_all(path).find("zlyme-prefs 2\n") == 0, "a rejected rewrite changed the newer schema");

    write_raw(path, "zlyme-prefs 1\nuuid-a\tRoms/GB/One.gb\tgambatte\nuuid-a\tRoms/GB/One.gb\tmgba\nend\n");
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Invalid, "a duplicate key was accepted");
    std::string huge(1025, 'a');
    write_raw(path, "zlyme-prefs 1\nuuid-a\t" + huge + "\tgambatte\nend\n");
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Invalid, "an oversized line was accepted");
    write_raw(path, std::string(70 * 1024, 'x'));
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Invalid, "an oversized file was accepted");
    write_raw(path, std::string("zlyme-prefs 1\n\0end\n", 19));
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Invalid, "a NUL was accepted");
    write_raw(path, "zlyme-prefs 1\nuuid-a\tRoms/GB/One.gb\tgambatte\rend\n");
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Invalid, "a CR was accepted");

    write_raw(path, before);
    expect(zlyme::load_prefs(path).status == zlyme::PrefsStatus::Ready, "the restored file did not load");
    const std::string kept = read_all(path);
    zlyme::PrefsRow bad = one;
    bad.extra.push_back(std::string("\xff", 1));
    expect(zlyme::publish_prefs(path, {bad}, &error) == zlyme::PublishResult::Rejected,
           "an invalid extra field was published");
    expect(read_all(path) == kept, "an invalid extra field changed the live file");
    bad.extra = {std::string("a\0b", 3)};
    expect(zlyme::publish_prefs(path, {bad}, &error) == zlyme::PublishResult::Rejected, "a NUL extra field was published");
    expect(read_all(path) == kept, "a NUL extra field changed the live file");
    expect(zlyme::publish_prefs(path, {one, one}, &error) == zlyme::PublishResult::Rejected,
           "a duplicate candidate was published");
    expect(read_all(path) == kept, "a duplicate candidate changed the live file");
    zlyme::prefs_set_fault(zlyme::PrefsFault::ZeroWrite);
    expect(zlyme::publish_prefs(path, {one}, &error) == zlyme::PublishResult::IoError, "a zero-length write replaced the file");
    expect(read_all(path) == kept, "a zero-length write changed the live file");
    zlyme::prefs_set_fault(zlyme::PrefsFault::Fsync);
    expect(zlyme::publish_prefs(path, {one}, &error) == zlyme::PublishResult::IoError, "an fsync failure replaced the file");
    expect(read_all(path) == kept, "an fsync failure changed the live file");
    zlyme::prefs_set_fault(zlyme::PrefsFault::Rename);
    expect(zlyme::publish_prefs(path, {one}, &error) == zlyme::PublishResult::IoError, "a rename failure replaced the file");
    expect(read_all(path) == kept, "a rename failure changed the live file");
    zlyme::prefs_set_fault(zlyme::PrefsFault::DirSync);
    expect(zlyme::publish_prefs(path, {two}, &error) == zlyme::PublishResult::Uncertain,
           "a directory sync failure was reported as unpublished");
    expect(read_all(path).find("uuid-b") != std::string::npos, "an uncertain publish left the old bytes");
    write_raw(path, kept);
    zlyme::prefs_set_fault(zlyme::PrefsFault::DirOpen);
    expect(zlyme::publish_prefs(path, {two}, &error) == zlyme::PublishResult::Uncertain,
           "a directory open failure was ignored");
    write_raw(path, kept);
    if (chmod(root.c_str(), 0555) == 0) {
        expect(zlyme::publish_prefs(path, {one}, &error) == zlyme::PublishResult::IoError,
               "a read-only directory accepted a write");
        expect(read_all(path) == before, "a failed write replaced the live file");
        chmod(root.c_str(), 0755);
    }
    if (symlink(path.c_str(), (root + "/link").c_str()) == 0) {
        expect(zlyme::load_prefs(root + "/link").status == zlyme::PrefsStatus::Invalid, "a symlink was followed");
        expect(zlyme::publish_prefs(root + "/link", {one}, &error) == zlyme::PublishResult::Rejected,
               "a symlink was replaced");
    }

    unlink(path.c_str());
    unlink((path + ".tmp").c_str());
    unlink((root + "/link").c_str());
    rmdir(root.c_str());
    if (fails != 0)
        return 1;
    std::printf("prefs ok\n");
    return 0;
}
