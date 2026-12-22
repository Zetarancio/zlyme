#pragma once

#include "shell_model.h"

#include <atomic>
#include <functional>
#include <memory>
#include <string>
#include <thread>

namespace zlyme {

// Native ZcrapeGoat status. The engine and queue stay in the existing binary.
// This page does not start the SDL2 scraper and does not claim a download.
class ScrapePanel {
public:
    ~ScrapePanel();
    void enter();
    void leave();
    void stop();
    bool pump(const std::function<void()>& wake);
    bool input(Action action, const std::function<void()>& wake);
    bool active() const { return active_; }
    bool busy() const { return thread_.joinable(); }
    bool done() const { return !active_; }
    std::string markup() const;
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    struct Job {
        std::atomic<bool> done{false};
        bool ok = false;
        bool running = false;
        unsigned visit = 0;
        int total = 0;
        int finished = 0;
        int failed = 0;
        int pending = 0;
        std::string message;
    };
    void start(const std::function<void()>& wake, bool stop_queue);
    bool active_ = false;
    bool pending_stop_ = false;
    bool pending_refresh_ = false;
    unsigned visit_ = 0;
    bool ready_ = false;
    bool running_ = false;
    int total_ = 0;
    int finished_ = 0;
    int failed_ = 0;
    int pending_ = 0;
    std::string message_;
    std::atomic<bool> cancel_{false};
    std::shared_ptr<Job> job_;
    std::thread thread_;
};

}  // namespace zlyme
