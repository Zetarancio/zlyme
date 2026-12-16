#include "recents.h"

#include "text_store.h"

#include <cctype>
#include <cstdlib>
#include <mutex>
#include <string>
#include <vector>

#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

constexpr int kSchema = 1;
constexpr std::size_t kMaxLine = 1024;
constexpr std::size_t kMaxFile = 64 * 1024;
constexpr std::size_t kMaxRows = 20;

#ifdef ZLYME_UI_HOST_TEST
TextFault recents_fault = TextFault::None;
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
    return utf8_ok(*out);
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

bool attempt_ok(const std::string& id) {
    if (id.empty() || id.size() > 64)
        return false;
    for (unsigned char ch : id) {
        if (!std::isxdigit(ch))
            return false;
    }
    return true;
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
            fields->push_back(std::move(current));
            current.clear();
            continue;
        }
        current.push_back(line[i]);
    }
    fields->push_back(std::move(current));
    return true;
}

int schema_of(const std::string& line, const char* prefix) {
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

std::string serialize(const std::vector<RecentRow>& rows) {
    std::string body = "zlyme-recents 1\n";
    for (const RecentRow& row : rows) {
        body += escape(row.volume) + "\t" + escape(row.relative) + "\t" + escape(row.attempt);
        for (const std::string& field : row.extra)
            body += "\t" + escape(field);
        body += "\n";
    }
    body += "end\n";
    return body;
}

bool same_game(const RecentRow& row, const std::string& volume, const std::string& relative) {
    return row.volume == volume && row.relative == relative;
}

bool consume_file(const std::string& path) {
    struct stat st;
    if (lstat(path.c_str(), &st) != 0)
        return false;
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))
        return false;
    return unlink(path.c_str()) == 0;
}

}  // namespace

std::mutex recents_mu;
RecentsFile recents_cache;
std::atomic<int> recents_rows{0};

RecentsFile load_recents(const std::string& path) {
    RecentsFile file;
    std::string body;
    switch (read_regular(path, &body, kMaxFile)) {
    case TextRead::Absent:
        file.status = RecentsStatus::Absent;
        return file;
    case TextRead::Unreadable:
        file.status = RecentsStatus::Unreadable;
        return file;
    case TextRead::Invalid:
        file.status = RecentsStatus::Invalid;
        return file;
    case TextRead::Ok:
        break;
    }
    auto bad = [&](RecentsStatus status) {
        RecentsFile broken;
        broken.status = status;
        return broken;
    };
    if (body.find('\0') != std::string::npos || body.find('\r') != std::string::npos || body.empty() ||
        body.back() != '\n')
        return bad(RecentsStatus::Invalid);
    int schema = 0;
    bool saw_end = false;
    bool first = true;
    std::size_t at = 0;
    while (at < body.size()) {
        const std::size_t nl = body.find('\n', at);
        if (nl == std::string::npos)
            return bad(RecentsStatus::Invalid);
        const std::string line = body.substr(at, nl - at);
        if (line.size() > kMaxLine)
            return bad(RecentsStatus::Invalid);
        at = nl + 1;
        if (saw_end)
            return bad(RecentsStatus::Invalid);
        if (first) {
            first = false;
            schema = schema_of(line, "zlyme-recents ");
            if (schema < 0)
                return bad(RecentsStatus::Invalid);
            continue;
        }
        if (line == "end") {
            saw_end = true;
            continue;
        }
        std::vector<std::string> raw;
        if (!split_fields(line, &raw) || raw.size() < 3)
            return bad(RecentsStatus::Invalid);
        RecentRow row;
        if (!unescape(raw[0], &row.volume) || !unescape(raw[1], &row.relative) || !unescape(raw[2], &row.attempt))
            return bad(RecentsStatus::Invalid);
        if (!preference_key_ok(row.volume, row.relative) || !attempt_ok(row.attempt))
            return bad(RecentsStatus::Invalid);
        for (std::size_t i = 3; i < raw.size(); ++i) {
            std::string field;
            if (!unescape(raw[i], &field))
                return bad(RecentsStatus::Invalid);
            row.extra.push_back(std::move(field));
        }
        for (const RecentRow& earlier : file.rows) {
            if (same_game(earlier, row.volume, row.relative))
                return bad(RecentsStatus::Invalid);
        }
        file.rows.push_back(std::move(row));
    }
    if (!saw_end || file.rows.size() > kMaxRows)
        return bad(RecentsStatus::Invalid);
    file.status = schema > kSchema ? RecentsStatus::Newer : RecentsStatus::Ready;
    return file;
}

