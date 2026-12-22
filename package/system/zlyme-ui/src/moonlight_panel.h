#pragma once

#include "shell_model.h"

#include <atomic>
#include <functional>
#include <memory>
#include <string>
#include <thread>
#include <vector>

namespace zlyme {

class MoonlightPanel {
public:
    ~MoonlightPanel();
    void enter();
    void leave();
    void stop();
    bool pump(const std::function<void()>& wake);
    bool input(Action action, const std::function<void()>& wake);
    bool active() const { return active_; }
    bool done() const { return !active_; }
    bool busy() const { return thread_.joinable(); }
    bool wants_fallback() const { return fallback_; }
    void clear_fallback() { fallback_ = false; }
    std::string selected_host() const { return selected_host_; }
    std::string markup() const;
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    struct Job {
        std::atomic<bool> done{false};
        bool ok = false;
        bool selecting = false;
        unsigned visit = 0;
        std::vector<std::string> lines;
        std::string message;
        std::string host;
    };
    bool active_ = false;
    bool fallback_ = false;
    bool ready_ = false;
    bool list_ok_ = false;
    bool selecting_ = false;
    unsigned visit_ = 0;
    int row_ = 0;
    std::vector<std::string> servers_;
    std::string selected_host_;
    std::string message_;
    std::shared_ptr<Job> job_;
    std::thread thread_;
};

}  // namespace zlyme
