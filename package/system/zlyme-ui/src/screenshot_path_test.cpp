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
    SDL_Surface* surface = SDL_CreateSurface(2, 2, SDL_PIXELFORMAT_RGBA32);
    require(surface != nullptr, "surface");
    if (surface != nullptr) {
        const std::string kept = dir + "/kept.png";
        {
            std::ofstream out(kept, std::ios::binary);
            out << "kept-bytes";
        }
        std::string err;
        require(!save_png_exclusive(surface, kept, &err), "existing path is refused");
        {
            std::ifstream in(kept);
            std::string body((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
            require(body == "kept-bytes", "existing bytes stay");
        }
        const std::string path = dir + "/frame.png";
        require(save_png_exclusive(surface, path, &err), "new path is written");
        {
            std::ifstream in(path, std::ios::binary);
            char magic[8] = {};
            in.read(magic, 8);
            require(in.gcount() == 8 && magic[0] == char(0x89) && magic[1] == 'P', "png magic");
        }
        require(!save_png_exclusive(surface, path, &err), "second write does not replace the png");
        const std::string missing = dir + "/absent.png";
        const std::string link = dir + "/link.png";
        require(symlink(missing.c_str(), link.c_str()) == 0, "symlink");
        require(!save_png_exclusive(surface, link, &err), "a symlink is not followed");
        require(access(missing.c_str(), F_OK) != 0, "the symlink target was not created");
        require(!save_png_exclusive(surface, "", &err), "an empty path fails");
        SDL_DestroySurface(surface);
    }
    unlink((dir + "/kept.png").c_str());
    unlink((dir + "/frame.png").c_str());
    unlink((dir + "/link.png").c_str());
    rmdir(dir.c_str());
    return ok ? 0 : 1;
}
