#include "recents.h"

#include "text_store.h"

#include <cctype>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <mutex>
#include <string>
#include <vector>

#include <sys/stat.h>
#include <unistd.h>

namespace {
bool restore_in_progress() {
    const char* restore = std::getenv("ZLYME_CONFIG_RESTORE");
    return (restore != nullptr && restore[0] != '\0') || access("/run/zlyme/config-restore", F_OK) == 0;
}
}

namespace zlyme {
namespace {

constexpr int kSchema = 1;
constexpr std::size_t kMaxLine = 1024;
constexpr std::size_t kMaxFile = 64 * 1024;
constexpr std::size_t kMaxRows = 20;

#ifdef ZLYME_UI_HOST_TEST
TextFault recents_fault = TextFault::None;
#endif

bool attempt_ok(const std::string& id) {
    if (id == "legacy")
        return true;
    if (id.empty() || id.size() > 64)
        return false;
    for (unsigned char ch : id) {
        if (!std::isxdigit(ch))
            return false;
    }
    return true;
}

bool receipt_attempt_ok(const std::string& id) {
    if (id.size() != 32)
        return false;
    for (unsigned char ch : id) {
        if (ch >= 'A' && ch <= 'F')
            return false;
        if (!std::isxdigit(ch))
            return false;
    }
    return true;
}

std::string serialize(const std::vector<RecentRow>& rows) {
    std::string body = "zlyme-recents 1\n";
    for (const RecentRow& row : rows) {
        body += text_escape(row.volume) + "\t" + text_escape(row.relative) + "\t" + text_escape(row.attempt);
        for (const std::string& field : row.extra)
            body += "\t" + text_escape(field);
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

RecentsFile parse_recents_body(const std::string& body) {
    RecentsFile file;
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
            schema = text_schema_of(line, "zlyme-recents ");
            if (schema < 0)
                return bad(RecentsStatus::Invalid);
            continue;
        }
        if (line == "end") {
            saw_end = true;
            continue;
        }
        std::vector<std::string> raw;
        if (!text_split_fields(line, &raw) || raw.size() < 3)
            return bad(RecentsStatus::Invalid);
        RecentRow row;
        if (!text_unescape(raw[0], &row.volume) || !text_unescape(raw[1], &row.relative) ||
            !text_unescape(raw[2], &row.attempt))
            return bad(RecentsStatus::Invalid);
        if (!preference_key_ok(row.volume, row.relative) || !attempt_ok(row.attempt))
            return bad(RecentsStatus::Invalid);
        for (std::size_t i = 3; i < raw.size(); ++i) {
            std::string field;
            if (!text_unescape(raw[i], &field))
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

RecentsFile load_recents(const std::string& path) {
    std::string body;
    switch (read_regular(path, &body, kMaxFile)) {
    case TextRead::Absent: {
        RecentsFile file;
        file.status = RecentsStatus::Absent;
        return file;
    }
    case TextRead::Unreadable: {
        RecentsFile file;
        file.status = RecentsStatus::Unreadable;
        return file;
    }
    case TextRead::Invalid: {
        RecentsFile file;
        file.status = RecentsStatus::Invalid;
        return file;
    }
    case TextRead::Ok:
        return parse_recents_body(body);
    }
    RecentsFile file;
    file.status = RecentsStatus::Unreadable;
    return file;
}

bool merge_recents_files(const std::string& live, const std::string& recovered, const std::string& out,
                         std::string* error) {
    auto reject = [&](const char* why) {
        if (error != nullptr)
            *error = why;
        return false;
    };
    const RecentsFile current = load_recents(live);
    if (current.status == RecentsStatus::Invalid || current.status == RecentsStatus::Newer ||
        current.status == RecentsStatus::Unreadable)
        return reject("live recents refused");
    const RecentsFile incoming = load_recents(recovered);
    if (incoming.status != RecentsStatus::Ready)
        return reject("recovered recents refused");
    std::vector<RecentRow> rows = current.status == RecentsStatus::Ready ? current.rows : std::vector<RecentRow>{};
    for (const RecentRow& row : incoming.rows) {
        bool seen = false;
        for (const RecentRow& have : rows) {
            if (same_game(have, row.volume, row.relative)) {
                seen = true;
                break;
            }
        }
        if (seen)
            continue;
        if (rows.size() >= kMaxRows)
            break;
        rows.push_back(row);
    }
    const std::string body = serialize(rows);
    std::ofstream dest(out, std::ios::binary | std::ios::trunc);
    if (!dest)
        return reject("merge write failed");
    dest << body;
    return static_cast<bool>(dest);
}

PublishResult publish_recents(const std::string& path, const std::vector<RecentRow>& rows, std::string* error) {
    if (restore_in_progress())
        return PublishResult::Rejected;
    if (rows.size() > kMaxRows)
        return PublishResult::Rejected;
    const std::string body = serialize(rows);
    const RecentsFile candidate = parse_recents_body(body);
    if (candidate.status != RecentsStatus::Ready || candidate.rows.size() != rows.size())
        return PublishResult::Rejected;
    for (std::size_t i = 0; i < rows.size(); ++i) {
        if (candidate.rows[i].volume != rows[i].volume || candidate.rows[i].relative != rows[i].relative ||
            candidate.rows[i].attempt != rows[i].attempt || candidate.rows[i].extra != rows[i].extra)
            return PublishResult::Rejected;
    }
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
    return as_publish_result(published);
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
    bool saw_attempt = false;
    bool saw_volume = false;
    bool saw_relative = false;
    bool saw_tag = false;
    bool saw_emulator = false;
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
            if (text_schema_of(line, "zlyme-exec ") != 1)
                return LaunchReceipt{};
            continue;
        }
        if (line == "end") {
            saw_end = true;
            continue;
        }
        const auto eq = line.find('=');
        if (eq == std::string::npos || eq == 0 || line.find('=') != eq)
            return LaunchReceipt{};
        const std::string key = line.substr(0, eq);
        const std::string value = line.substr(eq + 1);
        auto take = [&](bool* seen, std::string* dest) {
            if (*seen)
                return false;
            *seen = true;
            *dest = value;
            return true;
        };
        bool stored = false;
        if (key == "attempt")
            stored = take(&saw_attempt, &receipt.attempt);
        else if (key == "volume")
            stored = take(&saw_volume, &receipt.volume);
        else if (key == "relative")
            stored = take(&saw_relative, &receipt.relative);
        else if (key == "tag")
            stored = take(&saw_tag, &receipt.tag);
        else if (key == "emulator")
            stored = take(&saw_emulator, &receipt.emulator);
        if (!stored)
            return LaunchReceipt{};
    }
    if (!saw_end || !saw_attempt || !saw_volume || !saw_relative || !saw_tag || !saw_emulator ||
        !receipt_attempt_ok(receipt.attempt) || !preference_key_ok(receipt.volume, receipt.relative) ||
        receipt.tag.empty() || receipt.emulator.empty())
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
    for (const RecentRow& row : live.rows) {
        if (same_game(row, receipt.volume, receipt.relative))
            front.extra = row.extra;
    }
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
    const char* session = std::getenv("ZLYME_UI_SESSION");
    const bool native = session != nullptr && std::strcmp(session, "1") == 0;
    consume_launch_receipt(recents_live_path(), native ? receipt_live_path() : std::string());
}

void reload_recents_cache() { remember_cache(load_recents(recents_live_path())); }

bool discard_launch_receipt() {
    const char* session = std::getenv("ZLYME_UI_SESSION");
    if (session == nullptr || std::strcmp(session, "1") != 0)
        return true;
    const std::string path = receipt_live_path();
    struct stat st;
    if (lstat(path.c_str(), &st) != 0)
        return errno == ENOENT;
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))
        return false;
    return unlink(path.c_str()) == 0;
}

RecentsFile recents_snapshot() {
    std::lock_guard<std::mutex> lock(recents_mu);
    return recents_cache;
}

int recents_count() { return recents_rows.load(); }

#ifdef ZLYME_UI_HOST_TEST
void recents_set_fault(PrefsFault fault) { recents_fault = text_fault_of(fault); }
#endif

}  // namespace zlyme
