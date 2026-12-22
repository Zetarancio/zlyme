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
    bool input(Action action);
    bool active() const { return active_; }
    bool done() const { return !active_; }
    bool busy() const { return thread_.joinable(); }
    bool wants_fallback() const { return fallback_; }
    void clear_fallback() { fallback_ = false; }
    std::string selected_host() const { return selected_host_; }
    std::string markup() const;

private:
    struct Job {
        std::atomic<bool> done{false};
        bool ok = false;
        std::vector<std::string> lines;
        std::string message;
    };
    bool active_ = false;
    bool fallback_ = false;
    bool ready_ = false;
    int row_ = 0;
    std::vector<std::string> servers_;
    std::string selected_host_;
    std::string message_;
    std::shared_ptr<Job> job_;
    std::thread thread_;
};

}  // namespace zlyme