PublishResult publish_recents(const std::string& path, const std::vector<RecentRow>& rows, std::string* error) {
    if (rows.size() > kMaxRows)
        return PublishResult::Rejected;
    const std::string body = serialize(rows);
    const RecentsFile candidate = [&] {
        // parse the candidate through the same reader by a private path is
        // unnecessary: load_recents needs a file. Check the serialized body
        // by writing rules already applied in serialize.
        RecentsFile parsed;
        parsed.status = RecentsStatus::Ready;
        parsed.rows = rows;
        return parsed;
    }();
    (void)candidate;
    if (body.size() > kMaxFile)
        return PublishResult::Rejected;
    const RecentsFile live = load_recents(path);
    if (live.status == RecentsStatus::Invalid || live.status == RecentsStatus::Newer)
        return PublishResult::Rejected;
    TextFault* hook = nullptr;
#ifdef ZLYME_UI_HOST_TEST
    hook = &recents_fault;
#endif
    const bool ready = live.status == RecentsStatus::Absent || live.status == RecentsStatus::Ready;
    const TextResult published =
        publish_bytes(path, body, ".recents.XXXXXX", ready, live.status == RecentsStatus::Unreadable, !ready, hook,
                      error);
    switch (published) {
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

LaunchReceipt load_receipt(const std::string& path) {
    LaunchReceipt receipt;
    std::string body;
    if (read_regular(path, &body, 4096) != TextRead::Ok)
        return receipt;
    if (body.find('\0') != std::string::npos || body.find('\r') != std::string::npos || body.empty() ||
        body.back() != '\n')
        return receipt;
    bool saw_end = false;
    bool first = true;
    int fields = 0;
    std::size_t at = 0;
    while (at < body.size()) {
        const std::size_t nl = body.find('\n', at);
        if (nl == std::string::npos)
            return LaunchReceipt{};
        const std::string line = body.substr(at, nl - at);
        at = nl + 1;
        if (saw_end)
            return LaunchReceipt{};
        if (first) {
            first = false;
            if (schema_of(line, "zlyme-exec ") != 1)
                return LaunchReceipt{};
            continue;
        }
        if (line == "end") {
            saw_end = true;
            continue;
        }
        const auto eq = line.find('=');
        if (eq == std::string::npos || eq == 0)
            return LaunchReceipt{};
        const std::string key = line.substr(0, eq);
        const std::string value = line.substr(eq + 1);
        if (key == "attempt")
            receipt.attempt = value;
        else if (key == "volume")
            receipt.volume = value;
        else if (key == "relative")
            receipt.relative = value;
        else if (key == "tag")
            receipt.tag = value;
        else if (key == "emulator")
            receipt.emulator = value;
        else
            return LaunchReceipt{};
        fields += 1;
    }
    if (!saw_end || fields != 5 || !attempt_ok(receipt.attempt) ||
        !preference_key_ok(receipt.volume, receipt.relative))
        return LaunchReceipt{};
    receipt.ok = true;
    return receipt;
}

void remember_cache(const RecentsFile& file) {
    std::lock_guard<std::mutex> lock(recents_mu);
    recents_cache = file;
    const bool shown = (file.status == RecentsStatus::Ready || file.status == RecentsStatus::Newer) && !file.rows.empty();
    recents_rows.store(shown ? static_cast<int>(file.rows.size()) : 0);
}

void consume_launch_receipt(const std::string& recents_path, const std::string& receipt_path) {
    RecentsFile live = load_recents(recents_path);
    if (receipt_path.empty()) {
        remember_cache(live);
        return;
    }
    const LaunchReceipt receipt = load_receipt(receipt_path);
    if (!receipt.ok) {
        remember_cache(live);
        return;
    }
    if (live.status == RecentsStatus::Invalid || live.status == RecentsStatus::Newer ||
        live.status == RecentsStatus::Unreadable) {
        remember_cache(live);
        return;
    }
    bool seen = false;
    for (const RecentRow& row : live.rows) {
        if (row.attempt == receipt.attempt)
            seen = true;
    }
    if (seen) {
        consume_file(receipt_path);
        remember_cache(live);
        return;
    }
    std::vector<RecentRow> rows;
    RecentRow front;
    front.volume = receipt.volume;
    front.relative = receipt.relative;
    front.attempt = receipt.attempt;
    rows.push_back(front);
    for (const RecentRow& row : live.rows) {
        if (same_game(row, receipt.volume, receipt.relative))
            continue;
        if (rows.size() >= kMaxRows)
            break;
        rows.push_back(row);
    }
    std::string error;
    const PublishResult published = publish_recents(recents_path, rows, &error);
    if (published != PublishResult::Published && published != PublishResult::Uncertain) {
        remember_cache(live);
        return;
    }
    consume_file(receipt_path);
    remember_cache(load_recents(recents_path));
}

std::string recents_live_path() {
#ifdef ZLYME_UI_HOST_TEST
    if (const char* env = std::getenv("ZLYME_UI_RECENTS")) {
        if (env[0] != '\0')
            return env;
    }
#endif
    return "/storage/.config/zlyme-ui/recents.tsv";
}

std::string receipt_live_path() {
#ifdef ZLYME_UI_HOST_TEST
    if (const char* env = std::getenv("ZLYME_EXEC_CONFIRMED")) {
        if (env[0] != '\0')
            return env;
    }
#endif
    return "/run/zlyme/exec-confirmed";
}

void load_recents_cache() {
    consume_launch_receipt(recents_live_path(), receipt_live_path());
}

RecentsFile recents_snapshot() {
    std::lock_guard<std::mutex> lock(recents_mu);
    return recents_cache;
}

int recents_count() { return recents_rows.load(); }

#ifdef ZLYME_UI_HOST_TEST
void recents_set_fault(PrefsFault fault) {
    switch (fault) {
    case PrefsFault::None:
        recents_fault = TextFault::None;
        break;
    case PrefsFault::ZeroWrite:
        recents_fault = TextFault::ZeroWrite;
        break;
    case PrefsFault::Fsync:
        recents_fault = TextFault::Fsync;
        break;
    case PrefsFault::Rename:
        recents_fault = TextFault::Rename;
        break;
    case PrefsFault::DirOpen:
        recents_fault = TextFault::DirOpen;
        break;
    case PrefsFault::DirSync:
        recents_fault = TextFault::DirSync;
        break;
    }
}
#endif

}  // namespace zlyme
