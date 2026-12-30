#include "controller_panel.h"

#include "os_status.h"
#include "present.h"
#include "shell_model.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>

namespace zlyme {
namespace {

constexpr int kStickMs = 1500;
constexpr int kStaleMs = 600;
// Plot size lives in shell.rcss. C++ places the dot as a percentage of that box.

std::uint64_t now_ms() {
    return static_cast<std::uint64_t>(
        std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch())
            .count());
}

bool command_complete(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated && !result.io_error &&
           !result.wait_failed && !result.kill_failed;
}

int raw_axis(int raw) {
    if (raw < 0)
        raw = 0;
    if (raw > 255)
        raw = 255;
    return (raw * 200) / 255 - 100;
}

int final_axis(int value) {
    if (value < -32767)
        value = -32767;
    if (value > 32767)
        value = 32767;
    return (value * 100) / 32767;
}

int plot_percent(int axis) {
    int pos = 50 + (axis * 40) / 100;
    if (pos < 8)
        pos = 8;
    if (pos > 92)
        pos = 92;
    return pos;
}

std::string plot_markup(const char* id, int x, int y, int deadzone, bool live) {
    std::ostringstream out;
    out << "<div class=\"stick-plot\" id=\"" << id << "\">";
    out << "<div class=\"stick-cross-h\"></div><div class=\"stick-cross-v\"></div>";
    if (deadzone > 0) {
        const int size = std::max(8, (deadzone * 80) / 100);
        const int origin = (100 - size) / 2;
        out << "<div class=\"stick-deadzone\" style=\"left: " << origin << "%; top: " << origin
            << "%; width: " << size << "%; height: " << size << "%;\"></div>";
    }
    if (live)
        out << "<div class=\"stick-dot\" style=\"left: " << plot_percent(x) << "%; top: " << plot_percent(y)
            << "%;\"></div>";
    out << "</div>";
    return out.str();
}

bool parse_u8_token(const std::string& token, const char* key, int* value) {
    const std::string prefix = std::string(key) + "=";
    if (token.compare(0, prefix.size(), prefix) != 0)
        return false;
    const std::string digits = token.substr(prefix.size());
    if (digits.empty() || digits.size() > 3)
        return false;
    int number = 0;
    for (char ch : digits) {
        if (ch < '0' || ch > '9')
            return false;
        number = number * 10 + (ch - '0');
    }
    if (number > 255)
        return false;
    *value = number;
    return true;
}

}  // namespace

bool parse_stick_sample(const std::string& text, int* yl, int* xl, int* yr, int* xr) {
    if (yl == nullptr || xl == nullptr || yr == nullptr || xr == nullptr)
        return false;
    std::string line = text;
    while (!line.empty() && (line.back() == '\n' || line.back() == '\r'))
        line.pop_back();
    if (line.find('\n') != std::string::npos)
        return false;
    std::istringstream in(line);
    std::string a, b, c, d, extra;
    if (!(in >> a >> b >> c >> d) || (in >> extra))
        return false;
    return parse_u8_token(a, "YL", yl) && parse_u8_token(b, "XL", xl) && parse_u8_token(c, "YR", yr) &&
           parse_u8_token(d, "XR", xr);
}

namespace {

// One read holds several samples, so a quick turn does not skip the edge.
constexpr char kSamples[] = "8";

bool read_samples(const std::string& text, bool right, int* yl, int* xl, int* yr, int* xr,
                  std::vector<std::pair<int, int>>* capture) {
    std::istringstream in(text);
    std::string line;
    while (std::getline(in, line)) {
        int x = 0, y = 0;
        if (!parse_stick_sample(line, yl, xl, yr, xr))
            return false;
        cal_map_stick(right ? 1 : 0, *yl, *xl, *yr, *xr, &x, &y);
        capture->emplace_back(x, y);
    }
    return !capture->empty();
}

}  // namespace

ControllerPanel::~ControllerPanel() { stop(); }

void ControllerPanel::enter(ControllerTool tool, bool right) {
    leave();
    if (thread_.joinable() && job_ && job_->done.load())
        reap();
    tool_ = tool;
    ++visit_;
    right_ = right;
    cal_step_ = CalStep::Range;
    cal_cap_reset(&cap_);
    center_stable_ = false;
    dead_ready_ = false;
    message_.clear();
    sample_ = {};
}

bool ControllerPanel::reap() {
    if (!thread_.joinable())
        return true;
    if (job_ && !job_->done.load())
        return false;
    thread_.join();
    if (job_ && job_->writing && job_->dead_ok) {
        saved_left_ = job_->dead_left;
        saved_right_ = job_->dead_right;
    }
    job_.reset();
    cancel_.store(false);
    return true;
}

