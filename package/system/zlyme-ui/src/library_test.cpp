#include "library.h"

#include <cstdio>
#include <fstream>
#include <string>
#include <sys/stat.h>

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

int main() {
    char dir[] = "/tmp/zlyme-lib-XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string root(dir);
    const std::string a = root + "/card-a";
    const std::string b = root + "/card-b";
    mkpath(a + "/Roms/Game Boy (GB)");
    mkpath(b + "/Roms/Game Boy (GB)");
    mkpath(a + "/Roms/Empty (E)");
    write_file(a + "/Roms/Game Boy (GB)/same.gb", "a");
    write_file(b + "/Roms/Game Boy (GB)/same.gb", "b");
    write_file(a + "/Roms/Game Boy (GB)/.hidden.gb", "no");
    mkpath(a + "/Roms/Game Boy (GB)/not-a-rom");
    write_file(root + "/libraries", a + "\n" + b + "\n");
    write_file(root + "/bios-generation", "3\n");

    const zlyme::LibraryView view = zlyme::scan_libraries(root + "/libraries", root + "/bios-generation");
    expect(view.registry_ok, "registry was not read");
    expect(view.generation == 3, "generation was not read");
    expect(!view.empty, "games were missed");
    int same = 0;
    for (const zlyme::GameRow& game : view.games) {
        if (game.name == "same.gb")
            same += 1;
        expect(game.path.find(game.library) == 0, "identity dropped the library");
    }
    expect(same == 2, "the same title on two cards collapsed");
    expect(view.systems.size() >= 2, "system rows were dropped");

    const zlyme::LibraryView missing = zlyme::scan_libraries(root + "/absent", root + "/bios-generation");
    expect(!missing.registry_ok, "a missing registry looked like an empty library");
    expect(missing.games.empty(), "a missing registry invented games");

    write_file(root + "/empty-list", "");
    const zlyme::LibraryView empty = zlyme::scan_libraries(root + "/empty-list", root + "/missing-gen");
    expect(empty.registry_ok && empty.empty, "an empty registry was not empty");
    expect(empty.generation == 0, "a missing generation was not zero");

    if (fails)
        return 1;
    std::printf("library scan ok\n");
    return 0;
}
