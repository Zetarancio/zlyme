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
                          std::atomic<bool>* cancel = nullptr);

// The whole output is the integer, with one optional trailing newline.
// A truncated buffer, a nonzero exit, or a killed process is rejected.
bool parse_tool_number(const CommandResult& result, int max_value, int* value);

// Production tools are /usr/sbin/<name>. ZLYME_UI_TOOL_ROOT is the host
// test directory and is not a shell command.
std::string status_tool(const char* name);

struct StatusQuery {
    int volume = -1;
    int brightness = -1;
    bool volume_ok = false;
    bool brightness_ok = false;
    std::uint64_t generation = 0;
};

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