void ControllerPanel::leave() {
    if (tool_ == ControllerTool::None && !thread_.joinable())
        return;
    ++visit_;
    if (!(job_ && job_->writing))
        cancel_.store(true);
    tool_ = ControllerTool::None;
}

void ControllerPanel::stop() {
    leave();
    cancel_.store(true);
    if (thread_.joinable())
        thread_.join();
    job_.reset();
    cancel_.store(false);
}

void ControllerPanel::set_output(bool present, int lx, int ly, int rx, int ry, bool malformed) {
    output_set_ = true;
    output_.at_ms = now_ms();
    if (malformed) {
        output_.state = StickRead::Malformed;
        output_.message = "Final stick output is malformed";
        return;
    }
    if (!present) {
        output_.state = StickRead::Missing;
        output_.message = "Final stick output unavailable";
        return;
    }
    output_.xl = lx;
    output_.yl = ly;
    output_.xr = rx;
    output_.yr = ry;
    output_.state = StickRead::Live;
    output_.message = "Final output";
}

void ControllerPanel::start_read(const std::function<void()>& wake) {
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->writing = false;
    job_ = job;
    cancel_.store(false);
    const ControllerTool tool = tool_;
    const bool right = right_;
    thread_ = std::thread([job, tool, right, cancel = &cancel_, wake] {
        const std::string helper = status_tool("zlyme-gamepad-cal");
        if (tool == ControllerTool::Deadzone && job->dead_left < 0) {
            const char* args[] = {helper.c_str(), "deadzone", nullptr};
            const CommandResult result = run_bounded(args, kStickMs, 64, cancel);
            int left = -1, right = -1;
            std::string trimmed = result.output;
            while (!trimmed.empty() && (trimmed.back() == '\n' || trimmed.back() == '\r'))
                trimmed.pop_back();
            char extra = 0;
            job->dead_ok = command_complete(result) && result.status == 0 &&
                           std::sscanf(trimmed.c_str(), "%d %d%c", &left, &right, &extra) == 2 && left >= 0 &&
                           left <= 30 && right >= 0 && right <= 30;
            if (job->dead_ok) {
                job->dead_left = left;
                job->dead_right = right;
            } else {
                job->message = "Deadzone is unreadable";
            }
        }
        if (tool == ControllerTool::Calibrate) {
            const char* sticks[] = {helper.c_str(), "sticks", kSamples, nullptr};
            const CommandResult read = run_bounded(sticks, kStickMs, 1024, cancel);
            job->sample.at_ms = now_ms();
            if (!command_complete(read)) {
                job->sample.state = read.started ? ControllerPanel::StickRead::Failed : ControllerPanel::StickRead::Missing;
                job->sample.message = "Stick reading failed";
            } else if (read.status != 0 || read.output.empty()) {
                job->sample.state = ControllerPanel::StickRead::Missing;
                job->sample.message = "Stick test unavailable";
            } else if (!read_samples(read.output, right, &job->sample.yl, &job->sample.xl, &job->sample.yr,
                                     &job->sample.xr, &job->capture)) {
                job->sample.state = ControllerPanel::StickRead::Malformed;
                job->sample.message = "Stick reading is malformed";
            } else {
                job->sample.state = ControllerPanel::StickRead::Live;
                job->sample.message = "Raw calibration sample";
            }
        }
        job->done.store(true);
        wake();
    });
}

