#include "session_error.h"

#include <cerrno>
#include <cstddef>
#include <fcntl.h>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

constexpr std::size_t kMaxRecordBytes = 128;

std::string parent_dir(const std::string& path) {
    const std::string::size_type slash = path.rfind('/');
    if (slash == std::string::npos)
        return ".";
    if (slash == 0)
        return "/";
    return path.substr(0, slash);
}

bool trusted_parent(const std::string& path) {
    struct stat st;
    if (lstat(parent_dir(path).c_str(), &st) != 0)
        return false;
    if (!S_ISDIR(st.st_mode) || S_ISLNK(st.st_mode))
        return false;
    if (st.st_uid != geteuid())
        return false;
    if ((st.st_mode & (S_IWGRP | S_IWOTH)) != 0)
        return false;
    return true;
}

bool same_regular(const struct stat& left, const struct stat& right) {
    return S_ISREG(left.st_mode) && S_ISREG(right.st_mode) && left.st_dev == right.st_dev &&
           left.st_ino == right.st_ino;
}

void unlink_if_same(const std::string& path, const struct stat& opened) {
    if (!trusted_parent(path))
        return;
    struct stat named;
    if (lstat(path.c_str(), &named) != 0)
        return;
    if (!same_regular(named, opened))
        return;
    unlink(path.c_str());
}

bool read_bounded(int fd, std::string* body) {
    body->clear();
    char buf[64];
    while (body->size() <= kMaxRecordBytes) {
        const ssize_t n = read(fd, buf, sizeof buf);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            body->clear();
            return false;
        }
        if (n == 0)
            return body->size() <= kMaxRecordBytes;
        body->append(buf, static_cast<std::size_t>(n));
    }
    body->clear();
    return false;
}

bool next_line(const std::string& body, std::size_t* offset, std::string* line) {
    if (*offset > body.size())
        return false;
    const std::string::size_type nl = body.find('\n', *offset);
    if (nl == std::string::npos) {
        if (*offset == body.size())
            return false;
        *line = body.substr(*offset);
        *offset = body.size();
        return true;
    }
    *line = body.substr(*offset, nl - *offset);
    *offset = nl + 1;
    return true;
}

std::string message_for(const std::string& body) {
    std::size_t offset = 0;
    std::string header;
    std::string kind;
    std::string end;
    std::string extra;
    if (!next_line(body, &offset, &header) || !next_line(body, &offset, &kind) ||
        !next_line(body, &offset, &end))
        return {};
    if (next_line(body, &offset, &extra) || offset != body.size())
        return {};
    if (header != "zlyme-ui-error 1" || end != "end")
        return {};
    if (kind == "kind=launch-rejected")
        return "Launch rejected";
    if (kind == "kind=pak-failed")
        return "Game could not start";
    if (kind == "kind=reset-done")
        return "Settings were reset";
    if (kind == "kind=reset-failed")
        return "The reset did not finish. Some settings may have changed.";
    if (kind == "kind=restore-failed")
        return "The backup was not fully restored. Try again or restart.";
    return {};
}

}  // namespace

std::string take_session_error(const std::string& path) {
    struct stat named;
    if (lstat(path.c_str(), &named) != 0)
        return {};
    if (S_ISLNK(named.st_mode) || !S_ISREG(named.st_mode))
        return {};
    if (!trusted_parent(path))
        return {};
    const int fd = open(path.c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0)
        return {};
    struct stat opened;
    if (fstat(fd, &opened) != 0 || !S_ISREG(opened.st_mode) || !same_regular(named, opened)) {
        close(fd);
        return {};
    }
    std::string body;
    const bool bounded = read_bounded(fd, &body);
    close(fd);
    unlink_if_same(path, opened);
    if (!bounded)
        return {};
    return message_for(body);
}

}  // namespace zlyme
