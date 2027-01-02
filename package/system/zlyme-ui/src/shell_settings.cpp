#include "shell_settings.h"

#include "recents.h"
#include "shell_prefs.h"
#include "text_store.h"

namespace zlyme {
void reload_prefs_cache();
}

#include <algorithm>
#include <array>
#include <charconv>
#include <cstdlib>
#include <fcntl.h>
#include <initializer_list>
#include <iterator>
#include <map>
#include <mutex>
#include <optional>
#include <set>
#include <sstream>
#include <string_view>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>
#include <fstream>
#include <utility>

namespace zlyme {
namespace {

constexpr int kReadMs = 1500;
constexpr int kListCap = 16384;
constexpr const char* kWifi = "zlyme-wifi";
constexpr const char* kBluetooth = "zlyme-bluetooth";
constexpr const char* kAudio = "zlyme-audio";
constexpr const char* kCtl = "zlyme-ctl";
constexpr const char* kBackup = "zlyme-config-backup";
constexpr const char* kTimezone = "zlyme-timezone";
constexpr const char* kZoneRoot = "/usr/share/zoneinfo/";
constexpr int kBackupMs = 60000;
// Checking also converts a zlyme44 backup, which can hold a Wine prefix.
constexpr int kRestoreCheckMs = 600000;
constexpr int kCleanupMs = 60000;

std::string shell_prefs_path() {
    const char* env = std::getenv("ZLYME_UI_SHELL_PREFS");
    return env && env[0] ? env : kShellPrefsPath;
}

std::string ra_policy_path() {
    const char* env = std::getenv("ZLYME_RA_POLICY_FILE");
    if (env && env[0])
        return env;
    return "/storage/.config/zlyme/ra-policy";
}

std::string libraries_file() {
    const char* env = std::getenv("ZLYME_LIBRARIES_FILE");
    return env && env[0] ? env : "/run/zlyme/libraries";
}

int backup_timeout_ms() {
#ifdef ZLYME_UI_HOST_TEST
    const char* env = std::getenv("ZLYME_UI_BACKUP_TIMEOUT_MS");
    if (env != nullptr && env[0] != '\0') {
        int value = 0;
        for (const char* p = env; *p != '\0'; ++p) {
            if (*p < '0' || *p > '9')
                return kBackupMs;
            value = value * 10 + (*p - '0');
            if (value > kBackupMs)
                return kBackupMs;
        }
        if (value >= 200)
            return value;
    }
#endif
    return kBackupMs;
}

bool overlay_flag(const std::string& name) {
    return name == "undervolt" || name == "otg" || name == "hdmi" || name == "sd2";
}

bool reboot_flag(const std::string& name) {
    return name == "gpu" || overlay_flag(name);
}

bool sd2_listed() {
    std::ifstream in(libraries_file());
    std::string line;
    while (std::getline(in, line)) {
        if (line == "/mnt/sd2")
            return true;
    }
    return false;
}

struct RaPolicy {
    bool enable = false;
    bool notify = true;
    bool notify_save = true;
    bool notify_load = true;
    bool notify_shot = true;
    bool progress = true;
    bool challenge = true;
    int notify_duration = 1;
    bool password_set = false;
    bool token_set = false;
    bool unread = false;
    std::string user;
    bool ledger = false;
};

bool ra_policy_key(const std::string& key) {
    return key == "raEnable" || key == "raUsername" || key == "raPassword" || key == "raToken" ||
           key == "raHardcoreMode" || key == "raShowNotifications" || key == "raNotificationDuration" ||
           key == "raProgressNotificationDuration" || key == "raChallengeIndicators" ||
           key == "notifyManualSave" || key == "notifyLoad" ||
           key == "notifyScreenshot" || key == "notifyDuration";
}

RaPolicy read_ra_policy() {
    RaPolicy policy;
    std::string body;
    const TextRead got = read_regular(ra_policy_path(), &body, 65536);
    policy.unread = got != TextRead::Ok && got != TextRead::Absent;
    if (got == TextRead::Ok) {
        std::istringstream in(body);
        std::string line;
        while (std::getline(in, line)) {
            if (line.rfind("raEnable=", 0) == 0)
                policy.enable = line.substr(9) == "1";
            else if (line.rfind("raUsername=", 0) == 0)
                policy.user = line.substr(11);
            else if (line.rfind("raPassword=", 0) == 0)
                policy.password_set = line.size() > 11;
            else if (line.rfind("raToken=", 0) == 0)
                policy.token_set = line.size() > 8;
            else if (line.rfind("raShowNotifications=", 0) == 0)
                policy.notify = line.substr(20) != "0";
            else if (line.rfind("notifyManualSave=", 0) == 0)
                policy.notify_save = line.substr(17) != "0";
            else if (line.rfind("notifyLoad=", 0) == 0)
                policy.notify_load = line.substr(11) != "0";
            else if (line.rfind("notifyScreenshot=", 0) == 0)
                policy.notify_shot = line.substr(17) != "0";
            else if (line.rfind("raProgressNotificationDuration=", 0) == 0)
                policy.progress = line.substr(31) != "0";
            else if (line.rfind("raChallengeIndicators=", 0) == 0)
                policy.challenge = line.substr(22) != "0";
            else if (line.rfind("notifyDuration=", 0) == 0) {
                int value = 1;
                const auto parsed = std::from_chars(line.data() + 15, line.data() + line.size(), value);
                if (parsed.ec == std::errc{} && parsed.ptr == line.data() + line.size())
                    policy.notify_duration = value;
            }
        }
    }
    const std::string policy_path = ra_policy_path();
    const std::string ledger = policy_path.substr(0, policy_path.rfind('/')) + "/ra-offline/ledger.bin";
    struct stat st;
    if (lstat(ledger.c_str(), &st) == 0 && S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode))
        policy.ledger = true;
    return policy;
}

bool write_ra_key(const std::string& key, const std::string& value) {
    const char* restore = std::getenv("ZLYME_CONFIG_RESTORE");
    if ((restore != nullptr && restore[0] != '\0') || access("/run/zlyme/config-restore", F_OK) == 0)
        return false;
    if (!ra_policy_key(key) || value.find('\n') != std::string::npos)
        return false;
    const std::string lock_path = ra_policy_path() + ".lock";
    const int lock = open(lock_path.c_str(), O_RDWR | O_CREAT, 0600);
    if (lock < 0 || flock(lock, LOCK_EX) != 0) {
        if (lock >= 0)
            close(lock);
        return false;
    }
    std::string body;
    const TextRead live = read_regular(ra_policy_path(), &body, 65536);
    if (live == TextRead::Unreadable || live == TextRead::Invalid) {
        flock(lock, LOCK_UN);
        close(lock);
        return false;
    }
    std::ostringstream out;
    bool replaced = false;
    bool clear_token = key == "raUsername" || key == "raPassword";
    std::istringstream in(body);
    std::string line;
    while (std::getline(in, line)) {
        if (line.empty())
            continue;
        const auto eq = line.find('=');
        if (eq == std::string::npos) {
            flock(lock, LOCK_UN);
            close(lock);
            return false;
        }
        const std::string existing = line.substr(0, eq);
        if (!ra_policy_key(existing)) {
            out << line << "\n";
            continue;
        }
        if (existing == key) {
            out << key << "=" << value << "\n";
            replaced = true;
        } else if (clear_token && existing == "raToken") {
            out << "raToken=\n";
        } else {
            out << line << "\n";
        }
    }
    if (!replaced)
        out << key << "=" << value << "\n";
    if (clear_token && body.find("raToken=") == std::string::npos)
        out << "raToken=\n";
    std::string error;
    const bool published = publish_bytes(ra_policy_path(), out.str(), ".ra-policy.XXXXXX",
                                         live == TextRead::Ok || live == TextRead::Absent, false, false, nullptr,
                                         &error) == TextResult::Published;
    flock(lock, LOCK_UN);
    close(lock);
    return published;
}

bool cancelled(std::atomic<bool>* cancel) {
    return cancel != nullptr && cancel->load();
}

bool completed(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated &&
           !result.io_error && !result.kill_failed && !result.wait_failed;
}

bool ok(const CommandResult& result) {
    return completed(result) && result.status == 0;
}

CommandResult command(const char* tool, std::initializer_list<std::string> tokens,
                      std::atomic<bool>* cancel, int timeout = kReadMs, int cap = 512,
                      const std::string* stdin_bytes = nullptr, bool graceful_cancel = false) {
    if (cancelled(cancel))
        return {};
    const std::string bin = status_tool(tool);
    std::vector<const char*> args{bin.c_str()};
    for (const auto& token : tokens)
        args.push_back(token.c_str());
    args.push_back(nullptr);
    return run_bounded(args.data(), timeout, cap, cancel, stdin_bytes, graceful_cancel);
}

// These commands call zlyme-boot-write. Its lock and read-only recovery
// own the transaction, not a shorter frontend kill deadline.
CommandResult boot_apply(const char* verb, std::atomic<bool>* cancel) {
    if (cancelled(cancel))
        return {};
    const std::string bin = status_tool(kCtl);
    const char* args[] = {bin.c_str(), verb, nullptr};
    return run_to_completion(args, 2048);
}

std::vector<std::string_view> split(std::string_view text, char delimiter) {
    std::vector<std::string_view> parts;
    for (;;) {
        const auto end = text.find(delimiter);
        parts.push_back(text.substr(0, end));
        if (end == text.npos)
            return parts;
        text.remove_prefix(end + 1);
    }
}

std::string_view no_final_newline(std::string_view text) {
    if (!text.empty() && text.back() == '\n')
        text.remove_suffix(1);
    return text;
}

std::string one_line(const CommandResult& result) {
    if (!ok(result))
        return {};
    const auto text = no_final_newline(result.output);
    if (text.find_first_of("\r\n") != text.npos)
        return {};
    return std::string(text);
}

std::string field(const CommandResult& result, std::string_view prefix) {
    if (!ok(result))
        return {};
    std::string value;
    bool seen = false;
    for (const auto line : split(no_final_newline(result.output), '\n')) {
        if (line.substr(0, prefix.size()) != prefix)
            continue;
        if (seen)
            return {};
        value = line.substr(prefix.size());
        seen = true;
    }
    return value;
}

std::string backup_label(std::atomic<bool>* cancel) {
    const auto status = command(kBackup, {"status"}, cancel, kReadMs, 1024);
    if (!ok(status))
        return "Unavailable";
    const auto present = field(status, "backup=");
    if (present == "present")
        return "Present";
    if (present == "zlyme44")
        return "From zlyme44";
    if (present == "absent")
        return "Absent";
    return "Unavailable";
}

bool display_record(std::string_view value, size_t max_len) {
    return value.size() <= max_len && std::none_of(value.begin(), value.end(), [](unsigned char ch) {
        return ch < 0x20 || ch == 0x7f;
    });
}

void row(SettingsResult& result, std::string title, std::string detail,
         SettingsActionKind kind = SettingsActionKind::None, std::string value = {},
         std::string expected = {}) {
    SettingsRow item;
    item.title = std::move(title);
    item.detail = std::move(detail);
    item.action = {kind, result.section, std::move(value), std::move(expected), {}};
    item.form = kind == SettingsActionKind::None ? SettingsForm::Status : SettingsForm::Command;
    result.rows.push_back(std::move(item));
}

// A row whose detail is its value, with separate help.
void text_row(SettingsResult& result, std::string title, std::string value, std::string help,
              SettingsActionKind kind) {
    row(result, std::move(title), std::move(value), kind);
    result.rows.back().form = SettingsForm::Text;
    result.rows.back().help = std::move(help);
}

// The action stays in its original place and says why it cannot run here.
void blocked_row(SettingsResult& result, const char* title, const char* help) {
    row(result, title, "Unavailable");
    result.rows.back().help = help;
}

void options_row(SettingsResult& result, std::string title, std::string value, std::string help,
                 std::vector<SettingsRow> options) {
    SettingsRow item;
    item.title = std::move(title);
    item.detail = std::move(value);
    item.help = std::move(help);
    item.form = SettingsForm::Submenu;
    item.options = std::move(options);
    result.rows.push_back(std::move(item));
}

SettingsRow option(SettingsSection section, const char* title, const char* help, SettingsActionKind kind,
                   std::string value, std::string expected = {}) {
    SettingsRow item;
    item.title = title;
    item.detail = help;
    item.action = {kind, section, std::move(value), std::move(expected), {}};
    item.form = SettingsForm::Command;
    return item;
}

void link_row(SettingsResult& result, const char* title, std::string detail, SettingsSection next,
              const char* help) {
    SettingsRow item;
    item.title = title;
    item.detail = std::move(detail);
    item.help = help;
    item.action = {SettingsActionKind::Open, next, {}, {}, {}};
    item.form = SettingsForm::Submenu;
    result.rows.push_back(std::move(item));
}

void nav_row(SettingsResult& result, const char* title, std::string help, SettingsSection next) {
    SettingsRow item;
    item.title = title;
    item.detail = std::move(help);
    item.action = {SettingsActionKind::Open, next, {}, {}, {}};
    item.form = SettingsForm::Nav;
    result.rows.push_back(std::move(item));
}

void value_row(SettingsResult& result, std::string title, std::string detail,
               std::vector<std::string> choices, std::vector<std::string> ids, int selected,
               SettingsActionKind kind) {
    SettingsRow item;
    item.title = std::move(title);
    item.detail = std::move(detail);
    item.form = SettingsForm::Value;
    item.choices = std::move(choices);
    item.choice_ids = std::move(ids);
    item.choice = selected;
    if (selected >= 0 && selected < static_cast<int>(item.choice_ids.size()))
        item.action = {kind, result.section, item.choice_ids[static_cast<std::size_t>(selected)], {}, {}};
    result.rows.push_back(std::move(item));
}

void timeout_row(SettingsResult& result, const char* title, const char* key,
                 const char* help, int saved) {
    // The pinned my355 Settings choices, with the native disabled state.
    const int seconds[] = {0, 5, 10, 15, 30, 45, 60, 90, 120, 240, 360, 600};
    const char* names[] = {"Never", "5s", "10s", "15s", "30s", "45s",
                           "60s", "90s", "2m", "4m", "6m", "10m"};
    std::vector<std::string> labels;
    std::vector<std::string> ids;
    int selected = -1;
    for (std::size_t i = 0; i < sizeof(seconds) / sizeof(seconds[0]); ++i) {
        if (saved == seconds[i])
            selected = static_cast<int>(labels.size());
        labels.emplace_back(names[i]);
        ids.push_back(std::string(key) + "=" + std::to_string(seconds[i]));
    }
    // A valid older saved value is not rewritten just by opening the page.
    if (selected < 0) {
        labels.insert(labels.begin(), std::to_string(saved) + "s");
        ids.insert(ids.begin(), std::string(key) + "=" + std::to_string(saved));
        selected = 0;
    }
    value_row(result, title, help, std::move(labels), std::move(ids), selected,
              SettingsActionKind::GamesSetFlag);
}

const char* link_label(LinkState state) {
    switch (state) {
    case LinkState::Connected: return "Connected";
    case LinkState::Disconnected: return "Disconnected";
    case LinkState::Off: return "Off · enable from Quick Menu";
    case LinkState::Unavailable: return "Unavailable";
    case LinkState::Unknown: return "Status unknown";
    }
    return "Status unknown";
}

bool radio_up(LinkState state) {
    return state == LinkState::Connected || state == LinkState::Disconnected;
}

LinkState wifi_link(std::atomic<bool>* cancel) {
    const auto result = command(kWifi, {"link"}, cancel);
    return ok(result) ? parse_link_line(result.output, "wifi") : LinkState::Unknown;
}

LinkState bluetooth_link(std::atomic<bool>* cancel) {
    const auto result = command(kBluetooth, {"status"}, cancel, 2500);
    return ok(result) ? parse_link_line(result.output, "bluetooth") : LinkState::Unknown;
}

bool profile_id(std::string_view value) {
    if (value.empty() || value.front() < '0' || value.front() > '9' ||
        (value.size() > 1 && value.front() == '0'))
        return false;
    int number = -1;
    const auto read = std::from_chars(value.data(), value.data() + value.size(), number);
    return read.ec == std::errc{} && read.ptr == value.data() + value.size() && number >= 0;
}

// zlyme-wifi accepts 00 or a two-letter ISO domain. It refuses EU.
bool country_code(std::string_view value) {
    return value == "00" || (value.size() == 2 && value[0] >= 'A' && value[0] <= 'Z' &&
                             value[1] >= 'A' && value[1] <= 'Z' && value != "EU");
}

std::string country(std::atomic<bool>* cancel) {
    const std::string value = one_line(command(kWifi, {"country"}, cancel));
    return country_code(value) ? value : std::string{};
}

void wifi_profiles(SettingsResult& result, LinkState link, std::atomic<bool>* cancel) {
    const auto response = command(kWifi, {"profiles"}, cancel, kReadMs, kListCap);
    const auto lines = split(no_final_newline(response.output), '\n');
    std::set<std::string_view> ids;
    std::map<std::string_view, int> names;
    if (!ok(response) || lines[0] != "network id / ssid / bssid / flags") {
        row(result, "Saved networks", "Unavailable");
        return;
    }
    for (size_t i = 1; i < lines.size(); ++i) {
        const auto columns = split(lines[i], '\t');
        if (columns.size() != 4 || !profile_id(columns[0]) ||
            !display_record(columns[1], 128) || !ids.insert(columns[0]).second) {
            row(result, "Saved networks", "Invalid response");
            return;
        }
        ++names[columns[1]];
    }
    size_t count = 0;
    for (size_t i = 1; i < lines.size(); ++i) {
        const auto columns = split(lines[i], '\t');
        if (columns[3].find("[P2P-PERSISTENT]") != columns[3].npos)
            continue;
        if (++count > 40) {
            row(result, "Saved networks", "More profiles are not shown");
            break;
        }
        const bool current = columns[3].find("[CURRENT]") != columns[3].npos;
        if (columns[1].empty()) {
            row(result, "Unnamed saved network", "Not shown");
            result.rows.back().help = "Reconnect requires a saved SSID";
            continue;
        }
        const std::string id(columns[0]);
        const std::string name(columns[1]);
        const bool connected = current && link == LinkState::Connected;
        std::vector<SettingsRow> options;
        if (connected)
            options.push_back(option(result.section, "Disconnect", "Leave this network. It stays saved.",
                                     SettingsActionKind::WifiDisconnect, id, name));
        else
            options.push_back(option(result.section, "Connect", "Join this network.",
                                     SettingsActionKind::WifiReconnect, id, name));
        options.push_back(option(result.section, "Forget", "Delete the saved password.",
                                 SettingsActionKind::WifiForget, id, name));
        // Two saved profiles can share an SSID. Only then is the ID needed to
        // tell the rows apart.
        options_row(result, name,
                    std::string(connected ? "Connected" : "Saved") + (names[columns[1]] > 1 ? " · #" + id : ""),
                    "Saved network.", std::move(options));
    }
    if (count == 0)
        row(result, "Saved networks", "None");
}

const char* wifi_scan_failure(const CommandResult& response) {
    if (response.killed || response.status == 124)
        return "Wi-Fi scan timed out";
    if (!response.started)
        return "Wi-Fi scan could not start";
    const auto text = no_final_newline(response.output);
    const auto line = split(text, '\n');
    if (!line.empty()) {
        if (line[0] == "wifi-scan=radio-off")
            return "Wi-Fi is off. Enable it from Quick Menu";
        if (line[0] == "wifi-scan=adapter-missing")
            return "Wi-Fi adapter is missing";
        if (line[0] == "wifi-scan=service-unavailable")
            return "Wi-Fi service did not answer";
        if (line[0] == "wifi-scan=request-refused")
            return "Wi-Fi scan was refused";
        if (line[0] == "wifi-scan=request-timed-out")
            return "Wi-Fi scan timed out";
        if (line[0] == "wifi-scan=helper-missing")
            return "Wi-Fi scan helper is missing";
        if (line[0] == "wifi-scan=malformed")
            return "Wi-Fi scan results were not usable";
    }
    return "Wi-Fi scan results were not usable";
}

bool wifi_scan_rows(SettingsResult& result, const CommandResult& response) {
    const auto lines = split(no_final_newline(response.output), '\n');
    if (!ok(response) || lines.empty() || lines[0] != "bssid / frequency / signal level / flags / ssid")
        return false;
    std::set<std::string_view> names;
    std::set<std::string> known;
    for (size_t i = 1; i < lines.size(); ++i) {
        const auto columns = split(lines[i], '\t');
        if (columns.size() != 5 || !display_record(columns[4], 128))
            return false;
        if (!columns[4].empty())
            names.insert(columns[4]);
    }
    // A saved network already has its row. Its passcode is not asked again.
    for (auto& item : result.rows) {
        if (item.options.empty())
            continue;
        const auto& saved = item.options.front().action.expected;
        if (!names.count(saved))
            continue;
        if (item.detail.compare(0, 5, "Saved") == 0)
            item.detail += " · nearby";
        known.insert(saved);
    }
    for (const auto& saved : known)
        names.erase(saved);
    if (names.empty())
        row(result, "Nearby networks", known.empty() ? "None found" : "No new networks");
    size_t count = 0;
    for (size_t i = 1; i < lines.size(); ++i) {
        const auto columns = split(lines[i], '\t');
        if (columns[4].empty() || !names.count(columns[4]))
            continue;
        names.erase(columns[4]);
        if (++count > 40) {
            row(result, "Nearby networks", "More results are not shown");
            break;
        }
        const bool secured = columns[3].find("WPA") != columns[3].npos ||
                             columns[3].find("WEP") != columns[3].npos ||
                             columns[3].find("PSK") != columns[3].npos;
        const std::string name(columns[4]);
        std::vector<SettingsRow> options;
        options.push_back(secured ? option(result.section, "Enter Wi-Fi passcode", "Password of this network.",
                                           SettingsActionKind::WifiConnectSecret, name)
                                  : option(result.section, "Connect", "Open network. No password.",
                                           SettingsActionKind::WifiConnect, name));
        options_row(result, name, secured ? "Secured" : "Open", "Nearby network. Open it to connect.",
                    std::move(options));
    }
    return true;
}

bool bt_address(std::string_view address) {
    if (address.size() != 17)
        return false;
    for (size_t i = 0; i < address.size(); ++i) {
        const char ch = address[i];
        if (i % 3 == 2 ? ch != ':' : !((ch >= 'A' && ch <= 'F') || (ch >= '0' && ch <= '9')))
            return false;
    }
    return true;
}

void paired_rows(SettingsResult& result, std::atomic<bool>* cancel) {
    const auto response = command(kBluetooth, {"paired"}, cancel, 5000, kListCap);
    const auto lines = split(no_final_newline(response.output), '\n');
    if (!ok(response) || lines[0] != "address\tconnected\tname") {
        row(result, "Paired devices", "Unavailable");
        return;
    }

    std::set<std::string_view> addresses;
    bool more = false;
    SettingsResult devices;
    devices.section = result.section;
    for (size_t i = 1; i < lines.size(); ++i) {
        if (i + 1 == lines.size() && lines[i] == "incomplete") {
            more = true;
            break;
        }
        const auto columns = split(lines[i], '\t');
        if (columns.size() != 3 || !bt_address(columns[0]) || !display_record(columns[2], 128) ||
            !addresses.insert(columns[0]).second ||
            (columns[1] != "true" && columns[1] != "false" && columns[1] != "unknown")) {
            row(result, "Paired devices", "Invalid response");
            return;
        }
        const char* connection = columns[1] == "true" ? "Connected" :
                                 columns[1] == "false" ? "Paired" : "Status unknown";
        const std::string address(columns[0]);
        const std::string name = columns[2].empty() ? address : std::string(columns[2]);
        std::vector<SettingsRow> options;
        if (columns[1] == "true")
            options.push_back(option(result.section, "Disconnect", "It stays paired.",
                                     SettingsActionKind::BluetoothDisconnect, address));
        else
            options.push_back(option(result.section, "Connect", "Connect to this device.",
                                     SettingsActionKind::BluetoothConnect, address));
        options.push_back(option(result.section, "Forget", "Remove this device.",
                                 SettingsActionKind::BluetoothForget, address));
        options_row(devices, name, connection, address + " · paired", std::move(options));
    }
    if (devices.rows.empty() && !more)
        row(result, "Paired devices", "None");
    for (auto& device : devices.rows)
        result.rows.push_back(std::move(device));
    if (more)
        row(result, "Paired devices", "Some devices could not be listed");
}

constexpr std::array<std::pair<std::string_view, const char*>, 4> kSinks{{
    {"auto", "Automatic"}, {"codec", "Speaker or headphones"}, {"hdmi", "HDMI"}, {"bt", "Bluetooth"}
}};

bool sink_id(std::string_view sink) {
    return std::any_of(kSinks.begin(), kSinks.end(), [sink](const auto& choice) {
        return sink == choice.first;
    });
}

void audio_rows(SettingsResult& result, std::atomic<bool>* cancel) {
    const auto status = command(kAudio, {"status"}, cancel);
    const auto saved = one_line(command(kAudio, {"get"}, cancel));
    const auto live = field(status, "sink: ");
    const auto state = field(status, "state: ");
    std::string route = "Unavailable";
    for (const auto& sink : kSinks) {
        if (live != sink.first)
            continue;
        if (state == "available" || sink.first == "auto")
            route = sink.second;
        else if (state.compare(0, 15, "unavailable -- ") == 0)
            route = std::string(sink.second) + " · unavailable";
    }
    row(result, "Active route", route);
    if (!sink_id(saved)) {
        row(result, "Output", "Saved preference unavailable");
        return;
    }
    std::vector<std::string> labels;
    std::vector<std::string> ids;
    int selected = 0;
    for (std::size_t i = 0; i < kSinks.size(); ++i) {
        labels.emplace_back(kSinks[i].second);
        ids.emplace_back(kSinks[i].first);
        if (kSinks[i].first == saved)
            selected = static_cast<int>(i);
    }
    value_row(result, "Output", "Where sound plays.", std::move(labels),
              std::move(ids), selected, SettingsActionKind::AudioSetSink);
}

std::optional<bool> log_flag(std::string_view value) {
    if (value == "on" || value == "1" || value == "yes")
        return true;
    if (value == "off" || value == "0" || value == "no")
        return false;
    return std::nullopt;
}

const char* log_label(std::optional<bool> value) {
    return !value ? "Unavailable" : *value ? "On" : "Off";
}

std::optional<bool> saved_logs(std::atomic<bool>* cancel) {
    return log_flag(one_line(command(kCtl, {"get", "logs"}, cancel)));
}

std::optional<bool> effective_logs(std::atomic<bool>* cancel) {
    const auto result = command(kCtl, {"want", "logs"}, cancel);
    if (completed(result) && result.output.empty() && (result.status == 0 || result.status == 1))
        return result.status == 0;
    return std::nullopt;
}

std::string read_regular(const std::string& path, size_t cap) {
    const int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0)
        return {};
    struct stat st {};
    std::string result;
    if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode)) {
        char buffer[4096];
        for (;;) {
            const ssize_t count = read(fd, buffer, sizeof buffer);
            if (count == 0)
                break;
            if (count < 0 || static_cast<size_t>(count) > cap - result.size()) {
                result.clear();
                break;
            }
            result.append(buffer, static_cast<size_t>(count));
        }
    }
    close(fd);
    return result;
}

