#pragma once

#include <cstdint>

namespace zlyme {

struct StatusQuery {
    int volume = -1;
    int brightness = -1;
    bool volume_ok = false;
    bool brightness_ok = false;
};

// One worker for OS reads. It is not a frame thread and not a daemon.
class StatusWorker {
public:
    StatusWorker();
    ~StatusWorker();
    void request();
    bool take(StatusQuery* out);
    void stop();
    std::uint32_t event_type() const { return event_type_; }

private:
    struct Impl;
    Impl* impl_;
    std::uint32_t event_type_ = 0;
};

}  // namespace zlyme
