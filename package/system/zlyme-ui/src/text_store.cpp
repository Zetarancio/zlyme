#include "text_store.h"

#include <cerrno>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {

bool text_utf8_ok(const std::string& text) {
    const auto* bytes = reinterpret_cast<const unsigned char*>(text.data());
    std::size_t i = 0;
    while (i < text.size()) {
        const unsigned char lead = bytes[i];
        std::size_t need = 0;
        if (lead <= 0x7f) {
            i += 1;
            continue;
        }
        if ((lead & 0xe0) == 0xc0 && lead >= 0xc2)
            need = 1;
        else if ((lead & 0xf0) == 0xe0)
            need = 2;
        else if ((lead & 0xf8) == 0xf0 && lead <= 0xf4)
            need = 3;
        else
            return false;
        if (i + need >= text.size())
            return false;
        for (std::size_t n = 1; n <= need; ++n) {
            if ((bytes[i + n] & 0xc0) != 0x80)
                return false;
        }
        if (lead == 0xe0 && bytes[i + 1] < 0xa0)
            return false;
        if (lead == 0xed && bytes[i + 1] >= 0xa0)
            return false;
        if (lead == 0xf0 && bytes[i + 1] < 0x90)
            return false;
        if (lead == 0xf4 && bytes[i + 1] >= 0x90)
            return false;
        i += 1 + need;
    }
    return true;
}

bool text_unescape(const std::string& in, std::string* out) {
    out->clear();
    for (std::size_t i = 0; i < in.size(); ++i) {
        const char ch = in[i];
        if (ch == '\0' || ch == '\n' || ch == '\r' || ch == '\t')
            return false;
        if (ch != '\\') {
            out->push_back(ch);
            continue;
        }
        if (i + 1 >= in.size())
            return false;
        const char esc = in[++i];
        if (esc == '\\')
            out->push_back('\\');
        else if (esc == 't')
            out->push_back('\t');
        else if (esc == 'n')
            out->push_back('\n');
        else if (esc == 'r')
            out->push_back('\r');
        else
            return false;
    }
    return text_utf8_ok(*out);
}

std::string text_escape(const std::string& in) {
    std::string out;
    for (unsigned char ch : in) {
        if (ch == '\\')
            out += "\\\\";
        else if (ch == '\t')
            out += "\\t";
        else if (ch == '\n')
            out += "\\n";
        else if (ch == '\r')
            out += "\\r";
        else
            out.push_back(static_cast<char>(ch));
    }
    return out;
}

int text_schema_of(const std::string& line, const char* prefix) {
    if (prefix == nullptr)
        return -1;
    const std::size_t length = std::char_traits<char>::length(prefix);
    if (line.compare(0, length, prefix) != 0)
        return -1;
    const std::string number = line.substr(length);
    if (number.empty() || number.size() > 9)
        return -1;
    int value = 0;
    for (char ch : number) {
        if (ch < '0' || ch > '9')
            return -1;
        value = value * 10 + (ch - '0');
    }
    return value < 1 ? -1 : value;
}

bool text_split_fields(const std::string& line, std::vector<std::string>* fields) {
    fields->clear();
    std::string current;
    for (std::size_t i = 0; i < line.size(); ++i) {
        if (line[i] == '\\') {
            if (i + 1 >= line.size())
                return false;
            current.push_back('\\');
            current.push_back(line[++i]);
            continue;
        }
        if (line[i] == '\t') {
            fields->push_back(std::move(current));
            current.clear();
            continue;
        }
        current.push_back(line[i]);
    }
    fields->push_back(std::move(current));
    return true;
}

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
