#pragma once

#include "shell_model.h"

#include <atomic>
#include <functional>
#include <memory>
#include <string>
#include <chrono>
#include <thread>
#include <vector>

namespace zlyme {

// True while a queue daemon holds its lock, with or without this page.
bool scrape_queue_running();

// Native ZcrapeGoat workflow. The engine stays in the existing binary.
// Standalone SDL2 remains a guarded fallback until native scrape is accepted.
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
    bool wants_fallback() const { return fallback_; }
    void clear_fallback() { fallback_ = false; }
    std::string markup() const;
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    enum class Step { Root, Libraries, Consoles, Mode, ReplaceAsk, Review, Progress, StopAsk };
    enum class JobKind { Status, Libraries, Consoles, Prepare, Start, Stop, Items, Restore, Settings };
    struct Job {
        std::atomic<bool> done{false};
        unsigned visit = 0;
        JobKind kind = JobKind::Status;
        bool ok = false;
        bool settled = false;
        bool action_ok = false;
        bool running = false;
        bool requested = false;
        int total = 0;
        int finished = 0;
        int failed = 0;
        int pending = 0;
        int skipped = 0;
        std::string state;
        std::string identity;
        std::string library;
        std::string console;
        std::string mode;
        std::string volume;
        bool force = false;
        int prepared_total = 0;
        std::string owner;
        std::string message;
        std::vector<std::string> lines;
    };
    void start(const std::function<void()>& wake, JobKind kind);
    bool active_ = false;
    bool fallback_ = false;
    bool pending_stop_ = false;
    bool pending_refresh_ = false;
    unsigned visit_ = 0;
    Step step_ = Step::Root;
    int row_ = 0;
    bool ready_ = false;
    bool settled_ = false;
    bool running_ = false;
    bool stop_requested_ = false;
    int total_ = 0;
    int finished_ = 0;
    int failed_ = 0;
    int pending_ = 0;
    int skipped_ = 0;
    int prepared_total_ = 0;
    int window_ = 0;
    std::string identity_;
    std::string state_;
    std::string owner_;
    std::string library_;
    std::string console_;
    std::string mode_ = "artwork";
    std::string volume_;
    std::string prepared_library_;
    std::string prepared_console_;
    std::string prepared_mode_;
    std::string prepared_volume_;
    std::string reviewed_identity_;
    bool force_ = false;
    bool prepared_force_ = false;
    bool replace_ = false;
    std::string message_;
    std::vector<std::string> choices_;
    std::atomic<bool> cancel_{false};
    std::shared_ptr<Job> job_;
    std::thread thread_;
    JobKind pending_kind_ = JobKind::Status;
    std::chrono::steady_clock::time_point progress_at_{};
};

}  // namespace zlyme