// ZLYME_VERSION_FILE is a host-test seam.
std::string installed_version() {
    const char* path = std::getenv("ZLYME_VERSION_FILE");
    return read_regular(path != nullptr && path[0] != '\0' ? path : "/usr/share/zlyme/version", 256);
}

bool development_restricted() {
    const char* allow = std::getenv("ZLYME_UPDATE_ALLOW_DEV");
    if (allow != nullptr && allow[0] == '1' && allow[1] == '\0')
        return false;
    return installed_version().find("zlyme21-dev") != std::string::npos;
}

bool zone_name(std::string_view name) {
    if (name.empty() || name.size() > 128 || name.front() == '/' || name.back() == '/' ||
        name.find("//") != name.npos)
        return false;
    return std::all_of(name.begin(), name.end(), [](char ch) {
        return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
               (ch >= '0' && ch <= '9') || ch == '/' || ch == '_' || ch == '+' || ch == '-';
    });
}

std::string timezone() {
    constexpr char localtime[] = "/etc/localtime";
    constexpr size_t limit = 65536;
    const auto live = read_regular(localtime, limit);
    if (live.compare(0, 4, "TZif") != 0)
        return {};
    // Follow the public localtime link to the owner's sidecar without
    // making the frontend know the legacy persistence directory.
    char link[512];
    const ssize_t size = readlink(localtime, link, sizeof link);
    if (size > 0 && static_cast<size_t>(size) < sizeof link) {
        std::string target(link, static_cast<size_t>(size));
        if (target.front() != '/')
            target.insert(0, "/etc/");
        const auto saved = read_regular(target + ".zone", 256);
        const auto zone = no_final_newline(saved);
        if (zone_name(zone) && live == read_regular(kZoneRoot + std::string(zone), limit))
            return std::string(zone);
    }
    if (live == read_regular(std::string(kZoneRoot) + "Etc/UTC", limit) ||
        live == read_regular(std::string(kZoneRoot) + "UTC", limit))
        return "UTC";
    return {};
}

