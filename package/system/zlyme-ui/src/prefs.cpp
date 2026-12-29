#include "prefs.h"

#include "text_store.h"

#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>

#include <cerrno>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

constexpr int kSchema = 1;
constexpr std::size_t kMaxLine = 1024;
constexpr std::size_t kMaxFile = 64 * 1024;

#ifdef ZLYME_UI_HOST_TEST
TextFault prefs_fault = TextFault::None;
#endif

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
    if (id == "inherit")
        return true;
    if (id.empty() || id == "-" || id.size() > 128)
        return false;
    for (unsigned char ch : id) {
        if (ch <= 0x20 || ch == 0x7f)
            return false;
    }
    return text_utf8_ok(id);
}

PrefsFile marked(PrefsStatus status) {
    PrefsFile file;
    file.status = status;
    return file;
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
            schema = text_schema_of(line, "zlyme-prefs ");
            if (schema < 0)
                return marked(PrefsStatus::Invalid);
            continue;
        }
        if (line == "end") {
            saw_end = true;
            continue;
        }
        std::vector<std::string> raw;
        if (!text_split_fields(line, &raw) || raw.size() < 3)
            return marked(PrefsStatus::Invalid);
        PrefsRow row;
        if (!text_unescape(raw[0], &row.volume) || !text_unescape(raw[1], &row.relative) ||
            !text_unescape(raw[2], &row.emulator))
            return marked(PrefsStatus::Invalid);
        if (!preference_key_ok(row.volume, row.relative) || !emulator_ok(row.emulator))
            return marked(PrefsStatus::Invalid);
        for (std::size_t i = 3; i < raw.size(); ++i) {
            std::string field;
            if (!text_unescape(raw[i], &field))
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

std::string serialize(const std::vector<PrefsRow>& rows) {
    std::string body = "zlyme-prefs 1\n";
    for (const PrefsRow& row : rows) {
        body += text_escape(row.volume) + "\t" + text_escape(row.relative) + "\t" + text_escape(row.emulator);
        for (const std::string& field : row.extra)
            body += "\t" + text_escape(field);
        body += "\n";
    }
    body += "end\n";
    return body;
}

}  // namespace

bool preference_key_ok(const std::string& volume, const std::string& relative) {
    if (volume.empty() || volume == "-" || volume == "ambiguous")
        return false;
    if (!text_utf8_ok(volume) || !relative_ok(relative) || !text_utf8_ok(relative))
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

bool governor_ok(const std::string& id) {
    return id == "auto" || id == "play" || id == "heavy" || id == "smart" || id == "idle";
}

std::string pref_governor(const PrefsRow& row) {
    for (const std::string& field : row.extra) {
        if (field.compare(0, 9, "governor=") == 0) {
            const std::string id = field.substr(9);
            if (governor_ok(id))
                return id;
        }
    }
    return {};
}

const PrefsRow* resolve_pref(const PrefsFile& file, const std::string& volume, const std::string& relative,
                             const std::string& system_relative) {
    if (const PrefsRow* row = find_pref(file, volume, relative))
        return row;
    std::string walk = relative;
    while (true) {
        const auto slash = walk.find_last_of('/');
        if (slash == std::string::npos)
            break;
        walk.resize(slash);
        if (const PrefsRow* row = find_pref(file, volume, walk))
            return row;
    }
    if (!system_relative.empty())
        return find_pref(file, volume, system_relative);
    return nullptr;
}

namespace {

template <typename Pick>
std::string resolve_field(const PrefsFile& file, const std::string& volume, const std::string& relative,
                          const std::string& system_relative, Pick pick) {
    if (const PrefsRow* row = find_pref(file, volume, relative)) {
        const std::string value = pick(*row);
        if (!value.empty())
            return value;
    }
    std::string walk = relative;
    while (true) {
        const auto slash = walk.find_last_of('/');
        if (slash == std::string::npos)
            break;
        walk.resize(slash);
        if (const PrefsRow* row = find_pref(file, volume, walk)) {
            const std::string value = pick(*row);
            if (!value.empty())
                return value;
        }
    }
    if (!system_relative.empty()) {
        if (const PrefsRow* row = find_pref(file, volume, system_relative))
            return pick(*row);
    }
    return {};
}

}  // namespace

std::string resolve_emulator(const PrefsFile& file, const std::string& volume, const std::string& relative,
                             const std::string& system_relative) {
    return resolve_field(file, volume, relative, system_relative, [](const PrefsRow& row) {
        return row.emulator == "inherit" ? std::string() : row.emulator;
    });
}

std::string resolve_governor(const PrefsFile& file, const std::string& volume, const std::string& relative,
                             const std::string& system_relative) {
    return resolve_field(file, volume, relative, system_relative,
                         [](const PrefsRow& row) { return pref_governor(row); });
}

PrefsFile load_prefs(const std::string& path) {
    std::string body;
    switch (read_regular(path, &body, kMaxFile)) {
    case TextRead::Absent:
        return marked(PrefsStatus::Absent);
    case TextRead::Unreadable:
        return marked(PrefsStatus::Unreadable);
    case TextRead::Invalid:
        return marked(PrefsStatus::Invalid);
    case TextRead::Ok:
        return parse_prefs(body);
    }
    return marked(PrefsStatus::Unreadable);
}

bool lock_prefs_table(const std::string& path, int* fd) {
    if (fd == nullptr)
        return false;
    *fd = -1;
    const auto slash = path.find_last_of('/');
    if (slash == std::string::npos || slash == 0)
        return false;
    const std::string parent = path.substr(0, slash);
    struct stat st;
    if (lstat(parent.c_str(), &st) != 0) {
        if (errno != ENOENT || mkdir(parent.c_str(), 0755) != 0)
            return false;
    } else if (S_ISLNK(st.st_mode) || !S_ISDIR(st.st_mode)) {
        return false;
    }
    const std::string lock = parent + "/.zlyme-prefs.lock";
    const int opened = open(lock.c_str(), O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0644);
    if (opened < 0)
        return false;
    if (flock(opened, LOCK_EX) != 0) {
        close(opened);
        return false;
    }
    *fd = opened;
    return true;
}

void unlock_prefs_table(int fd) {
    if (fd < 0)
        return;
    flock(fd, LOCK_UN);
    close(fd);
}

PublishResult publish_prefs(const std::string& path, const std::vector<PrefsRow>& rows, std::string* error) {
    auto reject = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return PublishResult::Rejected;
    };
    if (path.empty() || path.find('\0') != std::string::npos || path.front() != '/')
        return reject("path");
    const char* restore = std::getenv("ZLYME_CONFIG_RESTORE");
    if ((restore != nullptr && restore[0] != '\0') || access("/run/zlyme/config-restore", F_OK) == 0)
        return reject("configuration restore is in progress");
    const std::string body = serialize(rows);
    const PrefsFile candidate = parse_prefs(body);
    if (candidate.status != PrefsStatus::Ready || candidate.rows.size() != rows.size())
        return reject("candidate");
    const PrefsFile live = load_prefs(path);
    TextFault* hook = nullptr;
#ifdef ZLYME_UI_HOST_TEST
    hook = &prefs_fault;
#endif
    const TextResult published = publish_bytes(path, body, ".prefs.XXXXXX",
                                               live.status == PrefsStatus::Absent || live.status == PrefsStatus::Ready,
                                               live.status == PrefsStatus::Unreadable,
                                               live.status == PrefsStatus::Invalid || live.status == PrefsStatus::Newer,
                                               hook, error);
    return as_publish_result(published);
}

