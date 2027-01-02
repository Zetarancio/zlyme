#pragma once

#include <atomic>
#include <cstdint>
#include <string>

namespace zlyme {

struct CommandResult {
    bool started = false;
    bool finished = false;
    bool killed = false;
    bool truncated = false;
    bool io_error = false;
    bool kill_failed = false;
    bool wait_failed = false;
    int status = -1;
    std::string output;
};

// Run one argv vector. The timeout bounds this process. Output past
// max_bytes is truncated and is not a successful record. Read the
// pipe to EOF after the child exits so a full pipe cannot hide the
// exit. SDL_KillProcess does not reap descendants.
//
// zlyme-audio getSystemVolume reads the saved percent. seed_levels may
// run python3 as a waited command substitution and does not background
// wpctl. zlyme-brightness get reads one preference file. Killing the
// shell does not guarantee that a python3 still inside that
// substitution is reaped. This is not a process-tree bound.
CommandResult run_bounded(const char* const* args, int timeout_ms, int max_bytes,
                          std::atomic<bool>* cancel = nullptr, const std::string* stdin_bytes = nullptr,
                          bool graceful_cancel = false);

// For accepted boot-write operations only, on a worker that is joined on
// normal frontend exit. Wait for the owner's actual completion; do not
// cancel or kill an in-flight write at an observer deadline. with_errors adds
// the error text to the output, for a caller that shows why a write failed.
CommandResult run_to_completion(const char* const* args, int max_bytes, bool with_errors = false);

// The whole output is the integer, with one optional trailing newline.
// A truncated buffer, a nonzero exit, or a killed process is rejected.
bool parse_tool_number(const CommandResult& result, int max_value, int* value);

// Production tools are /usr/sbin/<name>. ZLYME_UI_TOOL_ROOT is the host
// test directory and is not a shell command.
std::string status_tool(const char* name);

// A saved enable flag is not a connection. Unknown means the reader
// failed. Unavailable means the adapter or supply is not there.
enum class LinkState { Unknown, Unavailable, Off, Disconnected, Connected };

struct StatusQuery {
    int volume = -1;
    int brightness = -1;
    bool volume_ok = false;
    bool brightness_ok = false;
    // Set only when this pass read volume and brightness. A rail refresh
    // leaves the last gauge result alone.
    bool gauges = false;
    std::uint64_t generation = 0;
    LinkState wifi = LinkState::Unknown;
    LinkState bluetooth = LinkState::Unknown;
    bool battery_known = false;
    int battery = -1;
    // -1 unknown, 0 not charging, 1 charging. Charging is a non-battery
    // supply online, or battery status Charging or Full.
    int charging = -1;
};

// One line, `key=connected|disconnected|off|unavailable|unknown`.
// Any other text is unknown.
LinkState parse_link_line(const std::string& text, const char* key);

// capacity and charging are independent. A bad capacity does not clear
// a valid charging line, and the reverse.
void parse_power_status(const std::string& text, bool* known, int* capacity, int* charging);

// HH:MM, 00-23 and 00-59. Used for the host clock fixture only.
bool clock_text_ok(const std::string& text);

class StatusWorker {
public:
    StatusWorker();
    ~StatusWorker();
    void request();
    bool take(StatusQuery* out);
    bool busy() const;
    void stop();
    // 0 means SDL_RegisterEvents failed. The shell must not wait forever.
    std::uint32_t event_type() const { return event_type_; }

private:
    struct Impl;
    Impl* impl_;
    std::uint32_t event_type_ = 0;
};

}  // namespace zlyme