std::set<std::string> zones() {
    const auto table = read_regular(std::string(kZoneRoot) + "zone.tab", 65536);
    std::set<std::string> result;
    for (const auto line : split(table, '\n')) {
        if (line.empty() || line.front() == '#')
            continue;
        const auto columns = split(line, '\t');
        if (columns.size() >= 3 && zone_name(columns[2]))
            result.emplace(columns[2]);
    }
    return result;
}

bool zone_exists(std::string_view zone) {
    const auto file = read_regular(kZoneRoot + std::string(zone), 65536);
    return file.compare(0, 4, "TZif") == 0;
}

void timezone_rows(SettingsResult& result, std::atomic<bool>* cancel) {
    const auto current = timezone();
    row(result, "Current time zone", current.empty() ? "Unknown" : current);
    auto add = [&](const std::string& title, const std::string& zone, bool used) {
        if (used)
            text_row(result, title, "In use", "This time zone is in use.", SettingsActionKind::SystemSetTimezone);
        else
            row(result, title, "Use this time zone.", SettingsActionKind::SystemSetTimezone);
        result.rows.back().action.value = zone;
    };
    if (zone_exists("UTC"))
        add("UTC", "UTC", current == "UTC");
    else if (zone_exists("Etc/UTC"))
        add("UTC", "Etc/UTC", current == "Etc/UTC" || current == "UTC");
    const auto list = zones();
    for (const auto& zone : list) {
        if (cancelled(cancel))
            break;
        // A product fixture can list zones omitted by a tzdata build.
        if (access((kZoneRoot + zone).c_str(), R_OK) == 0)
            add(zone, zone, current == zone);
    }
    if (list.empty())
        row(result, "Regional time zones", "Catalog unavailable");
}

struct ReleaseView {
    std::string name, kind, match, notes_status = "unavailable";
    long long bytes = 0;
    std::vector<std::string> notes;
};

constexpr int kReleaseCap = 32768;

// The check and the saved selection use the same records. An older selection
// can omit the comparison and the notes, but a check cannot.
bool parse_release(const CommandResult& records, const std::string& channel, bool checked, ReleaseView* view) {
    if (!ok(records) || field(records, "OK=") != "1" || field(records, "CHANNEL=") != channel)
        return false;
    view->name = field(records, "NAME=");
    view->kind = field(records, "KIND=");
    view->match = field(records, "MATCH=");
    const auto bytes = field(records, "TAR_SIZE=");
    const auto parsed = std::from_chars(bytes.data(), bytes.data() + bytes.size(), view->bytes);
    const bool matched = view->match == "exact-root" || view->match == "same-version" || view->match == "different";
    if (view->name.empty() || !display_record(view->name, 128) || (view->kind != "full" && view->kind != "delta") ||
        parsed.ec != std::errc{} || parsed.ptr != bytes.data() + bytes.size() || view->bytes <= 0 ||
        view->bytes > 8LL * 1024 * 1024 * 1024 || (!matched && (checked || !view->match.empty())))
        return false;
    const auto notes = field(records, "NOTES_STATUS=");
    if (notes.empty() && !checked)
        return true;
    if (notes != "present" && notes != "empty" && notes != "unavailable" && notes != "truncated")
        return false;
    view->notes_status = notes;
    for (const auto line : split(no_final_newline(records.output), '\n')) {
        if (line.substr(0, 5) != "NOTE=")
            continue;
        const auto note = line.substr(5);
        if (note.empty() || !display_record(note, 160) || view->notes.size() >= 120)
            return false;
        view->notes.emplace_back(note);
    }
    return view->notes.empty() == (notes == "empty" || notes == "unavailable");
}

SettingsResult refreshed(SettingsSection section, SettingsOutcome outcome, const char* message,
                         std::atomic<bool>* cancel);

// These write the internal boot memory. Nothing may cut one off.
CommandResult preloader_command(const char* verb) {
    const std::string bin = status_tool("zlyme-preloader");
    const char* args[] = {bin.c_str(), verb, nullptr};
    return run_to_completion(args, 262144, true);
}

// What the last write of this boot said. The next write needs a new start of
// the system. The file keeps it when a game or a Tool restarts the frontend.
std::mutex preloader_note_mu;
std::string preloader_note;

std::string preloader_note_path() {
    const char* env = std::getenv("ZLYME_UI_PRELOADER_RESULT");
    return env && env[0] ? env : "/run/zlyme/preloader-result";
}

std::string last_preloader_note() {
    const std::lock_guard<std::mutex> lock(preloader_note_mu);
    if (preloader_note.empty()) {
        std::ifstream in(preloader_note_path());
        std::getline(in, preloader_note);
    }
    return preloader_note;
}

void keep_preloader_note(const std::string& text) {
    const std::lock_guard<std::mutex> lock(preloader_note_mu);
    preloader_note = text;
    std::ofstream(preloader_note_path()) << text << '\n';
}

SettingsResult preloader_action(SettingsActionKind kind, std::atomic<bool>* cancel) {
    const auto section = SettingsSection::Recovery;
    const bool arm = kind == SettingsActionKind::RecoveryArm;
    const bool disarm = kind == SettingsActionKind::RecoveryDisarm;
    const std::string name = arm ? "Arm" : disarm ? "Disarm" : "Restore";
    // The owner names its reason last.
    const auto brief = [](const CommandResult& ran, const std::string& failure) {
        constexpr std::string_view prefix = "zlyme-preloader: ";
        std::string_view line = split(no_final_newline(ran.output), '\n').back();
        if (line.substr(0, prefix.size()) == prefix)
            line.remove_prefix(prefix.size());
        return line.empty() || !display_record(line, 120) ? failure : failure + " " + std::string(line);
    };
    const auto failed = [&](const std::string& message) {
        return refreshed(section, SettingsOutcome::Failed, message.c_str(), cancel);
    };
    if (const auto last = last_preloader_note(); !last.empty())
        return failed(last);
    if (arm) {
        const auto prepared = preloader_command("prepare-recovery");
        if (!ok(prepared))
            return failed(brief(prepared, "Prepare failed. Recovery was not armed."));
    }
    const auto ran = preloader_command(arm ? "arm-recovery" : disarm ? "disarm-recovery" : "restore");
    if (!ok(ran)) {
        const auto said = [&ran](const char* text) { return ran.output.find(text) != std::string::npos; };
        if (said("restored and verified"))
            return failed(name + " failed. The previous preloader was restored and verified.");
        // A write that began and did not say how it ended counts as this too.
        if (said("CRITICAL:") || said("write attempt")) {
            const std::string text = "CRITICAL: " + name + " failed and the old preloader could not be verified. "
                                     "MASKROM recovery may be needed.";
            keep_preloader_note(text);
            return failed(text);
        }
        return failed(brief(ran, name + " failed."));
    }
    SettingsResult result;
    result.section = section;
    result.outcome = SettingsOutcome::Verified;
    row(result, "Shut down", arm ? "To enter MASKROM: shut down, remove the right-hand card, then power on." :
                                   "The write was verified.", SettingsActionKind::PowerOff);
    row(result, "Restart", "A normal restart.", SettingsActionKind::Restart);
    result.message = arm ? "Recovery is armed. To enter MASKROM: shut down, remove the right-hand card, then power on." :
                     disarm ? "The normal preloader was restored and verified." :
                              "The original preloader was restored and verified.";
    keep_preloader_note(result.message);
    return result;
}

void update_rows(SettingsResult& result, std::atomic<bool>* cancel) {
    const auto channel = one_line(command(kCtl, {"get", "update_channel"}, cancel));
    const bool channel_ok = channel == "releases" || channel == "prereleases";
    if (channel_ok)
        value_row(result, "Channel", "Releases are final versions. Prereleases are test builds.",
                  {"Releases", "Prereleases"}, {"releases", "prereleases"},
                  channel == "prereleases" ? 1 : 0, SettingsActionKind::UpdateSetChannel);
    else
        row(result, "Channel", "Unavailable");
    auto version = installed_version();
    version = std::string(no_final_newline(version));
    row(result, "Installed", !version.empty() && display_record(version, 128) ? version : "Unavailable");
    result.rows.back().help = "An update can also be copied to the SD card.";

    ReleaseView release;
    const bool selected = channel_ok &&
        parse_release(command("zlyme-release-preview", {"--native-selection"}, cancel, kReadMs, kReleaseCap),
                      channel, false, &release);
    if (selected) {
        SettingsResult page;
        row(page, "Release", release.name);
        row(page, "Installed root", release.match == "exact-root" ? "Matches" :
                                    release.match == "same-version" ? "Same version" :
                                    release.match == "different" ? "Different" : "Not compared");
        row(page, "Transport", release.kind == "delta" ? "Delta" : "Full OTA");
        row(page, "Size", std::to_string((release.bytes + 1048575) / 1048576) + " MiB");
        options_row(result, "Available", release.name, release.name, std::move(page.rows));
    } else
        row(result, "Available", "Not checked");
    if (channel_ok)
        row(result, "Check for update", "Look for a newer version. Needs Wi-Fi.",
            SettingsActionKind::UpdateCheck);
    else
        blocked_row(result, "Check for update", "The update channel is unavailable.");
    if (development_restricted())
        blocked_row(result, "Download and queue",
                    "This test image updates from the SD card only.");
    else if (!selected)
        blocked_row(result, "Download and queue", "Check for an update first.");
    else
        row(result, "Download and queue",
            std::string(release.kind == "delta" ? "Delta" : "Full") +
                " update. It is checked, then installed on restart.",
            SettingsActionKind::UpdateDownload, channel);
    if (!selected)
        row(result, "Notes", "Check for an update first.");
    else if (release.notes.empty())
        row(result, "Notes", release.notes_status == "empty" ? "No notes" : "Unavailable");
    else {
        std::vector<SettingsRow> lines;
        for (auto& note : release.notes) {
            SettingsRow line;
            line.title = std::move(note);
            line.form = SettingsForm::Note;
            lines.push_back(std::move(line));
        }
        if (release.notes_status == "truncated") {
            SettingsRow line;
            line.title = "The rest of these notes is not shown.";
            line.form = SettingsForm::Note;
            lines.push_back(std::move(line));
        }
        options_row(result, "Notes", {}, "What changed in " + release.name + ".", std::move(lines));
        result.rows.back().form = SettingsForm::Nav;
    }

    // Queue state and its actions are native. They follow the original rows.
    const auto status = command("zlyme-update", {"status"}, cancel, kReadMs, 2048);
    const auto queued = field(status, "queued=");
    const auto pending = field(status, "pending=");
    const bool staged = field(status, "pending/zlyme=") == "yes (reboot to commit)";
    if (!pending.empty() && display_record(pending, 128))
        row(result, staged ? "Ready to install" : "Queued update", pending);
    if (!field(status, "failed=").empty())
        row(result, "Update status", "Last update failed");
    if (queued == "yes" && !staged) {
        row(result, "Reboot now", "Restart and install the update.", SettingsActionKind::UpdateReboot);
        row(result, "Later", "Install it the next time you restart.", SettingsActionKind::UpdateLater);
        row(result, "Cancel queued update", "Keep the current version.",
            SettingsActionKind::UpdateCancel);
    } else if (staged)
        blocked_row(result, "Cancel queued update", "Too late to cancel. Restart to finish.");
}

SettingsResult refreshed(SettingsSection section, SettingsOutcome outcome, const char* message,
                         std::atomic<bool>* cancel) {
    auto result = read_settings(section, cancel);
    if (!cancelled(cancel)) {
        result.outcome = outcome;
        result.message = message;
    }
    return result;
}

}  // namespace