bool merge_prefs_files(const std::string& live, const std::string& recovered, const std::string& out,
                       std::string* error) {
    auto reject = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return false;
    };
    const PrefsFile current = load_prefs(live);
    if (current.status == PrefsStatus::Invalid || current.status == PrefsStatus::Newer ||
        current.status == PrefsStatus::Unreadable)
        return reject("live prefs refused");
    const PrefsFile incoming = load_prefs(recovered);
    if (incoming.status != PrefsStatus::Ready)
        return reject("recovered prefs refused");
    std::vector<PrefsRow> rows = current.status == PrefsStatus::Ready ? current.rows : std::vector<PrefsRow>{};
    for (const PrefsRow& row : incoming.rows) {
        if (find_pref(PrefsFile{PrefsStatus::Ready, rows}, row.volume, row.relative) != nullptr)
            continue;
        rows.push_back(row);
    }
    const std::string body = serialize(rows);
    std::ofstream dest(out, std::ios::binary | std::ios::trunc);
    if (!dest)
        return reject("merge write failed");
    dest << body;
    return static_cast<bool>(dest);
}

PublishResult as_publish_result(TextResult result) {
    switch (result) {
    case TextResult::Published:
        return PublishResult::Published;
    case TextResult::Uncertain:
        return PublishResult::Uncertain;
    case TextResult::Rejected:
        return PublishResult::Rejected;
    case TextResult::IoError:
        return PublishResult::IoError;
    }
    return PublishResult::IoError;
}

#ifdef ZLYME_UI_HOST_TEST
TextFault text_fault_of(PrefsFault fault) {
    switch (fault) {
    case PrefsFault::None:
        return TextFault::None;
    case PrefsFault::ZeroWrite:
        return TextFault::ZeroWrite;
    case PrefsFault::Fsync:
        return TextFault::Fsync;
    case PrefsFault::Rename:
        return TextFault::Rename;
    case PrefsFault::DirOpen:
        return TextFault::DirOpen;
    case PrefsFault::DirSync:
        return TextFault::DirSync;
    }
    return TextFault::None;
}

void prefs_set_fault(PrefsFault fault) { prefs_fault = text_fault_of(fault); }
#endif

}  // namespace zlyme
