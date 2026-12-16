#include "text_store.h"

#include <cerrno>
#include <string>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

std::string dirname_of(const std::string& path) {
    const auto slash = path.find_last_of('/');
    if (slash == std::string::npos)
        return ".";
    if (slash == 0)
        return "/";
    return path.substr(0, slash);
}

bool real_dir(const std::string& path) {
    struct stat st;
    return lstat(path.c_str(), &st) == 0 && S_ISDIR(st.st_mode) && !S_ISLNK(st.st_mode);
}

TextFault take(TextFault* fault, TextFault which) {
    if (fault == nullptr || *fault != which)
        return TextFault::None;
    *fault = TextFault::None;
    return which;
}

}  // namespace

TextRead read_regular(const std::string& path, std::string* body, std::size_t max_bytes) {
    body->clear();
    struct stat st;
    if (lstat(path.c_str(), &st) != 0)
        return errno == ENOENT ? TextRead::Absent : TextRead::Unreadable;
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))
        return TextRead::Invalid;
    const int fd = open(path.c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
        return errno == ENOENT ? TextRead::Absent : TextRead::Unreadable;
    struct stat opened;
    if (fstat(fd, &opened) != 0 || !S_ISREG(opened.st_mode)) {
        close(fd);
        return TextRead::Invalid;
    }
    char buf[4096];
    while (body->size() <= max_bytes) {
        const ssize_t n = read(fd, buf, sizeof buf);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            close(fd);
            body->clear();
            return TextRead::Unreadable;
        }
        if (n == 0) {
            close(fd);
            if (body->size() > max_bytes) {
                body->clear();
                return TextRead::Invalid;
            }
            return TextRead::Ok;
        }
        body->append(buf, static_cast<std::size_t>(n));
    }
    close(fd);
    body->clear();
    return TextRead::Invalid;
}

TextResult publish_bytes(const std::string& path, const std::string& body, const std::string& temp_prefix,
                         bool live_ready, bool live_unreadable, bool live_blocked, TextFault* fault,
                         std::string* error) {
    auto reject = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return TextResult::Rejected;
    };
    auto io = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return TextResult::IoError;
    };
    if (path.empty() || path.find('\0') != std::string::npos || path.front() != '/')
        return reject("path");
    if (live_unreadable)
        return io("unreadable");
    if (live_blocked)
        return reject("blocked");
    if (!live_ready)
        return reject("live");
    const std::string parent = dirname_of(path);
    if (!real_dir(parent)) {
        const std::string grand = dirname_of(parent);
        if (!real_dir(grand) || mkdir(parent.c_str(), 0755) != 0 || !real_dir(parent))
            return reject("directory");
    }
    std::string tmpl = parent + "/" + temp_prefix;
    const int fd = mkstemp(tmpl.data());
    if (fd < 0)
        return io("temp");
    auto fail_temp = [&](const char* why) {
        close(fd);
        unlink(tmpl.c_str());
        return io(why);
    };
    std::size_t wrote = 0;
    while (wrote < body.size()) {
        ssize_t n = 0;
        if (take(fault, TextFault::ZeroWrite) == TextFault::ZeroWrite)
            n = 0;
        else
            n = write(fd, body.data() + wrote, body.size() - wrote);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            return fail_temp("write");
        }
        if (n == 0)
            return fail_temp("write");
        wrote += static_cast<std::size_t>(n);
    }
    int synced = 0;
    if (take(fault, TextFault::Fsync) == TextFault::Fsync) {
        synced = -1;
        errno = EIO;
    } else {
        synced = fsync(fd);
    }
    if (synced != 0)
        return fail_temp("fsync");
    if (close(fd) != 0) {
        unlink(tmpl.c_str());
        return io("write");
    }
    if (take(fault, TextFault::Rename) == TextFault::Rename) {
        unlink(tmpl.c_str());
        return io("rename");
    }
    if (rename(tmpl.c_str(), path.c_str()) != 0) {
        unlink(tmpl.c_str());
        return io("rename");
    }
    bool dir_open_fault = take(fault, TextFault::DirOpen) == TextFault::DirOpen;
    bool dir_sync_fault = take(fault, TextFault::DirSync) == TextFault::DirSync;
    if (!dir_open_fault && !dir_sync_fault) {
        const int dir = open(parent.c_str(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (dir < 0) {
            dir_open_fault = true;
        } else {
            const int dir_synced = fsync(dir);
            const int err = errno;
            close(dir);
            if (dir_synced != 0 && err != EINVAL && err != ENOTSUP && err != EOPNOTSUPP)
                dir_sync_fault = true;
        }
    }
    if (dir_open_fault || dir_sync_fault) {
        if (error != nullptr)
            *error = dir_open_fault ? "directory open" : "directory sync";
        return TextResult::Uncertain;
    }
    return TextResult::Published;
}

}  // namespace zlyme
