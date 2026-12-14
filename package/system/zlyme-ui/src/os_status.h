#pragma once

#include <atomic>
#include <cstdint>
#include <string>

namespace zlyme {

struct CommandResult {
    bool started = false;
    bool finished = false;
    bool killed = false;
    int status = -1;
    std::string output;
};

// Run one argv vector. The timeout is the bound on this process.
// SDL_KillProcess does not reap descendants. These calls use the
// executable itself, not a shell, so there is no shell child tree.
CommandResult run_bounded(const char* const* args, int timeout_ms, int max_bytes,
                          std::atomic<bool>* cancel = nullptr);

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
