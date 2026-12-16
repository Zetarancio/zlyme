#include "prefs.h"

#include <cerrno>
#include <cstring>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

constexpr int kSchema = 1;
constexpr std::size_t kMaxLine = 1024;
constexpr std::size_t kMaxFile = 64 * 1024;

#ifdef ZLYME_UI_HOST_TEST
PrefsFault prefs_fault = PrefsFault::None;
#endif

bool utf8_ok(const std::string& text) {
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

bool unescape(const std::string& in, std::string* out) {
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
    return utf8_ok(*out) && out->find('\0') == std::string::npos;
}

std::string escape(const std::string& in) {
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

bool relative_ok(const std::string& path) {
    if (path.empty() || path.front() == '/' || path.back() == '/')
        return false;
    std::size_t start = 0;
    while (start < path.size()) {
        const std::size_t slash = path.find('/', start);
        const std::string part = path.substr(start, slash == std::string::npos ? std::string::npos : slash - start);
        if (part.empty() || part == "." || part == "..")
            return false;
        if (slash == std::string::npos)
            break;
        start = slash + 1;
    }
    return true;
}

bool emulator_ok(const std::string& id) {
    if (id.empty() || id == "-" || id.size() > 128)
        return false;
    for (unsigned char ch : id) {
        if (ch <= 0x20 || ch == 0x7f)
            return false;
    }
    return utf8_ok(id);
}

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

PrefsFile marked(PrefsStatus status) {
    PrefsFile file;
    file.status = status;
    return file;
}

bool split_fields(const std::string& line, std::vector<std::string>* fields) {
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
            fields->push_back(current);
            current.clear();
            continue;
        }
        current.push_back(line[i]);
    }
    fields->push_back(current);
    return true;
}

PrefsFile parse_prefs(const std::string& body) {
    if (body.size() > kMaxFile || body.find('\0') != std::string::npos || body.find('\r') != std::string::npos)
        return marked(PrefsStatus::Invalid);
    if (body.empty() || body.back() != '\n')
        return marked(PrefsStatus::Invalid);
    PrefsFile file;
    int schema = 0;
    bool saw_end = false;
    bool first = true;
    std::size_t at = 0;
    while (at < body.size()) {
        const std::size_t nl = body.find('\n', at);
        if (nl == std::string::npos)
            return marked(PrefsStatus::Invalid);
        const std::string line = body.substr(at, nl - at);
        if (line.size() > kMaxLine)
            return marked(PrefsStatus::Invalid);
        at = nl + 1;
        if (saw_end)
            return marked(PrefsStatus::Invalid);
        if (first) {
            first = false;
            if (line.compare(0, 12, "zlyme-prefs ") != 0)
                return marked(PrefsStatus::Invalid);
            const std::string number = line.substr(12);
            if (number.empty() || number.size() > 9)
                return marked(PrefsStatus::Invalid);
            int value = 0;
            for (char ch : number) {
                if (ch < '0' || ch > '9')
                    return marked(PrefsStatus::Invalid);
                value = value * 10 + (ch - '0');
            }
            if (value < 1)
                return marked(PrefsStatus::Invalid);
            schema = value;
            continue;
        }
        if (line == "end") {
            saw_end = true;
            continue;
        }
        std::vector<std::string> raw;
        if (!split_fields(line, &raw) || raw.size() < 3)
            return marked(PrefsStatus::Invalid);
        PrefsRow row;
        if (!unescape(raw[0], &row.volume) || !unescape(raw[1], &row.relative) ||
            !unescape(raw[2], &row.emulator))
            return marked(PrefsStatus::Invalid);
        if (!preference_key_ok(row.volume, row.relative) || !emulator_ok(row.emulator))
            return marked(PrefsStatus::Invalid);
        for (std::size_t i = 3; i < raw.size(); ++i) {
            std::string field;
            if (!unescape(raw[i], &field))
                return marked(PrefsStatus::Invalid);
            row.extra.push_back(std::move(field));
        }
        for (const PrefsRow& earlier : file.rows) {
            if (earlier.volume == row.volume && earlier.relative == row.relative)
                return marked(PrefsStatus::Invalid);
        }
        file.rows.push_back(std::move(row));
    }
    if (!saw_end || schema < 1)
        return marked(PrefsStatus::Invalid);
    file.status = schema > kSchema ? PrefsStatus::Newer : PrefsStatus::Ready;
    return file;
}

bool read_fd(int fd, std::string* body) {
    body->clear();
    char buf[4096];
    while (body->size() <= kMaxFile) {
        const ssize_t n = read(fd, buf, sizeof buf);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            return false;
        }
        if (n == 0)
            return true;
        body->append(buf, static_cast<std::size_t>(n));
    }
    return true;
}