SettingsResult read_settings(SettingsSection section, std::atomic<bool>* cancel) {
    SettingsResult result;
    result.section = section;
    if (cancelled(cancel)) {
        result.outcome = SettingsOutcome::Cancelled;
        return result;
    }
    switch (section) {
    case SettingsSection::Network:
        link_row(result, "Wi-Fi", link_label(wifi_link(cancel)), SettingsSection::WifiNetworks,
                 "Networks, country and diagnostics.");
        link_row(result, "Bluetooth", link_label(bluetooth_link(cancel)), SettingsSection::Bluetooth,
                 "Pair HID controllers and headsets");
        {
            const auto proxy = command("zlyme-proxy", {"get"}, cancel, kReadMs, 512);
            const auto enabled = field(proxy, "enabled=");
            link_row(result, "Proxy", enabled == "1" ? "On" : enabled == "0" ? "Off" : "Unavailable",
                     SettingsSection::Proxy, "HTTP or SOCKS5 for applications. Not a VPN.");
        }
        {
            const auto ssh = command("zlyme-ssh-auth", {"status"}, cancel);
            const bool set = ssh.output.find("set") == 0;
            const bool empty = ssh.output.find("empty") == 0;
            text_row(result, "SSH password", set ? "Set" : empty ? "Empty" : "Unavailable",
                     "Password for the root login.", SettingsActionKind::SshSet);
            row(result, "Clear SSH password", "Remove the SSH password. SSH stays on.", SettingsActionKind::SshClear);
        }
        {
            const auto samba = command("zlyme-samba-auth", {"status"}, cancel);
            text_row(result, "Samba password",
                     samba.output.find("set") == 0 ? "Set" :
                     samba.output.find("default") == 0 ? "Default" : "Unavailable",
                     "Password for the storage share.", SettingsActionKind::SambaSet);
        }
        break;
    case SettingsSection::Proxy: {
        const auto proxy = command("zlyme-proxy", {"get"}, cancel, kReadMs, 512);
        const auto enabled = field(proxy, "enabled=");
        if (enabled == "0" || enabled == "1")
            value_row(result, "Proxy", "Off leaves applications direct.", {"Off", "On"}, {"0", "1"},
                      enabled == "1" ? 1 : 0, SettingsActionKind::ProxySetEnabled);
        else
            row(result, "Proxy", "Unavailable");
        const auto protocol = field(proxy, "protocol=");
        if (protocol == "http" || protocol == "socks5")
            value_row(result, "Protocol", "SOCKS5 resolves names through the proxy.", {"HTTP", "SOCKS5"},
                      {"http", "socks5"}, protocol == "socks5" ? 1 : 0, SettingsActionKind::ProxyProtocol);
        else
            row(result, "Protocol", "Unavailable");
        const auto host = field(proxy, "host=");
        text_row(result, "Host", !ok(proxy) ? "Unavailable" : host.empty() ? "Not set" : host, "Name or address of the proxy.",
                 SettingsActionKind::ProxySetHost);
        const auto port = field(proxy, "port=");
        text_row(result, "Port", !ok(proxy) ? "Unavailable" : port.empty() ? "Not set" : port, "Port of the proxy, 1 to 65535.",
                 SettingsActionKind::ProxySetPort);
        row(result, "Test proxy", "Try a short download through the proxy.", SettingsActionKind::ProxyTest);
        break;
    }
    case SettingsSection::WifiNetworks: {
        const auto link = wifi_link(cancel);
        row(result, "Wi-Fi", link_label(link));
        const auto saved = country(cancel);
        text_row(result, "Country", saved.empty() ? "Unavailable" : saved == "00" ? "World (00)" : saved,
                 "Country where the device is used. 00 is worldwide.", SettingsActionKind::WifiSetCountry);
        if (!radio_up(link)) {
            row(result, "Wi-Fi diagnostics", link == LinkState::Off ? "Wi-Fi is off" : "Unavailable");
            break;
        }
        const auto diag = one_line(command(kWifi, {"log-level"}, cancel));
        if (diag == "debug" || diag == "warning")
            value_row(result, "Wi-Fi diagnostics", "Write extra WiFi logs.",
                      {"Off", "On"}, {"warning", "debug"}, diag == "debug" ? 1 : 0,
                      SettingsActionKind::WifiSetLog);
        else
            row(result, "Wi-Fi diagnostics", "Unavailable");
        row(result, "Scan networks", "Look for nearby networks.", SettingsActionKind::WifiScan);
        wifi_profiles(result, link, cancel);
        break;
    }
    case SettingsSection::Bluetooth: {
        const auto link = bluetooth_link(cancel);
        const char* bluetooth = "Service did not answer";
        if (link == LinkState::Connected)
            bluetooth = "Connected";
        else if (link == LinkState::Disconnected)
            bluetooth = "Disconnected";
        else if (link == LinkState::Off)
            bluetooth = "Off · enable from Quick Menu";
        else if (link == LinkState::Unavailable)
            bluetooth = "Adapter not present";
        row(result, "Bluetooth", bluetooth);
        if (radio_up(link)) {
            row(result, "Scan devices", "Look for devices in pairing mode. B cancels.", SettingsActionKind::BluetoothScan);
            paired_rows(result, cancel);
        }
        break;
    }
    case SettingsSection::Audio:
        audio_rows(result, cancel);
        break;
    case SettingsSection::System: {
        nav_row(result, "Display", "Refresh rate, screen timeout and HDMI resolution.", SettingsSection::Display);
        row(result, "Joysticks", "Stick calibration, deadzone and rumble.", SettingsActionKind::OpenControllers);
        row(result, "Storage", "Library cards, game folders, PortMaster, and formatting.",
            SettingsActionKind::OpenStorage);
        nav_row(result, "Advanced", "GPU, power features, logs, reset, and recovery.", SettingsSection::Advanced);
        nav_row(result, "Audio", "Sound output.", SettingsSection::Audio);
        const auto led = one_line(command(kCtl, {"get", "led"}, cancel));
        if (led == "battery" || led == "off" || led == "green" || led == "red") {
            int selected = led == "green" ? 1 : led == "red" ? 2 : led == "off" ? 3 : 0;
            value_row(result, "Status LED", "Auto follows the battery and charger.",
                      {"Auto", "Green", "Red", "Off"},
                      {"led=battery", "led=green", "led=red", "led=off"}, selected,
                      SettingsActionKind::SystemSetFlag);
        } else
            row(result, "Status LED", "Unavailable");
        const ShellPrefsFile loaded = load_shell_prefs_file(shell_prefs_path());
        const bool readable = loaded.status != ShellPrefsStatus::Invalid &&
                              loaded.status != ShellPrefsStatus::Newer &&
                              loaded.status != ShellPrefsStatus::Unreadable;
        const ShellPrefs& prefs = loaded.value;
        if (!readable) {
            row(result, "System settings", "Saved file could not be read");
        } else {
            timeout_row(result, "Suspend timeout", "suspend_timeout",
                        "Time before device goes to sleep after screen is off (5-600s). Never disables it. Not while charging.",
                        prefs.suspend_timeout);
            value_row(result, "Show clock", "Clock in the status bar.", {"Off", "On"},
                      {"clock=0", "clock=1"}, prefs.show_clock ? 1 : 0, SettingsActionKind::GamesSetFlag);
            value_row(result, "Show 24h time format", "Show clock in the 24hrs time format", {"Off", "On"},
                      {"clock_24h=0", "clock_24h=1"}, prefs.clock_24h ? 1 : 0, SettingsActionKind::GamesSetFlag);
        }
        const auto zone = timezone();
        link_row(result, "Time zone", zone.empty() ? "Unknown" : zone, SettingsSection::Timezone,
                 "Local time for the clock.");
        if (readable) {
            value_row(result, "Haptic feedback", "Short vibration at start, wake, restart and power off.", {"Off", "On"},
                      {"haptics=0", "haptics=1"}, prefs.haptics ? 1 : 0, SettingsActionKind::GamesSetFlag);
            value_row(result, "Keep awake on USB", "Do not sleep while connected to a computer.", {"Off", "On"},
                      {"keep_awake_usb=0", "keep_awake_usb=1"}, prefs.keep_awake_usb ? 1 : 0,
                      SettingsActionKind::GamesSetFlag);
        }
        const auto backup = backup_label(cancel);
        text_row(result, "Backup now", backup,
                 "Saves settings, including passwords. Not games or the whole card.", SettingsActionKind::ConfigBackup);
        if (backup == "Present" || backup == "From zlyme44")
            row(result, "Restore backup", "Put the saved settings back. Zlyme restarts.", SettingsActionKind::ConfigRestore);
        else
            blocked_row(result, "Restore backup", "There is no backup yet.");
        row(result, "Reset to defaults", "Clock, haptics, sleep, USB and LED. Time zone stays.",
            SettingsActionKind::SystemReset);
        break;
    }
    case SettingsSection::Display: {
        const auto refresh = one_line(command(kCtl, {"get", "refresh"}, cancel));
        if (refresh == "60" || refresh == "50" || refresh == "40")
            value_row(result, "Panel refresh", "DSI modes from the ROCKNIX panel timings (60 / 50 / 40).",
                      {"60 Hz", "50 Hz (PAL)", "40 Hz"}, {"refresh=60", "refresh=50", "refresh=40"},
                      refresh == "50" ? 1 : refresh == "40" ? 2 : 0, SettingsActionKind::SystemSetFlag);
        else
            row(result, "Panel refresh", "Unavailable");
        const ShellPrefsFile loaded = load_shell_prefs_file(shell_prefs_path());
        if (loaded.status == ShellPrefsStatus::Invalid || loaded.status == ShellPrefsStatus::Newer ||
            loaded.status == ShellPrefsStatus::Unreadable) {
            row(result, "Screen timeout", "Saved file could not be read");
        } else {
            const ShellPrefs prefs = loaded.value;
            timeout_row(result, "Screen timeout", "screen_timeout",
                        "Period of inactivity before screen turns off (0-600s)", prefs.screen_timeout);
        }
        {
            const auto modes = command(kCtl, {"hdmi-modes"}, cancel, kReadMs, kListCap);
            const auto saved = command(kCtl, {"get", "display_mode"}, cancel);
            const auto current = one_line(saved);
            std::vector<std::string> labels;
            std::vector<std::string> ids;
            int selected = -1;
            // Without the saved mode, the first one listed would look saved and
            // Confirm would write it.
            if (ok(modes) && ok(saved)) {
                for (const auto line : split(no_final_newline(modes.output), '\n')) {
                    if (line.empty() || line.find_first_of(" \t\r/") != line.npos)
                        continue;
                    labels.emplace_back(line);
                    ids.push_back("display_mode=" + std::string(line));
                    if (line == current)
                        selected = static_cast<int>(labels.size() - 1);
                }
            }
            if (labels.empty())
                row(result, "Display resolution", "Unavailable");
            else {
                if (selected < 0 && !current.empty()) {
                    labels.insert(labels.begin(), current);
                    ids.insert(ids.begin(), "display_mode=" + current);
                    selected = 0;
                } else if (selected < 0)
                    selected = 0;
                value_row(result, "Display resolution", "Cycle an attached HDMI connector.",
                          std::move(labels), std::move(ids), selected, SettingsActionKind::SystemSetFlag);
            }
        }
        row(result, "Reset to defaults", "Screen timeout and panel refresh.",
            SettingsActionKind::DisplayReset);
        break;
    }
    case SettingsSection::Advanced: {
        const auto gpu = one_line(command(kCtl, {"get", "gpu"}, cancel));
        if (gpu == "libmali" || gpu == "panfrost")
            value_row(result, "GPU", "libmali adds Vulkan. Takes effect on next boot.",
                      {"Panfrost", "libmali"}, {"gpu=panfrost", "gpu=libmali"}, gpu == "libmali" ? 1 : 0,
                      SettingsActionKind::SystemSetFlag);
        else
            row(result, "GPU", "Unavailable");
        const auto undervolt = one_line(command(kCtl, {"get", "undervolt"}, cancel));
        if (undervolt == "off" || undervolt == "l1" || undervolt == "l2" || undervolt == "l3") {
            int selected = undervolt == "l1" ? 1 : undervolt == "l2" ? 2 : undervolt == "l3" ? 3 : 0;
            value_row(result, "CPU undervolt", "Lower CPU voltage. Can be unstable. Takes effect on next boot.",
                      {"Off", "L1", "L2", "L3"},
                      {"undervolt=off", "undervolt=l1", "undervolt=l2", "undervolt=l3"}, selected,
                      SettingsActionKind::SystemSetFlag);
        } else
            row(result, "CPU undervolt", "Unavailable");
        const auto zram = one_line(command(kCtl, {"get", "zram"}, cancel));
        if (zram == "on" || zram == "off")
            value_row(result, "ZRAM swap", "Compressed memory for heavy games. Turn it off if one stutters.", {"Off", "On"},
                      {"zram=off", "zram=on"}, zram == "on" ? 1 : 0, SettingsActionKind::SystemSetFlag);
        else
            row(result, "ZRAM swap", "Unavailable");
        const auto otg = one_line(command(kCtl, {"get", "otg"}, cancel));
        if (otg == "on" || otg == "off")
            value_row(result, "USB OTG (top)", "Off saves a little power. Takes effect on next boot.",
                      {"Off", "On"}, {"otg=off", "otg=on"}, otg == "on" ? 1 : 0, SettingsActionKind::SystemSetFlag);
        else
            row(result, "USB OTG (top)", "Unavailable");
        const auto hdmi = one_line(command(kCtl, {"get", "hdmi"}, cancel));
        if (hdmi == "on" || hdmi == "off")
            value_row(result, "HDMI port", "Off saves a little power. Takes effect on next boot.",
                      {"Off", "On"}, {"hdmi=off", "hdmi=on"}, hdmi == "on" ? 1 : 0,
                      SettingsActionKind::SystemSetFlag);
        else
            row(result, "HDMI port", "Unavailable");
        const auto sd2 = one_line(command(kCtl, {"get", "sd2"}, cancel));
        if (sd2 == "on" || sd2 == "off")
            value_row(result, "Second SD slot", "",
                      {"Off", "On"}, {"sd2=off", "sd2=on"}, sd2 == "on" ? 1 : 0, SettingsActionKind::SystemSetFlag);
        else
            row(result, "Second SD slot", "Unavailable");
        result.rows.back().help = std::string("Takes effect on next boot. Second card: ") +
                                  (sd2_listed() ? "listed." : "not listed.");
        const auto saved = saved_logs(cancel);
        if (saved)
            value_row(result, "System logs", "", {"Off", "On"},
                      {"logs=off", "logs=on"}, *saved ? 1 : 0, SettingsActionKind::SystemSetFlag);
        else
            row(result, "System logs", "Unavailable");
        result.rows.back().help = std::string("Write logs to the card. Takes effect on next boot. This boot: ") +
                                  log_label(effective_logs(cancel)) + ".";
        nav_row(result, "Recovery", "Preloader status, MASKROM recovery, and stock restore.",
                 SettingsSection::Recovery);
        row(result, "Reset Settings", "Put settings back to defaults. Games, saves, Wi-Fi and paired devices stay.",
            SettingsActionKind::ResetSettings);
        row(result, "Factory Reset", "Also restores the bundled Tools and Emus. Games, saves and Wi-Fi stay. Zlyme restarts.",
            SettingsActionKind::FactoryReset);
        break;
    }
    case SettingsSection::Timezone:
        timezone_rows(result, cancel);
        break;
    case SettingsSection::Update:
        update_rows(result, cancel);
        break;
    case SettingsSection::Games: {
        const ShellPrefsFile loaded = load_shell_prefs_file(shell_prefs_path());
        if (loaded.status == ShellPrefsStatus::Invalid || loaded.status == ShellPrefsStatus::Newer ||
            loaded.status == ShellPrefsStatus::Unreadable) {
            row(result, "Game settings", "Saved file could not be read");
            break;
        }
        const ShellPrefs prefs = loaded.value;
        nav_row(result, "RetroAchievements", "Achievement tracking settings",
                 SettingsSection::RetroAchievements);
        row(result, "Clean junk", "Remove desktop metadata and trash folders.",
            SettingsActionKind::GameCleanup, "junk");
        row(result, "Orphan saves / states", "Remove saves whose ROM is missing from that same card.",
            SettingsActionKind::GameCleanup, "orphan-saves");
        row(result, "Orphan boxart", "Remove artwork whose ROM is missing.",
            SettingsActionKind::GameCleanup, "orphan-media");
        row(result, "Orphan game preferences", "Remove settings for games that no longer exist.",
            SettingsActionKind::GameCleanup, "orphan-prefs");
        row(result, "Clear Recents", "Clear the Recently Played list.",
            SettingsActionKind::GameCleanup, "recents");
        row(result, "Reset RetroArch core options", "Reset per-core RetroArch options.",
            SettingsActionKind::GameCleanup, "ra-cores");
        row(result, "Reset RetroArch configuration",
            "Put RetroArch settings back to defaults. Core options, saves and BIOS stay.",
            SettingsActionKind::GameCleanup, "ra-cfg");
        row(result, "Reset standalone settings", "Put other emulators back to defaults. Saves stay.",
            SettingsActionKind::GameCleanup, "standalones");
        row(result, "Reset PortMaster",
            "Delete PortMaster and its settings. Installed ports stay.",
            SettingsActionKind::GameResetPortmaster);
        row(result, "Orphan per-ROM RetroArch configs",
            "Remove per-ROM RetroArch configs whose ROM is missing.",
            SettingsActionKind::GameCleanup, "ra-rom-cfg");
        value_row(result, "Show empty systems", "List systems that have no games.", {"Hide", "Show"},
                  {"show_empty=0", "show_empty=1"}, prefs.show_empty ? 1 : 0, SettingsActionKind::GamesSetFlag);
        {
            const RaPolicy policy = read_ra_policy();
            if (policy.unread) {
                for (const char* title : {"Save state notification", "Screenshot notification",
                                          "Screenshot notification duration"})
                    blocked_row(result, title, "The saved notification settings could not be read.");
            } else {
                // RetroArch has one switch for both.
                value_row(result, "Save state notification", "Message when a state is saved or loaded.", {"Off", "On"},
                          {"notify_state=0", "notify_state=1"}, policy.notify_save || policy.notify_load ? 1 : 0,
                          SettingsActionKind::GamesSetFlag);
                value_row(result, "Screenshot notification", "Message when a screenshot is taken.", {"Off", "On"},
                          {"notify_shot=0", "notify_shot=1"}, policy.notify_shot ? 1 : 0, SettingsActionKind::GamesSetFlag);
                std::vector<std::string> labels{"Short", "Medium", "Long"};
                std::vector<std::string> ids{"notifyDuration=0", "notifyDuration=3", "notifyDuration=4"};
                int selected = policy.notify_duration >= 4 ? 2 : policy.notify_duration == 3 ? 1 : 0;
                value_row(result, "Screenshot notification duration", "How long that message stays on screen.",
                          std::move(labels), std::move(ids), selected, SettingsActionKind::GamesSetFlag);
            }
        }
        row(result, "Reset Games defaults", "Empty systems and game notifications.",
            SettingsActionKind::GamesReset);
        break;
    }
    case SettingsSection::RetroAchievements: {
        const auto policy = read_ra_policy();
        if (policy.unread) {
            for (const char* title : {"Enable Achievements", "Username", "Password", "Authenticate", "Status",
                                      "Show notifications", "Show challenge indicators",
                                      "Progress notifications", "Reset to defaults"})
                blocked_row(result, title, "The saved RetroAchievements settings could not be read.");
            break;
        }
        value_row(result, "Enable Achievements", "Enable RetroAchievements integration", {"Off", "On"},
                  {"raEnable=0", "raEnable=1"}, policy.enable ? 1 : 0, SettingsActionKind::RaSetFlag);
        text_row(result, "Username", policy.user.empty() ? "Not set" : policy.user,
                 "RetroAchievements account name. Changing it signs you out.", SettingsActionKind::RaSetUser);
        text_row(result, "Password", policy.password_set ? "Set" : "Empty", "Password of that account.",
                 SettingsActionKind::RaSetPassword);
        row(result, "Authenticate", "Test credentials and retrieve API token",
            SettingsActionKind::RaAuthenticate);
        row(result, "Status", policy.token_set ? "Token present; verify" : "Not authenticated");
        value_row(result, "Show notifications", "Show achievement unlock notifications", {"Off", "On"},
                  {"raShowNotifications=0", "raShowNotifications=1"}, policy.notify ? 1 : 0,
                  SettingsActionKind::RaSetFlag);
        value_row(result, "Show challenge indicators", "Show a trophy indicator while a challenge achievement is active", {"Off", "On"},
                  {"raChallengeIndicators=0", "raChallengeIndicators=1"}, policy.challenge ? 1 : 0,
                  SettingsActionKind::RaSetFlag);
        value_row(result, "Progress notifications", "Show progress toward an achievement.",
                  {"Off", "On"}, {"raProgressNotificationDuration=0", "raProgressNotificationDuration=1"},
                  policy.progress ? 1 : 0, SettingsActionKind::RaSetFlag);
        // Only the previous frontend kept unlocks like this.
        if (policy.ledger)
            row(result, "Sync offline unlocks", "Send older unlocks saved offline.", SettingsActionKind::RaSync);
        row(result, "Reset to defaults",
            "Achievement options only. The account stays.",
            SettingsActionKind::RaReset);
        break;
    }
    case SettingsSection::Recovery: {
        const auto status = command("zlyme-preloader", {"status-machine"}, cancel, 2500, 2048);
        auto named = [&](const char* key, std::initializer_list<std::pair<const char*, const char*>> names,
                         const char* unknown) {
            const auto value = field(status, std::string(key) + "=");
            for (const auto& name : names) {
                if (value == name.first)
                    return name.second;
            }
            return unknown;
        };
        if (!ok(status))
            row(result, "Preloader status", "Unavailable");
        else {
            const char* mode = named("mode", {{"normal", "Normal"}, {"recovery", "Recovery armed"}}, "Unknown");
            const auto battery = field(status, "battery=");
            const bool charging = field(status, "charger=") == "charging";
            SettingsResult page;
            row(page, "Preloader", mode);
            row(page, "Recovery", named("recovery", {{"ready", "Ready"}, {"armed", "Armed"},
                                                      {"not-prepared", "Not prepared"}, {"invalid", "Invalid"}}, "Unknown"));
            row(page, "Source backup", named("source_backup", {{"available", "Available"},
                                                                {"missing", "Missing"}}, "Unknown"));
            row(page, "Stock restore", named("stock_restore", {{"available", "Available"},
                                                                {"unavailable", "Unavailable"}}, "Unknown"));
            row(page, "Battery", battery.empty() || !display_record(battery, 8) ? "Unknown" :
                                 battery + "%" + (charging ? " · charging" : ""));
            options_row(result, "Preloader status", mode, "Internal boot memory state.", std::move(page.rows));
        }
        const std::string note = last_preloader_note();
        result.message = note;
        const auto recovery = [&](const char* title, const char* help, const char* warning, SettingsActionKind kind,
                                  bool available, const char* reason) {
            if (!note.empty())
                return blocked_row(result, title, note.c_str());
            if (!available)
                return blocked_row(result, title, reason);
            std::vector<SettingsRow> page;
            page.push_back(option(result.section, "Cancel", warning, SettingsActionKind::Dismiss, {}));
            page.push_back(option(result.section, title, warning, kind, {}));
            options_row(result, title, {}, help, std::move(page));
            result.rows.back().form = SettingsForm::Nav;
        };
        const auto mode = field(status, "mode=");
        recovery("Arm MASKROM recovery", "A bootable card in the right slot still boots. Without one, startup enters MASKROM.",
                 "Installs a recovery preloader in internal memory. Internal stock boot stays off until it is disarmed.",
                 SettingsActionKind::RecoveryArm, mode == "normal", "Only for a normal preloader.");
        recovery("Disarm MASKROM recovery", "Restores the exact image from before recovery.",
                 "Writes that saved image back. It does not restore the original Miyoo preloader.",
                 SettingsActionKind::RecoveryDisarm, mode == "recovery", "Recovery is not armed.");
        recovery("Restore stock preloader", "Restores the original Miyoo preloader.",
                 "This is not how you leave MASKROM recovery.",
                 SettingsActionKind::RecoveryStock, field(status, "stock_restore=") == "available",
                 "No original preloader is available.");
        break;
    }
    }
    if (cancelled(cancel)) {
        result.rows.clear();
        result.outcome = SettingsOutcome::Cancelled;
    }
    return result;
}

