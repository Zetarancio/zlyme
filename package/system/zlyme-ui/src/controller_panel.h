#pragma once

#include "joystick-cal/cal_logic.h"
#include "shell_model.h"

#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace zlyme {

enum class ControllerTool { None, Sticks, Calibrate, Deadzone };

// Live controller maintenance. Reads stay on the existing Zlyme commands.
// Host samples are fixtures, not a pad capture.
class ControllerPanel {
public:
    ~ControllerPanel();
    void enter(ControllerTool tool, bool right = false);
    void leave();
    void stop();
    void set_output(bool present, int lx, int ly, int rx, int ry, bool malformed);
    bool pump(const std::function<void()>& wake);
    bool input(Action action, const std::function<void()>& wake);
    bool active() const { return tool_ != ControllerTool::None; }
    bool busy() const { return thread_.joinable(); }
    ControllerTool tool() const { return tool_; }
    std::string title() const;
    std::string markup() const;
    bool done() const { return tool_ == ControllerTool::None; }
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
    const std::string& host_message() const { return message_; }
#endif

private:
    enum class StickRead { Pending, Live, Missing, Malformed, Failed, Stale };
    struct Sample {
        StickRead state = StickRead::Pending;
        int yl = 128, xl = 128, yr = 128, xr = 128;
        std::uint64_t at_ms = 0;
        std::string message;
    };
    struct Job {
        std::atomic<bool> done{false};
        unsigned visit = 0;
        Sample sample;
        int dead_left = -1;
        int dead_right = -1;
        bool dead_ok = false;
        // Every sample of one calibration read, as x and y of that stick.
        std::vector<std::pair<int, int>> capture;
        cal_cfg calibration{};
        bool calibrating = false;
        bool calibrated = false;
        std::string message;
        bool writing = false;
    };
    bool reap();
    void start_read(const std::function<void()>& wake);
    void start_deadzone_write(const std::function<void()>& wake);
    void start_calibration_write(const cal_cfg& cfg, const std::function<void()>& wake);
    void capture(const std::vector<std::pair<int, int>>& samples);
    ControllerTool tool_ = ControllerTool::None;
    unsigned visit_ = 0;
    Sample sample_;
    Sample output_;
    bool output_set_ = false;
    bool right_ = false;
    enum class CalStep { Range, Center, Done };
    CalStep cal_step_ = CalStep::Range;
    cal_cap cap_{};
    bool center_stable_ = false;
    int saved_left_ = 0, saved_right_ = 0;
    int draft_left_ = 0, draft_right_ = 0;
    bool dead_ready_ = false;
    std::string message_;
    std::atomic<bool> cancel_{false};
    std::shared_ptr<Job> job_;
    std::thread thread_;
};

bool parse_stick_sample(const std::string& text, int* yl, int* xl, int* yr, int* xr);

}  // namespace zlyme
