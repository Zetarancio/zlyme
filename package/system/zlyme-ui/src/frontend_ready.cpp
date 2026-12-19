#include "frontend_ready.h"

#include <cerrno>
#include <cstring>
#include <string>

#include <fcntl.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

bool zlyme_publish_software_ready(const char* path, const char* frontend) {
    if (path == nullptr || path[0] == '\0' || frontend == nullptr || frontend[0] == '\0')
        return false;
    if (std::strchr(frontend, '\n') != nullptr || std::strchr(frontend, '\r') != nullptr)
        return false;
    struct stat st;
    if (lstat(path, &st) == 0 && S_ISLNK(st.st_mode))
        return false;
    const std::string full(path);
    const std::string::size_type slash = full.find_last_of('/');
    if (slash == std::string::npos || slash == 0)
        return false;
    std::string pattern = full.substr(0, slash) + "/frontend-ready.XXXXXX";
    std::string body = std::string("frontend=") + frontend +
                       "\nsignal=software-ready\nnot-physical-scanout\n";
    int fd = mkstemp(pattern.data());
    if (fd < 0)
        return false;
    const char* data = body.data();
    size_t left = body.size();
    while (left > 0) {
        const ssize_t n = write(fd, data, left);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0) {
            close(fd);
            unlink(pattern.c_str());
            return false;
        }
        data += n;
        left -= static_cast<size_t>(n);
    }
    if (close(fd) != 0) {
        unlink(pattern.c_str());
        return false;
    }
    if (rename(pattern.c_str(), path) != 0) {
        unlink(pattern.c_str());
        return false;
    }
    return true;
}
