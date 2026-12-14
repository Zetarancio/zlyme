#include "os_status.h"

#include <cstdio>

namespace zlyme {
namespace {

int read_command(const char* command) {
    FILE* pipe = popen(command, "r");
    int value = -1;
    if (pipe == nullptr)
        return -1;
    if (std::fscanf(pipe, "%d", &value) != 1)
        value = -1;
    if (pclose(pipe) != 0)
        return -1;
    return value;
}

}  // namespace

Status read_os_status() {
    Status status;
    const int volume = read_command("zlyme-audio getSystemVolume");
    const int brightness = read_command("zlyme-brightness get");
    if (volume < 0 || volume > 100 || brightness < 0 || brightness > 10)
        return status;
    status.volume = volume;
    status.brightness = brightness;
    status.known = true;
    return status;
}

}  // namespace zlyme
