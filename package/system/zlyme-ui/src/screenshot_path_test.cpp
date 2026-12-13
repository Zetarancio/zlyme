#include "screenshot_path.h"

#include <fstream>
#include <iostream>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

int main() {
    bool ok = true;
    auto require = [&](bool condition, const char* message) {
        if (!condition) {
            std::cerr << message << '\n';
            ok = false;
        }
    };
    const std::string dir = std::string("/tmp/zlyme-ui-shot-") + std::to_string(getpid());
    require(mkdir(dir.c_str(), 0755) == 0, "mkdir");
    const std::string path = dir + "/frame.png";
    std::string err;
    require(claim_screenshot_path(path, &err), "claim a new path");
    require(!claim_screenshot_path(path, &err), "a second claim does not replace the file");
    require(err.find("exists") != std::string::npos, "the existing path is named");
    {
        std::ifstream in(path);
        std::string body((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
        require(body.empty(), "the claim does not pretend the image is written");
    }
    abandon_screenshot_path(path);
    require(access(path.c_str(), F_OK) != 0, "abandon removes the empty file");
    require(!claim_screenshot_path(dir + "/missing/frame.png", &err), "a missing directory fails");
    require(!claim_screenshot_path("", &err), "an empty path fails");
    rmdir(dir.c_str());
    return ok ? 0 : 1;
}