void ControllerPanel::start_calibration_write(const cal_cfg& cfg, const std::function<void()>& wake) {
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->writing = true;
    job->calibrating = true;
    job->calibration = cfg;
    job_ = job;
    cancel_.store(false);
    const bool right = right_;
    thread_ = std::thread([job, right, wake] {
        const cal_cfg& want = job->calibration;
        const std::string helper = status_tool("zlyme-gamepad-cal");
        std::vector<std::string> text{helper, "set-calibration", right ? "right" : "left"};
        for (const int value : {want.x_min, want.x_zero, want.x_max, want.y_min, want.y_zero, want.y_max})
            text.push_back(std::to_string(value));
        std::vector<const char*> args;
        for (const auto& token : text)
            args.push_back(token.c_str());
        args.push_back(nullptr);
        const CommandResult written = run_to_completion(args.data(), 1024);
        const char* show[] = {helper.c_str(), "show", nullptr};
        const CommandResult shown = run_bounded(show, kStickMs, 2048);
        // "persistent-left <file>" is followed by the saved lines.
        const std::string head = right ? "persistent-right " : "persistent-left ";
        std::string saved;
        std::istringstream in(command_complete(shown) && shown.status == 0 ? shown.output : std::string());
        std::string line;
        bool inside = false;
        while (std::getline(in, line)) {
            if (line.compare(0, head.size(), head) == 0)
                inside = true;
            else if (inside && line.find('=') == std::string::npos)
                break;
            else if (inside)
                saved += line + "\n";
        }
        cal_cfg got{};
        const char* err = nullptr;
        job->calibrated = command_complete(written) && written.status == 0 &&
                          cal_parse(saved.c_str(), &got, &err) == 0 && got.x_min == want.x_min &&
                          got.x_zero == want.x_zero && got.x_max == want.x_max && got.y_min == want.y_min &&
                          got.y_zero == want.y_zero && got.y_max == want.y_max;
        job->message = job->calibrated ? "Calibration saved" :
                       written.status == 3 ? "Applied until the next start, but not saved" :
                       written.status == 0 ? "Calibration could not be checked" : "Calibration was not saved";
        job->done.store(true);
        wake();
    });
}

void ControllerPanel::start_deadzone_write(const std::function<void()>& wake) {
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->writing = true;
    job->dead_left = draft_left_;
    job->dead_right = draft_right_;
    job_ = job;
    cancel_.store(false);
    thread_ = std::thread([job, cancel = &cancel_, wake] {
        const std::string helper = status_tool("zlyme-gamepad-cal");
        const std::string left_text = std::to_string(job->dead_left);
        const std::string right_text = std::to_string(job->dead_right);
        const char* set[] = {helper.c_str(), "set-deadzone", left_text.c_str(), right_text.c_str(), nullptr};
        const CommandResult written = run_bounded(set, kStickMs, 256, cancel);
        const char* again[] = {helper.c_str(), "deadzone", nullptr};
        const CommandResult after = run_bounded(again, kStickMs, 64, cancel);
        const char* show[] = {helper.c_str(), "show", nullptr};
        const CommandResult shown = run_bounded(show, kStickMs, 1024, cancel);
        int left = -1, right = -1;
        std::string trimmed = after.output;
        while (!trimmed.empty() && (trimmed.back() == '\n' || trimmed.back() == '\r'))
            trimmed.pop_back();
        char extra = 0;
        const bool saved = command_complete(after) && after.status == 0 &&
                           std::sscanf(trimmed.c_str(), "%d %d%c", &left, &right, &extra) == 2 &&
                           left == job->dead_left && right == job->dead_right;
        auto active_value = [](const std::string& output, const char* key, int* value) {
            const std::string header = std::string(key) + "\n";
            const auto at = output.find(header);
            if (at == std::string::npos)
                return false;
            const auto start = at + header.size();
            const auto end = output.find('\n', start);
            const std::string line = output.substr(start, end == std::string::npos ? std::string::npos : end - start);
            if (line.empty() || line.size() > 2)
                return false;
            int number = 0;
            for (char ch : line) {
                if (ch < '0' || ch > '9')
                    return false;
                number = number * 10 + (ch - '0');
            }
            *value = number;
            return true;
        };
        int active_left = -1;
        int active_right = -1;
        const bool active = command_complete(shown) && shown.status == 0 &&
                            active_value(shown.output, "active-deadzone-left", &active_left) &&
                            active_value(shown.output, "active-deadzone-right", &active_right) &&
                            active_left == job->dead_left && active_right == job->dead_right;
        if (saved && command_complete(written) && written.status == 0 && active)
            job->message = "Deadzone saved and applied";
        else if (saved)
            job->message = "Deadzone saved; active apply was not verified";
        else
            job->message = "Deadzone was not verified";
        job->dead_ok = saved;
        job->done.store(true);
        wake();
    });
}

