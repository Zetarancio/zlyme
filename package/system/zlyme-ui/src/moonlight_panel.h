#pragma once

#include "shell_games.h"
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
    bool wants_stream() const { return wants_stream_; }
    void clear_stream() { wants_stream_ = false; }
    std::string stream_host() const { return selected_host_; }
    std::string stream_app() const { return selected_app_; }
    bool keyboard_active() const { return keyboard_.active(); }
    std::string keyboard_markup() const { return keyboard_.markup(); }
    std::string markup() const;
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    enum class Mode { Servers, Discover, Pair, Apps, Settings, ForgetAsk, Add, Forget, SaveSettings };
    struct Job {
        std::atomic<bool> done{false};
        bool ok = false;
        Mode mode = Mode::Servers;
        unsigned visit = 0;
        std::vector<std::string> lines;
        std::string message;
        std::string host;
        std::string pin;
        int width = 640;
        int height = 480;
        int fps = 60;
        int bitrate = 15000;
    };
    void start_job(Mode mode, const std::string& host, const std::function<void()>& wake);
    bool active_ = false;
    bool fallback_ = false;
    bool wants_stream_ = false;
    bool ready_ = false;
    bool list_ok_ = false;
    bool busy_job_ = false;
    Mode mode_ = Mode::Servers;
    unsigned visit_ = 0;
    int row_ = 0;
    std::vector<std::string> servers_;
    std::vector<std::string> apps_;
    std::string selected_host_;
    std::string selected_app_;
    std::string pin_;
    std::string message_;
    int width_ = 640;
    int height_ = 480;
    int fps_ = 60;
    int bitrate_ = 15000;
    TextKeyboard keyboard_;
    std::shared_ptr<Job> job_;
    std::thread thread_;
};

}  // namespace zlyme
