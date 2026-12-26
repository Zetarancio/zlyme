#pragma once

#include "shell_model.h"

#include <atomic>
#include <chrono>
#include <functional>
#include <memory>
#include <mutex>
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
    std::string artwork_path() const;
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    struct Track {
        std::string name;
        std::string path;
    };
    struct Job {
        std::atomic<bool> done{false};
        unsigned visit = 0;
        std::string state;
        std::string title;
        std::string artist;
        std::string file;
        int position = 0;
        int duration = 0;
        int index = 0;
        int count = 0;
        bool ok = false;
        std::string command_result;
        std::string artwork;
        std::vector<Track> tracks;
        std::vector<std::string> folders;
    };
    void send(const std::string& command);
    void start_helper();
    void stop_helper();
    void scan_current();
    std::string session_dir() const;
    bool active_ = false;
    bool wants_player_ = false;
    bool helper_ok_ = false;
    bool helper_starting_ = false;
    bool podcasts_ = false;
    unsigned visit_ = 0;
    unsigned seq_ = 0;
    int row_ = 0;
    int helper_pid_ = -1;
    std::string session_;
    mutable std::mutex cmd_mu_;
    std::vector<std::string> pending_cmds_;
    std::vector<Track> tracks_;
    std::vector<std::string> folders_;
    std::string root_;
    std::string current_;
    std::string message_;
    std::string state_ = "stopped";
    std::string title_;
    std::string artist_;
    std::string artwork_;
    int position_ = 0;
    int duration_ = 0;
    std::chrono::steady_clock::time_point status_at_{};
    std::shared_ptr<Job> job_;
    bool job_has_command_ = false;
    std::thread thread_;
};

}  // namespace zlyme