bool ControllerPanel::pump(const std::function<void()>& wake) {
    bool changed = false;
    if (job_ && job_->done.load() && thread_.joinable()) {
        thread_.join();
        if (job_->visit == visit_ && tool_ != ControllerTool::None) {
            if (job_->writing) {
                message_ = job_->message;
                if (job_->calibrated)
                    cal_step_ = CalStep::Done;
                if (job_->dead_ok) {
                    saved_left_ = job_->dead_left;
                    saved_right_ = job_->dead_right;
                }
                changed = true;
            } else {
                const Sample previous = sample_;
                const bool previous_ready = cal_range_ready(&cap_) != 0;
                const bool previous_stable = center_stable_;
                if (tool_ == ControllerTool::Calibrate)
                    sample_ = job_->sample;
                if (tool_ == ControllerTool::Deadzone && !dead_ready_) {
                    dead_ready_ = job_->dead_ok;
                    if (job_->dead_ok) {
                        saved_left_ = draft_left_ = job_->dead_left;
                        saved_right_ = draft_right_ = job_->dead_right;
                    } else {
                        message_ = job_->message;
                    }
                    changed = true;
                }
                if (sample_.state == StickRead::Live && tool_ == ControllerTool::Calibrate)
                    capture(job_->capture);
                if (previous.state != sample_.state || previous.xl != sample_.xl || previous.yl != sample_.yl ||
                    previous.xr != sample_.xr || previous.yr != sample_.yr || previous.message != sample_.message ||
                    previous_ready != (cal_range_ready(&cap_) != 0) || previous_stable != center_stable_)
                    changed = true;
            }
        } else if (job_->writing && job_->dead_ok) {
            saved_left_ = job_->dead_left;
            saved_right_ = job_->dead_right;
        }
        job_.reset();
        cancel_.store(false);
    }
    if (tool_ == ControllerTool::None)
        return changed;
    if (tool_ == ControllerTool::Sticks || tool_ == ControllerTool::Deadzone) {
        const bool show_output = tool_ == ControllerTool::Sticks || dead_ready_;
        if (show_output && output_set_ &&
            (output_.state != sample_.state || output_.xl != sample_.xl || output_.yl != sample_.yl ||
             output_.xr != sample_.xr || output_.yr != sample_.yr || output_.message != sample_.message)) {
            sample_ = output_;
            changed = true;
        }
        if (sample_.state == StickRead::Live && output_set_ && now_ms() > output_.at_ms + kStaleMs) {
            sample_.state = StickRead::Stale;
            sample_.message = "Final stick output is stale";
            changed = true;
        }
    } else if (cal_step_ != CalStep::Done && !(job_ && job_->writing) &&
               sample_.state == ControllerPanel::StickRead::Live && now_ms() > sample_.at_ms + kStaleMs) {
        sample_.state = ControllerPanel::StickRead::Stale;
        sample_.message = "Stick reading is stale";
        changed = true;
    }
    if (!job_ && !thread_.joinable() && tool_ == ControllerTool::Calibrate &&
        cal_step_ != CalStep::Done && (sample_.at_ms == 0 || now_ms() >= sample_.at_ms + 80))
        start_read(wake);
    if (!job_ && !thread_.joinable() && tool_ == ControllerTool::Deadzone && !dead_ready_)
        start_read(wake);
    return changed;
}

void ControllerPanel::capture(const std::vector<std::pair<int, int>>& samples) {
    for (const auto& [x, y] : samples) {
        if (cal_step_ == CalStep::Range) {
            cal_cap_add_range(&cap_, x, y);
        } else if (cal_step_ == CalStep::Center && !center_stable_) {
            cal_cap_add_center(&cap_, x, y);
            if (cap_.zero_n >= CAL_CENTER_SAMPLES) {
                center_stable_ = cal_center_window_stable(&cap_) != 0;
                if (!center_stable_)
                    cal_center_window_reset(&cap_);
            }
        }
    }
}

bool ControllerPanel::input(Action action, const std::function<void()>& wake) {
    if (tool_ == ControllerTool::None)
        return false;
    if (action == Action::Back) {
        leave();
        return true;
    }
    if (action == Action::Menu)
        return false;
    if (tool_ == ControllerTool::Sticks)
        return action == Action::Up || action == Action::Down || action == Action::Left || action == Action::Right ||
               action == Action::Confirm;
    if (tool_ == ControllerTool::Calibrate) {
        // The stick that is being turned also sends directions.
        if (action != Action::Confirm)
            return true;
        if (job_ && job_->writing)
            return true;
        message_.clear();
        if (cal_step_ == CalStep::Done) {
            leave();
        } else if (cal_step_ == CalStep::Range) {
            if (!cal_range_ready(&cap_)) {
                message_ = "Move the stick farther.";
                return true;
            }
            cal_step_ = CalStep::Center;
            center_stable_ = false;
            cal_center_window_reset(&cap_);
        } else if (center_stable_) {
            cal_cfg cfg{};
            const char* err = nullptr;
            if (thread_.joinable()) {
                cancel_.store(true);
                thread_.join();
                job_.reset();
            }
            if (cal_cap_finish(&cap_, &cfg, &err) != 0) {
                message_ = err != nullptr ? err : "Calibration is not valid";
                center_stable_ = false;
                cal_center_window_reset(&cap_);
                return true;
            }
            message_ = "Saving";
            start_calibration_write(cfg, wake);
        }
        return true;
    }
    if (tool_ == ControllerTool::Deadzone) {
        if (!dead_ready_)
            return true;
        // Each side has its own entry, as in the original menu.
        if (action == Action::Up || action == Action::Down)
            return true;
        if (job_ && job_->writing)
            return true;
        if (action == Action::Left || action == Action::Right) {
            int* draft = right_ ? &draft_right_ : &draft_left_;
            *draft += action == Action::Right ? 1 : -1;
            if (*draft < 0)
                *draft = 0;
            if (*draft > 30)
                *draft = 30;
            message_ = "Unsaved deadzone. Confirm saves. Back restores.";
            return true;
        }
        if (action == Action::Confirm) {
            if (draft_left_ == saved_left_ && draft_right_ == saved_right_) {
                message_ = "Deadzone unchanged";
                return true;
            }
            if (job_ && job_->writing)
                return true;
            if (thread_.joinable() && !reap()) {
                message_ = "Finishing the previous controller command";
                return true;
            }
            start_deadzone_write(wake);
            return true;
        }
    }
    return false;
}