SettingsResult apply_settings(const SettingsAction& action, std::atomic<bool>* cancel) {
    const auto section = action.section;
    const auto& value = action.value;
    auto finish = [&](SettingsOutcome outcome, const char* message) {
        return refreshed(section, outcome, message, cancel);
    };
    auto ask = [&](std::string question, const char* accept) {
        auto result = refreshed(section, SettingsOutcome::Read, "", cancel);
        if (!cancelled(cancel)) {
            result.question = std::move(question);
            result.accept = accept;
        }
        return result;
    };
    if (cancelled(cancel))
        return read_settings(section, cancel);
    switch (action.kind) {
    case SettingsActionKind::None:
    case SettingsActionKind::Open:
    case SettingsActionKind::OpenControllers:
    case SettingsActionKind::OpenStorage:
        return read_settings(section, cancel);
    case SettingsActionKind::WifiScan:
        if (section == SettingsSection::WifiNetworks) {
            auto scan = command(kWifi, {"scan-details"}, cancel, 9000, kListCap);
            auto result = read_settings(section, cancel);
            if (!cancelled(cancel)) {
                if (!wifi_scan_rows(result, scan)) {
                    result.outcome = SettingsOutcome::Failed;
                    result.message = wifi_scan_failure(scan);
                } else {
                    result.outcome = SettingsOutcome::Verified;
                    result.message = "Scan finished";
                }
            }
            return result;
        }
        break;
    case SettingsActionKind::WifiReconnect:
        if (section == SettingsSection::WifiNetworks && profile_id(value) &&
            !action.expected.empty() && display_record(action.expected, 128)) {
            const auto changed = command(kWifi, {"reconnect", value, action.expected}, cancel, 35000);
            if (ok(changed) && wifi_link(cancel) == LinkState::Connected)
                return finish(SettingsOutcome::Verified, "Associated with the saved network");
            return finish(SettingsOutcome::Failed, "Saved network association was not confirmed");
        }
        break;
    case SettingsActionKind::WifiSetLog:
        if (section == SettingsSection::WifiNetworks && (value == "warning" || value == "debug")) {
            const auto saved = command(kWifi, {"log-level", value}, cancel);
            if (ok(saved) && one_line(command(kWifi, {"log-level"}, cancel)) == value)
                return finish(SettingsOutcome::Verified, "Wi-Fi diagnostics saved");
            return finish(SettingsOutcome::Failed, "Wi-Fi diagnostics were not verified");
        }
        break;
    case SettingsActionKind::WifiForget:
        if (section == SettingsSection::WifiNetworks && profile_id(value) &&
            !action.expected.empty() && display_record(action.expected, 128)) {
            if (!action.confirmed)
                break;
            const auto changed = command(kWifi, {"forget-id", value, action.expected}, cancel, 3500);
            if (!ok(changed))
                return finish(SettingsOutcome::Failed, "Saved network was not forgotten");
            const auto profiles = command(kWifi, {"profiles"}, cancel, kReadMs, kListCap);
            const auto lines = split(no_final_newline(profiles.output), '\n');
            if (!ok(profiles) || lines.empty() || lines[0] != "network id / ssid / bssid / flags")
                return finish(SettingsOutcome::Failed, "Saved network removal was not verified");
            for (size_t i = 1; i < lines.size(); ++i) {
                const auto columns = split(lines[i], '\t');
                if (columns.size() == 4 && columns[0] == value)
                    return finish(SettingsOutcome::Failed, "Saved network removal was not verified");
            }
            return finish(SettingsOutcome::Verified, "Saved network forgotten");
        }
        break;
    case SettingsActionKind::WifiDisconnect:
        if (section == SettingsSection::WifiNetworks && profile_id(value) &&
            !action.expected.empty() && display_record(action.expected, 128)) {
            // The device may have roamed to another profile since the list was read.
            const auto status = command(kWifi, {"status"}, cancel, kReadMs, 2048);
            const auto id = field(status, "id=");
            if (!ok(status))
                return finish(SettingsOutcome::Failed, "Wi-Fi state could not be read. Nothing was disconnected");
            if (field(status, "ssid=") != action.expected || (!id.empty() && id != value))
                return finish(SettingsOutcome::Failed, "This network is no longer the connected one");
            const auto changed = command(kWifi, {"disconnect"}, cancel);
            if (ok(changed) && wifi_link(cancel) == LinkState::Disconnected)
                return finish(SettingsOutcome::Verified, "Disconnected. The network stays saved.");
            return finish(SettingsOutcome::Failed, "Wi-Fi disconnect was not confirmed");
        }
        break;
    case SettingsActionKind::WifiConnect:
    case SettingsActionKind::WifiConnectSecret:
        if (section == SettingsSection::WifiNetworks && !value.empty() && display_record(value, 128)) {
            CommandResult changed;
            if (action.kind == SettingsActionKind::WifiConnectSecret) {
                if (action.secret.size() < 8 || action.secret.size() > 63)
                    return finish(SettingsOutcome::Failed, "Passphrase was not accepted");
                std::string secret = action.secret;
                secret.push_back('\n');
                changed = command(kWifi, {"connect-psk", value}, cancel, 35000, 512, &secret);
                secret.assign(secret.size(), '\0');
            } else
                changed = command(kWifi, {"connect", value}, cancel, 35000);
            const auto status = command(kWifi, {"status"}, cancel, kReadMs, 2048);
            const auto ssid = field(status, "ssid=");
            if (ok(changed) && wifi_link(cancel) == LinkState::Connected && ssid == value)
                return finish(SettingsOutcome::Verified, "Associated with the selected network");
            return finish(SettingsOutcome::Failed, "Association with the selected network was not confirmed");
        }
        break;
    case SettingsActionKind::BluetoothScan:
        if (section == SettingsSection::Bluetooth) {
            const auto scan = command(kBluetooth, {"scan"}, cancel, 24000, kListCap);
            auto result = read_settings(section, cancel);
            if (cancelled(cancel) || scan.killed || scan.status == 124) {
                command(kBluetooth, {"scan-off"}, nullptr, 3000);
            }
            if (cancelled(cancel)) {
                result.outcome = SettingsOutcome::Cancelled;
                result.message = "Bluetooth discovery cancelled";
            } else if (scan.killed || scan.status == 124) {
                result.outcome = SettingsOutcome::Failed;
                result.message = "Bluetooth discovery timed out";
            } else if (scan.status == 2) {
                result.outcome = SettingsOutcome::Failed;
                result.message = "Bluetooth device enumeration unavailable";
            } else if (!ok(scan)) {
                result.outcome = SettingsOutcome::Failed;
                result.message = "Bluetooth discovery failed to start";
            } else {
                const auto lines = split(no_final_newline(scan.output), '\n');
                if (lines.empty() || lines[0] != "address\tpaired\ttrusted\tconnected\tname") {
                    result.outcome = SettingsOutcome::Failed;
                    result.message = "Scan results are unavailable";
                } else {
                    result.outcome = SettingsOutcome::Verified;
                    result.message = lines.size() == 1 ? "Scan finished. No devices found."
                                                       : "Scan finished. Open a new device to pair it.";
                    // Discovered devices come before the paired ones.
                    SettingsResult found;
                    found.section = section;
                    for (size_t i = 1; i < lines.size() && i <= 8; ++i) {
                        const auto columns = split(lines[i], '\t');
                        if (columns.size() != 5 || !bt_address(columns[0]) || !display_record(columns[4], 128))
                            continue;
                        if (columns[1] == "true")
                            continue;
                        const std::string address(columns[0]);
                        options_row(found, columns[4].empty() ? address : std::string(columns[4]), "New",
                                    address + " · discovered. Open it to pair.",
                                    {option(section, "Pair", "Add this device.",
                                            SettingsActionKind::BluetoothPair, address)});
                    }
                    const auto scan_row = std::find_if(result.rows.begin(), result.rows.end(), [](const auto& item) {
                        return item.action.kind == SettingsActionKind::BluetoothScan;
                    });
                    if (scan_row != result.rows.end())
                        result.rows.insert(scan_row + 1, std::make_move_iterator(found.rows.begin()),
                                           std::make_move_iterator(found.rows.end()));
                }
            }
            return result;
        }
        break;
    case SettingsActionKind::BluetoothPair:
        if (section == SettingsSection::Bluetooth && bt_address(value)) {
            const auto changed = command(kBluetooth, {"pair", value}, cancel, 25000);
            if (ok(changed))
                return finish(SettingsOutcome::Verified, "Paired; connection is reported separately");
            return finish(SettingsOutcome::Failed, "Pairing was not confirmed");
        }
        break;
    case SettingsActionKind::BluetoothConnect:
        if (section == SettingsSection::Bluetooth && bt_address(value)) {
            const auto changed = command(kBluetooth, {"connect", value}, cancel, 20000);
            if (ok(changed))
                return finish(SettingsOutcome::Verified, "Connected");
            return finish(SettingsOutcome::Failed, "Connection was not confirmed");
        }
        break;
    case SettingsActionKind::BluetoothDisconnect:
        if (section == SettingsSection::Bluetooth && bt_address(value)) {
            const auto changed = command(kBluetooth, {"disconnect", value}, cancel, 15000);
            if (ok(changed))
                return finish(SettingsOutcome::Verified, "Disconnected. The device stays paired.");
            return finish(SettingsOutcome::Failed, "Disconnect was not confirmed");
        }
        break;
    case SettingsActionKind::BluetoothForget:
        if (section == SettingsSection::Bluetooth && bt_address(value)) {
            if (!action.confirmed)
                break;
            const auto changed = command(kBluetooth, {"forget", value}, cancel, 15000);
            if (!ok(changed))
                return finish(SettingsOutcome::Failed, "Paired device was not removed");
            const auto paired = command(kBluetooth, {"paired"}, cancel, 5000, kListCap);
            const auto lines = split(no_final_newline(paired.output), '\n');
            if (!ok(paired) || lines.empty() || lines[0] != "address\tconnected\tname")
                return finish(SettingsOutcome::Failed, "Paired device removal was not verified");
            for (size_t i = 1; i < lines.size(); ++i) {
                const auto columns = split(lines[i], '\t');
                if (!columns.empty() && columns[0] == value)
                    return finish(SettingsOutcome::Failed, "Paired device removal was not verified");
            }
            return finish(SettingsOutcome::Verified, "Paired device removed");
        }
        break;
    case SettingsActionKind::WifiSetCountry:
        if (section == SettingsSection::WifiNetworks) {
            if (!country_code(value))
                return finish(SettingsOutcome::Failed, "Country was not accepted. Use two letters, or 00.");
            const auto saved = country(cancel);
            if (saved.empty())
                return finish(SettingsOutcome::Failed, "Saved country is unreadable");
            if (saved == value)
                return finish(SettingsOutcome::Verified, "Saved country unchanged");
            const auto changed = command(kWifi, {"country", value}, cancel, 3500);
            if (country(cancel) == value) {
                if (ok(changed))
                    return finish(SettingsOutcome::Verified, "Saved country verified");
                return finish(SettingsOutcome::Partial, "Country is saved; radio apply was not confirmed");
            }
            return finish(SettingsOutcome::Failed, "Saved country was not verified");
        }
        break;
    case SettingsActionKind::AudioSetSink:
        if (section == SettingsSection::Audio && sink_id(value)) {
            const auto saved = one_line(command(kAudio, {"get"}, cancel));
            if (!sink_id(saved))
                return finish(SettingsOutcome::Failed, "Current sink preference is unreadable");
            if (saved == value)
                return finish(SettingsOutcome::Verified, "Saved audio preference unchanged");
            const auto changed = command(kAudio, {"set", value}, cancel, 3500);
            if (one_line(command(kAudio, {"get"}, cancel)) == value) {
                if (ok(changed))
                    return finish(SettingsOutcome::Verified, "Preference saved; current output is reported separately");
                return finish(SettingsOutcome::Partial, "Preference is saved; command completion was not confirmed");
            }
            return finish(SettingsOutcome::Failed, "Saved audio preference was not verified");
        }
        break;
    case SettingsActionKind::ProxySetEnabled:
    case SettingsActionKind::ProxyProtocol:
    case SettingsActionKind::ProxySetHost:
    case SettingsActionKind::ProxySetPort:
        if (section == SettingsSection::Proxy) {
            const auto current = command("zlyme-proxy", {"get"}, cancel, kReadMs, 512);
            auto enabled = field(current, "enabled=");
            auto protocol = field(current, "protocol=");
            auto host = field(current, "host=");
            auto port = field(current, "port=");
            if (enabled != "0" && enabled != "1")
                return finish(SettingsOutcome::Failed, "Current proxy state is unreadable");
            if (action.kind == SettingsActionKind::ProxySetEnabled) {
                if (value != "0" && value != "1")
                    return finish(SettingsOutcome::Failed, "Proxy state was not accepted");
                enabled = value;
            } else if (action.kind == SettingsActionKind::ProxyProtocol) {
                if (value != "http" && value != "socks5")
                    return finish(SettingsOutcome::Failed, "Proxy protocol was not accepted");
                protocol = value;
            } else if (action.kind == SettingsActionKind::ProxySetHost) {
                if (!display_record(value, 253))
                    return finish(SettingsOutcome::Failed, "Proxy host was not accepted");
                host = value;
            } else if (action.kind == SettingsActionKind::ProxySetPort) {
                if (value.empty() || value.size() > 5 ||
                    !std::all_of(value.begin(), value.end(), [](unsigned char ch) { return ch >= '0' && ch <= '9'; }))
                    return finish(SettingsOutcome::Failed, "Proxy port was not accepted");
                port = value;
            }
            if (protocol != "http" && protocol != "socks5")
                protocol = "http";
            const auto changed = command("zlyme-proxy", {"set", enabled, protocol, host, port}, cancel);
            const auto after = command("zlyme-proxy", {"get"}, cancel, kReadMs, 512);
            if (ok(changed) && field(after, "enabled=") == enabled && field(after, "protocol=") == protocol &&
                field(after, "host=") == host && field(after, "port=") == port)
                return finish(SettingsOutcome::Verified, "Proxy configuration verified");
            return finish(SettingsOutcome::Failed, "Proxy configuration was not verified");
        }
        break;
    case SettingsActionKind::ProxyTest:
        if (section == SettingsSection::Proxy) {
            const auto tested = command("zlyme-proxy", {"test"}, cancel, 25000, 256);
            if (ok(tested))
                return finish(SettingsOutcome::Verified, "Proxy test succeeded");
            return finish(SettingsOutcome::Failed, "Proxy test failed");
        }
        break;
    case SettingsActionKind::SshSet:
        if (section == SettingsSection::Network) {
            if (action.secret.empty() || action.secret.size() > 256)
                return finish(SettingsOutcome::Failed, "SSH password was not accepted");
            std::string secret = action.secret;
            secret.push_back('\n');
            const auto changed = command("zlyme-ssh-auth", {"set"}, cancel, 3500, 128, &secret);
            secret.assign(secret.size(), '\0');
            const auto status = command("zlyme-ssh-auth", {"status"}, cancel);
            if (ok(changed) && ok(status) && status.output.find("set") == 0)
                return finish(SettingsOutcome::Verified, "SSH password is set");
            return finish(SettingsOutcome::Failed, "SSH password was not verified");
        }
        break;
    case SettingsActionKind::SshClear:
        if (section == SettingsSection::Network) {
            if (!action.confirmed)
                return ask("Anyone on the network can log in without a password while SSH is on.", "Clear");
            const auto changed = command("zlyme-ssh-auth", {"clear"}, cancel, 3500);
            const auto status = command("zlyme-ssh-auth", {"status"}, cancel);
            if (ok(changed) && ok(status) && status.output.find("empty") == 0)
                return finish(SettingsOutcome::Verified, "SSH password is empty");
            return finish(SettingsOutcome::Failed, "SSH password clear was not verified");
        }
        break;
    case SettingsActionKind::SambaSet:
        if (section == SettingsSection::Network) {
            if (action.secret.empty() || action.secret.size() > 256)
                return finish(SettingsOutcome::Failed, "Samba password was not accepted");
            std::string secret = action.secret;
            secret.push_back('\n');
            const auto changed = command("zlyme-samba-auth", {"set"}, cancel, 8000, 128, &secret);
            secret.assign(secret.size(), '\0');
            const auto status = command("zlyme-samba-auth", {"status"}, cancel);
            const bool default_password = action.secret == "zlyme";
            if (ok(changed) && ok(status) &&
                ((default_password && status.output.find("default") == 0) ||
                 (!default_password && status.output.find("set") == 0)))
                return finish(SettingsOutcome::Verified, "Samba password is set");
            return finish(SettingsOutcome::Failed, "Samba password was not verified");
        }
        break;
    case SettingsActionKind::SystemSetFlag:
        if (section == SettingsSection::System || section == SettingsSection::Advanced ||
            section == SettingsSection::Display) {
            const auto eq = value.find('=');
            if (eq == std::string::npos)
                return finish(SettingsOutcome::Failed, "System setting was not accepted");
            const auto name = value.substr(0, eq);
            const auto next = value.substr(eq + 1);
            if (section == SettingsSection::Advanced && name != "logs" && name != "gpu" &&
                name != "undervolt" && name != "otg" && name != "sd2" && name != "zram" && name != "hdmi")
                return finish(SettingsOutcome::Failed, "System setting was not accepted");
            if ((section == SettingsSection::System && name != "led") ||
                (section == SettingsSection::Display && name != "refresh" && name != "display_mode"))
                return finish(SettingsOutcome::Failed, "System setting was not accepted");
            if (name != "hdmi" && name != "led" && name != "zram" && name != "logs" && name != "gpu" &&
                name != "undervolt" && name != "otg" && name != "sd2" && name != "refresh" &&
                name != "display_mode")
                return finish(SettingsOutcome::Failed, "System setting was not accepted");
            if ((name == "gpu" && next != "libmali" && next != "panfrost") ||
                (name == "undervolt" && next != "off" && next != "l1" && next != "l2" && next != "l3") ||
                ((name == "otg" || name == "sd2" || name == "hdmi" || name == "zram" || name == "logs") &&
                 next != "on" && next != "off") ||
                (name == "refresh" && next != "60" && next != "50" && next != "40"))
                return finish(SettingsOutcome::Failed, "System setting was not accepted");
            if (name == "display_mode") {
                const auto modes = command(kCtl, {"hdmi-modes"}, cancel, kReadMs, kListCap);
                bool listed = false;
                if (ok(modes) && !next.empty() && next.find_first_of(" \t\r/") == next.npos) {
                    for (const auto line : split(no_final_newline(modes.output), '\n')) {
                        if (line == next)
                            listed = true;
                    }
                }
                if (!listed)
                    return finish(SettingsOutcome::Failed, "System setting was not accepted");
            }
            const auto current = one_line(command(kCtl, {"get", name}, cancel));
            if (current.empty() && name != "display_mode")
                return finish(SettingsOutcome::Failed, "Current system setting is unreadable");
            if (name == "display_mode") {
                const auto got = command(kCtl, {"get", "display_mode"}, cancel);
                if (!ok(got))
                    return finish(SettingsOutcome::Failed, "Current system setting is unreadable");
            }
            // GPU is consumed by S15gpudriver on the next boot. HDMI, undervolt,
            // OTG and SD2 need FDTOVERLAYS prepared now. Ordinary reboot does
            // not call apply-overlays; only OTA and reset do. GPU does not.
            // Apply runs only after a verified save, or as an explicit retry of
            // an already saved overlay flag. A failed write or readback does
            // not prepare overlays or apply another runtime command.
            auto apply_saved = [&]() {
                CommandResult applied;
                applied.started = true;
                applied.finished = true;
                applied.status = 0;
                if (name == "led")
                    applied = command(kCtl, {"apply-led"}, cancel, 3500);
                else if (name == "zram")
                    applied = command(kCtl, {"apply-zram"}, cancel, 3500);
                else if (name == "refresh")
                    applied = command(kCtl, {"apply-refresh"}, cancel, 3500);
                else if (name == "display_mode")
                    applied = command(kCtl, {"apply-hdmi-mode"}, cancel, 3500);
                else if (name == "logs")
                    applied = boot_apply("apply-logs", cancel);
                else if (overlay_flag(name))
                    applied = boot_apply("apply-overlays", cancel);
                return applied;
            };
            if (current == next) {
                if (!overlay_flag(name))
                    return finish(SettingsOutcome::Verified, "System setting unchanged");
                const auto applied = apply_saved();
                if (ok(applied))
                    return finish(SettingsOutcome::Verified, "Saved. Restart to apply.");
                return finish(SettingsOutcome::Partial, "Saved. Overlay preparation was not verified.");
            }
            const auto changed = command(kCtl, {"set", name, next}, cancel);
            if (!ok(changed) || one_line(command(kCtl, {"get", name}, cancel)) != next)
                return finish(SettingsOutcome::Failed, "System setting was not verified");
            const auto applied = apply_saved();
            if (ok(applied) && reboot_flag(name))
                return finish(SettingsOutcome::Verified, "Saved. Restart to apply.");
            if (ok(applied))
                return finish(SettingsOutcome::Verified, "System setting verified");
            if (overlay_flag(name))
                return finish(SettingsOutcome::Partial, "Saved. Overlay preparation was not verified.");
            return finish(SettingsOutcome::Partial, "System setting was saved; runtime apply was not verified");
        }
        break;
    case SettingsActionKind::ConfigBackup:
        if (section == SettingsSection::System) {
            if (!action.confirmed)
                return ask("Save current settings, including passwords? This replaces any previous native backup.", "Backup");
            const auto backed = command(kBackup, {"backup"}, cancel, backup_timeout_ms(), 2048);
            if (!backed.started)
                return finish(SettingsOutcome::Failed, "Configuration backup helper is unavailable");
            if (cancelled(cancel) || backed.killed || backed.status == 124)
                return finish(SettingsOutcome::Failed, "Configuration backup timed out");
            if (!ok(backed) && field(command(kBackup, {"status"}, cancel, kReadMs, 1024), "partial=") == "yes")
                return finish(SettingsOutcome::Failed, "A restore was interrupted. Choose Restore backup to finish it.");
            if (!ok(backed) || field(backed, "backup=") != "staged")
                return finish(SettingsOutcome::Failed, "Configuration backup was not written");
            const auto status = command(kBackup, {"status"}, cancel, kReadMs, 1024);
            if (ok(status) && field(status, "backup=") == "present")
                return finish(SettingsOutcome::Verified,
                              "Configuration backup verified. Archive includes credentials. Not a full-card or ROM backup.");
            return finish(SettingsOutcome::Failed, "Configuration backup was not verified");
        }
        break;
    case SettingsActionKind::UpdateSetChannel:
        if (section == SettingsSection::Update && (value == "releases" || value == "prereleases")) {
            const auto saved = command(kCtl, {"set", "update_channel", value}, cancel);
            if (ok(saved) && one_line(command(kCtl, {"get", "update_channel"}, cancel)) == value)
                return finish(SettingsOutcome::Verified, "Channel saved. Check again.");
            return finish(SettingsOutcome::Failed, "Update channel was not verified");
        }
        break;
    case SettingsActionKind::UpdateCheck:
        if (section == SettingsSection::Update) {
            const auto channel = one_line(command(kCtl, {"get", "update_channel"}, cancel));
            if (channel != "releases" && channel != "prereleases")
                return finish(SettingsOutcome::Failed, "Update channel unavailable");
            const auto preview = command("zlyme-release-preview", {"--native-check", "--channel", channel},
                                         cancel, 120000, kReleaseCap);
            // The check binds one selection. The page then reads that selection,
            // so the shown release is the one Download would use.
            auto result = read_settings(section, cancel);
            if (cancelled(cancel))
                return result;
            ReleaseView checked, bound;
            const bool valid = parse_release(preview, channel, true, &checked) &&
                               one_line(command(kCtl, {"get", "update_channel"}, cancel)) == channel;
            if (!valid) {
                const auto error = field(preview, "ERROR=");
                result.outcome = SettingsOutcome::Failed;
                result.message = !error.empty() && display_record(error, 128) ? error :
                                 "Release check failed or returned invalid metadata";
                return result;
            }
            if (!parse_release(command("zlyme-release-preview", {"--native-selection"}, cancel, kReadMs, kReleaseCap),
                               channel, false, &bound) ||
                bound.name != checked.name || bound.kind != checked.kind || bound.bytes != checked.bytes) {
                result.outcome = SettingsOutcome::Failed;
                result.message = "The checked release was not kept. Check again.";
                return result;
            }
            result.outcome = SettingsOutcome::Verified;
            result.message = "Release checked. Open Notes to read them.";
            return result;
        }
        break;
    case SettingsActionKind::UpdateCancel:
        if (section == SettingsSection::Update) {
            const auto status = command("zlyme-update", {"status"}, cancel, kReadMs, 2048);
            if (!ok(status) || field(status, "queued=") != "yes")
                return finish(SettingsOutcome::Failed, "Queued update status is unavailable or changed");
            if (field(status, "pending/zlyme=") == "yes (reboot to commit)")
                return finish(SettingsOutcome::Failed, "A staged pending root cannot be cancelled here");
            const auto cancelled_update = command("zlyme-update", {"cancel"}, cancel, 2500, 512);
            if (!ok(cancelled_update))
                return finish(SettingsOutcome::Failed, "Queued update was not cancelled");
            const auto after = command("zlyme-update", {"status"}, cancel, kReadMs, 2048);
            if (field(after, "pending/zlyme=") == "yes (reboot to commit)")
                return finish(SettingsOutcome::Failed, "Cancel left a staged pending root");
            if (!ok(after) || field(after, "queued=") != "no")
                return finish(SettingsOutcome::Failed, "Cancellation was not verified");
            return finish(SettingsOutcome::Verified, "Queued update cancelled");
        }
        break;
    case SettingsActionKind::GamesSetFlag:
        if (section == SettingsSection::Games || section == SettingsSection::System ||
            section == SettingsSection::Display) {
            const auto eq = value.find('=');
            if (eq == std::string::npos)
                return finish(SettingsOutcome::Failed, "Game setting was not saved");
            const std::string key = value.substr(0, eq);
            const std::string next = value.substr(eq + 1);
            if ((section == SettingsSection::Display && key != "screen_timeout") ||
                (section == SettingsSection::System && key != "clock" && key != "clock_24h" &&
                 key != "haptics" && key != "suspend_timeout" && key != "keep_awake_usb") ||
                (section == SettingsSection::Games && key != "show_empty" && key != "notify_state" &&
                 key != "notify_shot" && key != "notifyDuration"))
                return finish(SettingsOutcome::Failed, "Game setting was not saved");
            if (key == "notifyDuration") {
                if (next != "0" && next != "3" && next != "4")
                    return finish(SettingsOutcome::Failed, "Game notification duration was not saved");
                if (!write_ra_key("notifyDuration", next))
                    return finish(SettingsOutcome::Failed, "Game notification duration was not written");
                if (read_ra_policy().notify_duration != std::atoi(next.c_str()))
                    return finish(SettingsOutcome::Failed, "Game notification duration was not verified");
                return finish(SettingsOutcome::Verified, "Game notification duration saved");
            }
            if (key == "notify_state") {
                if (!write_ra_key("notifyManualSave", next) || !write_ra_key("notifyLoad", next))
                    return finish(SettingsOutcome::Failed, "Save state notification was not written");
                return finish(SettingsOutcome::Verified, "Save state notification saved");
            }
            if (key == "notify_shot") {
                if (!write_ra_key("notifyScreenshot", next))
                    return finish(SettingsOutcome::Failed, "Screenshot notification was not written");
                return finish(SettingsOutcome::Verified, "Screenshot notification saved");
            }
            if (!update_shell_pref(key, next, shell_prefs_path()))
                return finish(SettingsOutcome::Failed, "Game setting was not saved");
            return finish(SettingsOutcome::Verified, "Game setting saved");
        }
        break;
    case SettingsActionKind::RaSetFlag:
        if (section == SettingsSection::RetroAchievements) {
            const auto eq = value.find('=');
            if (eq == std::string::npos || !write_ra_key(value.substr(0, eq), value.substr(eq + 1)))
                return finish(SettingsOutcome::Failed, "Achievement setting was not saved");
            return finish(SettingsOutcome::Verified, "Achievement setting saved");
        }
        break;
    case SettingsActionKind::RaSetUser:
        if (section == SettingsSection::RetroAchievements && display_record(value, 64) &&
            write_ra_key("raUsername", value))
            return finish(SettingsOutcome::Verified, "User name saved. This is not authentication.");
        return finish(SettingsOutcome::Failed, "User name was not saved");
    case SettingsActionKind::RaSetPassword:
        if (section == SettingsSection::RetroAchievements && write_ra_key("raPassword", action.secret))
            return finish(SettingsOutcome::Verified, "Password saved. This is not authentication.");
        return finish(SettingsOutcome::Failed, "Password was not saved");
    case SettingsActionKind::RaAuthenticate:
        if (section == SettingsSection::RetroAchievements) {
            const auto ran = command("zlyme-ra-account", {"authenticate"}, cancel, 75000, 512, nullptr, true);
            if (ok(ran) && field(ran, "OK=") == "1" && field(ran, "AUTH=") == "ok")
                return finish(SettingsOutcome::Verified, "Account authenticated");
            if (cancelled(cancel) || ran.killed)
                return finish(SettingsOutcome::Cancelled, "Authentication cancelled");
            if (!ok(ran) || field(ran, "OK=") != "1" || field(ran, "AUTH=") != "ok") {
                const auto error = field(ran, "ERROR=");
                return finish(SettingsOutcome::Failed,
                              !error.empty() && display_record(error, 128) ? error.c_str() :
                              "Authentication was not verified");
            }
            return finish(SettingsOutcome::Verified, "Account authenticated");
        }
        break;
    case SettingsActionKind::RaSync:
        if (section == SettingsSection::RetroAchievements) {
            if (!action.confirmed)
                return ask("Older unlocks saved offline are sent to your account.", "Sync");
            const auto ran = command("zlyme-ra-account", {"sync"}, cancel, 300000, 512, nullptr, true);
            if (field(ran, "OK=") == "1" &&
                (field(ran, "SKIPPED=").empty() || field(ran, "SKIPPED=") == "0"))
                return finish(SettingsOutcome::Verified, "Offline unlocks synced");
            if (cancelled(cancel) || ran.killed)
                return finish(SettingsOutcome::Cancelled, "Sync cancelled. Confirmed unlocks are kept.");
            const auto error = field(ran, "ERROR=");
            return finish(SettingsOutcome::Failed,
                          !error.empty() && display_record(error, 128) ? error.c_str() :
                          "Offline sync was not verified");
        }
        break;
    case SettingsActionKind::GameCleanup:
        if (section == SettingsSection::Games) {
            static const char* const allowed[] = {"junk",         "orphan-saves", "orphan-media",
                                                  "orphan-prefs", "recents",      "ra-cores",
                                                  "ra-cfg",       "standalones",  "ra-rom-cfg"};
            bool known = false;
            for (const char* name : allowed) {
                if (value == name)
                    known = true;
            }
            if (!known)
                return finish(SettingsOutcome::Failed, "Cleanup action is not valid");
            const bool apply = action.confirmed;
            CommandResult ran;
            if (apply)
                ran = command("zlyme-game-cleanup", {value}, cancel, kCleanupMs, 2048);
            else
                ran = command("zlyme-game-cleanup", {value, "--dry-run"}, cancel, kCleanupMs, 2048);
            if (!ok(ran)) {
                if (apply && value == "recents")
                    reload_recents_cache();
                if (apply && value == "orphan-prefs")
                    reload_prefs_cache();
                return finish(SettingsOutcome::Failed, apply ? "Cleanup failed" : "Scan failed");
            }
            int count = -1;
            std::istringstream in(ran.output);
            std::string line;
            while (std::getline(in, line)) {
                if (line.compare(0, 6, "COUNT=") == 0) {
                    count = std::atoi(line.c_str() + 6);
                    break;
                }
            }
            if (count < 0)
                return finish(SettingsOutcome::Failed, apply ? "Cleanup failed" : "Scan failed");
            if (apply && value == "recents") {
                if (!discard_launch_receipt())
                    return finish(SettingsOutcome::Failed, "Cleanup failed");
                reload_recents_cache();
            }
            if (apply && value == "orphan-prefs")
                reload_prefs_cache();
            if (!apply) {
                if (count == 0) {
                    if (value == "junk")
                        return finish(SettingsOutcome::Verified, "No junk files");
                    if (value == "orphan-saves")
                        return finish(SettingsOutcome::Verified, "No orphan saves");
                    if (value == "orphan-media")
                        return finish(SettingsOutcome::Verified, "No orphan boxart");
                    if (value == "orphan-prefs")
                        return finish(SettingsOutcome::Verified, "No orphan preferences");
                    if (value == "recents")
                        return finish(SettingsOutcome::Verified, "Recents already empty");
                    if (value == "ra-cores")
                        return finish(SettingsOutcome::Verified, "No core options");
                    if (value == "ra-cfg")
                        return finish(SettingsOutcome::Verified, "No RetroArch configuration");
                    if (value == "standalones")
                        return finish(SettingsOutcome::Verified, "No standalone settings");
                    return finish(SettingsOutcome::Verified, "No orphan RA configs");
                }
                const bool reset = value == "ra-cores" || value == "ra-cfg" || value == "standalones";
                const std::string many = std::to_string(count) + (count == 1 ? " file is" : " files are");
                return value == "recents" ? ask("The list is emptied. The games stay.", "Clear") :
                       value == "orphan-prefs" ? ask("The saved options of " + std::to_string(count) +
                                                     (count == 1 ? " game" : " games") + " are deleted.", "Delete") :
                                                 ask(many + " deleted.", reset ? "Reset" : "Delete");
            }
            return finish(SettingsOutcome::Verified, "Done");
        }
        break;
    case SettingsActionKind::GameResetPortmaster:
        if (section == SettingsSection::Games) {
            if (!action.confirmed)
                return ask("PortMaster and its settings are deleted. Installed ports stay.", "Reset");
            const auto ran = command("zlyme-reset", {"portmaster"}, cancel, kCleanupMs, 2048);
            if (!ok(ran))
                return finish(SettingsOutcome::Failed, "Reset failed");
            return finish(SettingsOutcome::Verified, "PortMaster reset");
        }
        break;
    case SettingsActionKind::UpdateDownload:
        if (section == SettingsSection::Update && (value == "releases" || value == "prereleases")) {
            if (development_restricted())
                return finish(SettingsOutcome::Failed, "Development image cannot queue an online update");
            if (!action.confirmed)
                return ask("It is checked, then installed on the next restart.", "Download");
            const auto channel = one_line(command(kCtl, {"get", "update_channel"}, cancel));
            if (channel != value)
                return finish(SettingsOutcome::Failed, "Release channel changed. Check again.");
            const auto downloaded = command("zlyme-release-preview", {"--native-download", "--channel", channel},
                                            cancel, 3600000, 2048, nullptr, true);
            // Queue publication is the commit. A later cancel reports that state.
            if (field(downloaded, "QUEUED=") == "yes" && field(downloaded, "OK=") == "1") {
                const auto status = command("zlyme-update", {"status"}, nullptr, kReadMs, 2048);
                if (!ok(status) || field(status, "queued=") != "yes")
                    return finish(SettingsOutcome::Failed, "Queued update status was not verified");
                return finish(SettingsOutcome::Verified, "Update queued. Reboot now or later.");
            }
            if (cancelled(cancel) || downloaded.killed) {
                const auto status = command("zlyme-update", {"status"}, nullptr, kReadMs, 2048);
                if (ok(status) && field(status, "queued=") == "yes")
                    return finish(SettingsOutcome::Verified, "Update queued. Reboot now or later.");
                return finish(SettingsOutcome::Cancelled, "Download cancelled. Partial file kept for resume.");
            }
            if (!ok(downloaded) || field(downloaded, "OK=") != "1" || field(downloaded, "QUEUED=") != "yes") {
                const auto error = field(downloaded, "ERROR=");
                return finish(SettingsOutcome::Failed,
                              !error.empty() && display_record(error, 128) ? error.c_str() :
                              "Update download or queue was not verified");
            }
            const auto status = command("zlyme-update", {"status"}, cancel, kReadMs, 2048);
            if (!ok(status) || field(status, "queued=") != "yes")
                return finish(SettingsOutcome::Failed, "Queued update status was not verified");
            return finish(SettingsOutcome::Verified, "Update queued. Reboot now or later.");
        }
        break;
    case SettingsActionKind::UpdateLater:
        if (section == SettingsSection::Update)
            return finish(SettingsOutcome::Verified, "Queued update kept. Reboot when ready.");
        break;
    case SettingsActionKind::GamesReset:
        if (section == SettingsSection::Games) {
            if (!action.confirmed)
                return ask("Empty systems and game notifications go back to their defaults.", "Reset");
            const ShellPrefsFile loaded = load_shell_prefs_file(shell_prefs_path());
            if (loaded.status == ShellPrefsStatus::Invalid || loaded.status == ShellPrefsStatus::Newer ||
                loaded.status == ShellPrefsStatus::Unreadable)
                return finish(SettingsOutcome::Failed, "Saved Games settings could not be read");
            ShellPrefs next = loaded.status == ShellPrefsStatus::Ready ? loaded.value : ShellPrefs{};
            next.show_empty = false;
            if (!save_shell_prefs(next, shell_prefs_path()) ||
                !write_ra_key("notifyManualSave", "1") || !write_ra_key("notifyLoad", "1") ||
                !write_ra_key("notifyScreenshot", "1") || !write_ra_key("notifyDuration", "1"))
                return finish(SettingsOutcome::Failed, "Games defaults were not saved");
            const ShellPrefsFile after = load_shell_prefs_file(shell_prefs_path());
            const RaPolicy policy = read_ra_policy();
            if (after.status != ShellPrefsStatus::Ready || after.value.show_empty || policy.unread ||
                !policy.notify_save || !policy.notify_load || !policy.notify_shot ||
                policy.notify_duration != 1)
                return finish(SettingsOutcome::Failed, "Games defaults were not verified");
            return finish(SettingsOutcome::Verified, "Games defaults saved");
        }
        break;
    case SettingsActionKind::SystemReset:
        if (section == SettingsSection::System) {
            if (!action.confirmed)
                return ask("Clock, haptics, sleep, USB and LED go back to their defaults.", "Reset");
            const ShellPrefsFile loaded = load_shell_prefs_file(shell_prefs_path());
            if (loaded.status == ShellPrefsStatus::Invalid || loaded.status == ShellPrefsStatus::Newer ||
                loaded.status == ShellPrefsStatus::Unreadable)
                return finish(SettingsOutcome::Failed, "Saved System settings could not be read");
            ShellPrefs next = loaded.status == ShellPrefsStatus::Ready ? loaded.value : ShellPrefs{};
            next.show_clock = true;
            next.clock_24h = true;
            next.haptics = true;
            next.suspend_timeout = kDefaultSuspendTimeout;
            next.keep_awake_usb = true;
            if (!save_shell_prefs(next, shell_prefs_path()))
                return finish(SettingsOutcome::Failed, "System defaults were not saved");
            const ShellPrefsFile after = load_shell_prefs_file(shell_prefs_path());
            if (after.status != ShellPrefsStatus::Ready || !after.value.show_clock || !after.value.clock_24h ||
                !after.value.haptics || after.value.screen_timeout != next.screen_timeout || after.value.suspend_timeout != kDefaultSuspendTimeout ||
                !after.value.keep_awake_usb)
                return finish(SettingsOutcome::Failed, "System defaults were not verified");
            const auto led = one_line(command(kCtl, {"get", "led"}, cancel));
            if (led != "battery" && led != "off" && led != "green" && led != "red")
                return finish(SettingsOutcome::Failed, "LED default was not reset");
            if (led != "battery") {
                const auto saved = command(kCtl, {"set", "led", "battery"}, cancel);
                if (!ok(saved) || one_line(command(kCtl, {"get", "led"}, cancel)) != "battery")
                    return finish(SettingsOutcome::Failed, "LED default was not verified");
            }
            const auto applied = command(kCtl, {"apply-led"}, cancel, 3500);
            if (!ok(applied))
                return finish(SettingsOutcome::Partial, "LED default is saved; apply was not confirmed");
            return finish(SettingsOutcome::Verified, "System defaults saved");
        }
        break;
    case SettingsActionKind::DisplayReset:
        if (section == SettingsSection::Display) {
            if (!action.confirmed)
                return ask("Display settings go back to their defaults.", "Reset");
            if (!update_shell_pref("screen_timeout", std::to_string(kDefaultScreenTimeout), shell_prefs_path()))
                return finish(SettingsOutcome::Failed, "Screen timeout was not reset");
            const ShellPrefsFile after = load_shell_prefs_file(shell_prefs_path());
            if (after.status != ShellPrefsStatus::Ready || after.value.screen_timeout != kDefaultScreenTimeout)
                return finish(SettingsOutcome::Failed, "Screen timeout was not verified");
            const auto saved = command(kCtl, {"set", "refresh", "60"}, cancel);
            if (!ok(saved) || one_line(command(kCtl, {"get", "refresh"}, cancel)) != "60")
                return finish(SettingsOutcome::Failed, "Panel refresh was not reset");
            const auto applied = command(kCtl, {"apply-refresh"}, cancel, 3500);
            if (!ok(applied))
                return finish(SettingsOutcome::Partial, "Panel refresh is saved; apply was not confirmed");
            return finish(SettingsOutcome::Verified, "Display defaults saved");
        }
        break;
    case SettingsActionKind::RaReset:
        if (section == SettingsSection::RetroAchievements) {
            if (!action.confirmed)
                return ask("The options go back to their defaults. The account stays.", "Reset");
            if (!write_ra_key("raEnable", "0") || !write_ra_key("raShowNotifications", "1") ||
                !write_ra_key("raChallengeIndicators", "1") ||
                !write_ra_key("raProgressNotificationDuration", "1"))
                return finish(SettingsOutcome::Failed, "RetroAchievements defaults were not saved");
            const RaPolicy policy = read_ra_policy();
            if (policy.unread || policy.enable || !policy.notify || !policy.challenge || !policy.progress)
                return finish(SettingsOutcome::Failed, "RetroAchievements defaults were not verified");
            return finish(SettingsOutcome::Verified, "RetroAchievements defaults saved");
        }
        break;
    case SettingsActionKind::UpdateReboot:
    case SettingsActionKind::PowerOff:
    case SettingsActionKind::Restart:
    case SettingsActionKind::Dismiss:
    case SettingsActionKind::SessionTask:
        return read_settings(section, cancel);
    case SettingsActionKind::ConfigRestore:
        if (section == SettingsSection::System) {
            if (!action.confirmed)
                return ask("The backup replaces the current settings and passwords. Zlyme restarts.", "Restore");
            const auto staged = command(kBackup, {"stage-restore"}, cancel, kRestoreCheckMs, 4096);
            if (!ok(staged) || field(staged, "restore=") != "staged")
                return finish(SettingsOutcome::Failed, "The backup could not be checked. Nothing was changed.");
            auto result = finish(SettingsOutcome::Verified, "Restoring");
            result.session_task = "restore";
            return result;
        }
        break;
    case SettingsActionKind::ResetSettings:
    case SettingsActionKind::FactoryReset:
        if (section == SettingsSection::Advanced) {
            const bool factory = action.kind == SettingsActionKind::FactoryReset;
            if (!action.confirmed)
                return ask(factory ? "All settings are reset and the bundled Tools and Emus restored. Games, saves and "
                                     "Wi-Fi stay. Zlyme restarts."
                                   : "All settings go back to their defaults. Games, saves and Wi-Fi stay.",
                           "Reset");
            auto result = finish(SettingsOutcome::Verified, "Resetting");
            result.session_task = factory ? "factory" : "reset";
            return result;
        }
        break;
    case SettingsActionKind::RecoveryArm:
    case SettingsActionKind::RecoveryDisarm:
    case SettingsActionKind::RecoveryStock:
        if (section == SettingsSection::Recovery && action.confirmed)
            return preloader_action(action.kind, cancel);
        break;
    case SettingsActionKind::SystemSetTimezone:
        if (section == SettingsSection::Timezone && zone_name(value) &&
            (value == "UTC" || value == "Etc/UTC" || zones().count(value) != 0) && zone_exists(value)) {
            const auto changed = command(kTimezone, {"apply", value}, cancel);
            if (ok(changed) && timezone() == value)
                return finish(SettingsOutcome::Verified, "Time zone verified");
            return finish(SettingsOutcome::Failed, "Time zone write was not verified");
        }
        break;
    }
    return finish(SettingsOutcome::Failed, "Action is not valid for this page");
}

}  // namespace zlyme
