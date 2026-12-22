#pragma once

#include "shell_model.h"

#include <atomic>
#include <functional>
#include <memory>
#include <string>
#include <thread>
#include <vector>

namespace zlyme {

class MusicPanel {
public:
    ~MusicPanel();
    void enter();
    void leave();
    void stop();
    bool pump(const std::function<void()>& wake);
    bool input(Action action, const std::function<void()>& wake);
    bool active() const { return active_; }
    bool done() const { return !active_; }
    bool busy() const { return thread_.joinable(); }
    bool wants_player() const { return wants_player_; }
    void clear_player() { wants_player_ = false; }
    std::string markup() const;
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    struct Job {
        std::atomic<bool> done{false};
        unsigned visit = 0;
        std::string state;
        std::string title;
        std::string artist;
        std::string file;
        int position = 0;
        int duration = 0;
        bool ok = false;
    };
    void send(const std::string& command);
    void start_helper();
    void stop_helper();
    bool active_ = false;
    bool wants_player_ = false;
    bool helper_ok_ = false;
    bool helper_starting_ = false;
    unsigned visit_ = 0;
    int row_ = 0;
    int playing_row_ = 0;
    int helper_pid_ = -1;
    std::vector<std::string> tracks_;
    std::string root_;
    std::string message_;
    std::string state_ = "stopped";
    std::string title_;
    std::string artist_;
    int position_ = 0;
    int duration_ = 0;
    std::shared_ptr<Job> job_;
    std::thread thread_;
};

}  // namespace zlyme
