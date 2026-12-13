#include "screenshot_path.h"

#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

bool claim_screenshot_path(const std::string& path, std::string* err) {
    if (path.empty() || path.back() == '/') {
        *err = "screenshot path is empty";
        return false;
    }
    const int fd = open(path.c_str(), O_CREAT | O_EXCL | O_WRONLY, 0644);
    if (fd < 0) {
        if (errno == EEXIST)
            *err = "screenshot path already exists";
        else
            *err = std::strerror(errno);
        return false;
    }
    if (close(fd) != 0) {
        *err = std::strerror(errno);
        unlink(path.c_str());
        return false;
    }
    return true;
}

void abandon_screenshot_path(const std::string& path) {
    if (!path.empty())
        unlink(path.c_str());
}
