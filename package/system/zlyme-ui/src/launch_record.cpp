#include "launch_record.h"

#include <cstdio>
#include <unistd.h>

namespace zlyme {
namespace {

bool text_ok(const std::string& text, bool exe) {
    if (text.empty() || text.size() > 4095)
        return false;
    for (unsigned char ch : text) {
        if (ch < 0x20 && ch != '\t')
            return false;
        if (ch == 0x7f)
            return false;
    }
    if (!exe)
        return true;
    if (text.front() != '/')
        return false;
    return text.size() >= 10 && text.compare(text.size() - 10, 10, "/launch.sh") == 0;
}

}  // namespace

bool write_launch_record(const std::string& dest, const std::string& exe, const std::string& rom,
                         std::string* error) {
    auto fail = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return false;
    };
    if (dest.empty() || !text_ok(exe, true))
        return fail("executable");
    const bool with_rom = !rom.empty();
    if (with_rom && !text_ok(rom, false))
        return fail("rom");
    std::string tmpl = dest + ".XXXXXX";
    if (tmpl.size() >= 512)
        return fail("path");
    int fd = mkstemp(tmpl.data());
    if (fd < 0)
        return fail("temp");
    FILE* file = fdopen(fd, "w");
    if (file == nullptr) {
        close(fd);
        unlink(tmpl.c_str());
        return fail("temp");
    }
    const int argc = with_rom ? 2 : 1;
    if (fprintf(file, "ZLYME1\n%d\n%s\n", argc, exe.c_str()) < 0 ||
        (with_rom && fprintf(file, "%s\n", rom.c_str()) < 0) || fflush(file) != 0 ||
        fsync(fileno(file)) != 0) {
        fclose(file);
        unlink(tmpl.c_str());
        return fail("write");
    }
    if (fclose(file) != 0) {
        unlink(tmpl.c_str());
        return fail("write");
    }
    if (rename(tmpl.c_str(), dest.c_str()) != 0) {
        unlink(tmpl.c_str());
        return fail("rename");
    }
    return true;
}

}  // namespace zlyme