std::string serialize(const std::vector<PrefsRow>& rows) {
    std::string body = "zlyme-prefs 1\n";
    for (const PrefsRow& row : rows) {
        body += escape(row.volume) + "\t" + escape(row.relative) + "\t" + escape(row.emulator);
        for (const std::string& field : row.extra)
            body += "\t" + escape(field);
        body += "\n";
    }
    body += "end\n";
    return body;
}

}  // namespace

bool preference_key_ok(const std::string& volume, const std::string& relative) {
    if (volume.empty() || volume == "-" || volume == "ambiguous")
        return false;
    if (!utf8_ok(volume) || !relative_ok(relative) || !utf8_ok(relative))
        return false;
    return true;
}

const PrefsRow* find_pref(const PrefsFile& file, const std::string& volume, const std::string& relative) {
    if (file.status != PrefsStatus::Ready && file.status != PrefsStatus::Newer)
        return nullptr;
    for (const PrefsRow& row : file.rows) {
        if (row.volume == volume && row.relative == relative)
            return &row;
    }
    return nullptr;
}

PrefsFile load_prefs(const std::string& path) {
    struct stat st;
    if (lstat(path.c_str(), &st) != 0)
        return marked(errno == ENOENT ? PrefsStatus::Absent : PrefsStatus::Unreadable);
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))
        return marked(PrefsStatus::Invalid);
    const int fd = open(path.c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
        return marked(errno == ENOENT ? PrefsStatus::Absent : PrefsStatus::Unreadable);
    struct stat opened;
    if (fstat(fd, &opened) != 0 || !S_ISREG(opened.st_mode)) {
        close(fd);
        return marked(PrefsStatus::Invalid);
    }
    std::string body;
    const bool got = read_fd(fd, &body);
    close(fd);
    if (!got)
        return marked(PrefsStatus::Unreadable);
    if (body.size() > kMaxFile)
        return marked(PrefsStatus::Invalid);
    return parse_prefs(body);
}

PublishResult publish_prefs(const std::string& path, const std::vector<PrefsRow>& rows, std::string* error) {
    auto reject = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return PublishResult::Rejected;
    };
    auto io = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return PublishResult::IoError;
    };
    if (path.empty() || path.find('\0') != std::string::npos || path.front() != '/')
        return reject("path");
    const std::string body = serialize(rows);
    const PrefsFile candidate = parse_prefs(body);
    if (candidate.status != PrefsStatus::Ready || candidate.rows.size() != rows.size())
        return reject("candidate");
    const std::string parent = dirname_of(path);
    if (!real_dir(parent)) {
        const std::string grand = dirname_of(parent);
        if (!real_dir(grand) || mkdir(parent.c_str(), 0755) != 0 || !real_dir(parent))
            return reject("directory");
    }
    const PrefsFile live = load_prefs(path);
    if (live.status == PrefsStatus::Unreadable)
        return io("unreadable");
    if (live.status == PrefsStatus::Invalid || live.status == PrefsStatus::Newer)
        return reject(live.status == PrefsStatus::Newer ? "schema" : "invalid");
    std::string tmpl = parent + "/.prefs.XXXXXX";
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
#ifdef ZLYME_UI_HOST_TEST
        if (prefs_fault == PrefsFault::ZeroWrite) {
            prefs_fault = PrefsFault::None;
            n = 0;
        } else
#endif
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
#ifdef ZLYME_UI_HOST_TEST
    if (prefs_fault == PrefsFault::Fsync) {
        prefs_fault = PrefsFault::None;
        synced = -1;
        errno = EIO;
    } else
#endif
        synced = fsync(fd);
    if (synced != 0)
        return fail_temp("fsync");
    if (close(fd) != 0) {
        unlink(tmpl.c_str());
        return io("write");
    }
#ifdef ZLYME_UI_HOST_TEST
    if (prefs_fault == PrefsFault::Rename) {
        prefs_fault = PrefsFault::None;
        unlink(tmpl.c_str());
        return io("rename");
    }
#endif
    if (rename(tmpl.c_str(), path.c_str()) != 0) {
        unlink(tmpl.c_str());
        return io("rename");
    }
    bool dir_open_fault = false;
    bool dir_sync_fault = false;
#ifdef ZLYME_UI_HOST_TEST
    if (prefs_fault == PrefsFault::DirOpen) {
        prefs_fault = PrefsFault::None;
        dir_open_fault = true;
    } else if (prefs_fault == PrefsFault::DirSync) {
        prefs_fault = PrefsFault::None;
        dir_sync_fault = true;
    }
#endif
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
        return PublishResult::Uncertain;
    }
    return PublishResult::Published;
}

#ifdef ZLYME_UI_HOST_TEST
void prefs_set_fault(PrefsFault fault) { prefs_fault = fault; }
#endif

}  // namespace zlyme