std::string ControllerPanel::title() const {
    switch (tool_) {
    case ControllerTool::Sticks: return "Test sticks";
    case ControllerTool::Calibrate: return right_ ? "Calibrate right" : "Calibrate left";
    case ControllerTool::Deadzone:
        return std::string(right_ ? "Tune right deadzone" : "Tune left deadzone") +
               (dead_ready_ ? ": " + std::to_string(right_ ? draft_right_ : draft_left_) + "%" : "");
    case ControllerTool::None: break;
    }
    return "Controllers";
}

std::string ControllerPanel::markup() const {
    const bool live = sample_.state == StickRead::Live;
    const bool raw = tool_ == ControllerTool::Calibrate;
    const int lx = raw ? raw_axis(sample_.xl) : final_axis(sample_.xl);
    const int ly = raw ? raw_axis(sample_.yl) : final_axis(sample_.yl);
    const int rx = raw ? raw_axis(sample_.xr) : final_axis(sample_.xr);
    const int ry = raw ? raw_axis(sample_.yr) : final_axis(sample_.yr);
    std::string body = "<div class=\"stick-pair\">";
    if (tool_ == ControllerTool::Calibrate) {
        body += plot_markup("stick-plot-focus", right_ ? rx : lx, right_ ? ry : ly, 0, live);
    } else if (tool_ == ControllerTool::Deadzone) {
        body += plot_markup("stick-plot-focus", right_ ? rx : lx, right_ ? ry : ly,
                            right_ ? draft_right_ : draft_left_, live);
    } else {
        body += plot_markup("stick-plot-left", lx, ly, 0, live);
        body += plot_markup("stick-plot-right", rx, ry, 0, live);
    }
    body += "</div>";
    std::string help = sample_.message.empty() ? "Reading sticks" : sample_.message;
    if (tool_ == ControllerTool::Calibrate) {
        if (cal_step_ == CalStep::Range)
            help = cal_range_ready(&cap_) ? "Range captured. A continues." : "Turn the stick fully around the edge.";
        else
            help = center_stable_ ? "Center is stable. A saves. B cancels."
                                  : "Let go of the stick and leave it untouched.";
    } else if (tool_ == ControllerTool::Deadzone) {
        help = "Left and Right change it. Confirm saves. Back restores.";
        if (draft_left_ != saved_left_ || draft_right_ != saved_right_)
            help += " Unsaved.";
    }
    if (!message_.empty())
        help = message_;
    if (sample_.state != StickRead::Live && sample_.state != StickRead::Pending && !sample_.message.empty())
        help = sample_.message;
    if (tool_ == ControllerTool::Sticks || tool_ == ControllerTool::Deadzone)
        help = std::string("Source: virtual pad. ") + help;
    body += "<div class=\"help\">" + rml_text(help) + "</div>";
    return body;
}

#ifdef ZLYME_UI_HOST_TEST
std::string ControllerPanel::host_state() const {
    switch (sample_.state) {
    case StickRead::Live: return "live";
    case StickRead::Missing: return "missing";
    case StickRead::Malformed: return "malformed";
    case StickRead::Failed: return "failed";
    case StickRead::Stale: return "stale";
    case StickRead::Pending: break;
    }
    return "pending";
}
#endif

}  // namespace zlyme
