#include "launch_record.h"

#include <cstdio>
#include <fstream>
#include <string>
#include <unistd.h>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "launch: %s\n", msg);
        fails += 1;
    }
}

static std::string read_all(const std::string& path) {
    std::ifstream in(path);
    return std::string((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
}

int main() {
    char dir[] = "/tmp/zlyme-launch-XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string root(dir);
    const std::string dest = root + "/next";
    std::string error;
    expect(zlyme::write_launch_record(dest, "/pak/GB.pak/launch.sh", root + "/My Game.gb", &error),
           "a spaced path was rejected");
    expect(read_all(dest) == "ZLYME1\n2\n/pak/GB.pak/launch.sh\n" + root + "/My Game.gb\n",
           "the record fields were wrong");
    expect(!zlyme::write_launch_record(dest, "relative/launch.sh", "", &error), "a relative pak was accepted");
    expect(read_all(dest).find("ZLYME1\n2\n") == 0, "a rejected write replaced the record");
    expect(!zlyme::write_launch_record(dest, "/pak/GB.pak/launch.sh", std::string("bad\nbad"), &error),
           "a newline in a path was accepted");
    unlink(dest.c_str());
    rmdir(root.c_str());
    if (fails)
        return 1;
    std::printf("launch record ok\n");
    return 0;
}
