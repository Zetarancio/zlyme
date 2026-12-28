#include "moonlight_panel.h"

#include "os_status.h"
#include "present.h"
#include "shell_model.h"

#include <unistd.h>

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>

namespace zlyme {
namespace {

std::string moonlight_bin() {
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    if (root != nullptr && root[0] != '\0')
        return std::string(root) + "/zlyme-moonlight-ui";
    return "/usr/lib/zlyme/moonlight/zlyme-moonlight-ui";
}

bool complete(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated && !result.io_error &&
           !result.wait_failed && !result.kill_failed;
}

std::string host_of(const std::string& line) {
    const auto tab = line.find('\t');
    return tab == std::string::npos ? line : line.substr(tab + 1);
}

std::string name_of(const std::string& line) {
    const auto tab = line.find('\t');
    return tab == std::string::npos ? line : line.substr(0, tab);
}

}  // namespace

MoonlightPanel::~MoonlightPanel() { stop(); }

void MoonlightPanel::enter() {
    leave();
    ++visit_;
    active_ = true;
    fallback_ = false;
    wants_stream_ = false;
    ready_ = false;
    list_ok_ = false;
    busy_job_ = false;
    mode_ = Mode::Servers;
    row_ = 0;
    servers_.clear();
    apps_.clear();
    selected_host_.clear();
    selected_app_.clear();
    pin_.clear();
    keyboard_.clear();
    message_ = "Reading saved servers";
}

void MoonlightPanel::leave() {
    active_ = false;
    keyboard_.clear();
}

void MoonlightPanel::stop() {
    leave();
    if (thread_.joinable())
        thread_.join();
    job_.reset();
}

void MoonlightPanel::start_job(Mode mode, const std::string& host, const std::function<void()>& wake) {
    if (thread_.joinable())
        return;
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->mode = mode;
    job->host = host;
    job_ = job;
    busy_job_ = true;
    thread_ = std::thread([job, wake] {
        const std::string bin = moonlight_bin();
        if (job->mode == Mode::Add) {
            const char* args[] = {bin.c_str(), "--add-server", job->host.c_str(), job->host.c_str(), nullptr};
            const CommandResult added = run_bounded(args, 1500, 128, nullptr);
            job->ok = complete(added) && added.status == 0;
            job->message = job->ok ? "" : "Server was not saved";
        } else if (job->mode == Mode::Forget) {
            const char* args[] = {bin.c_str(), "--forget-server", job->host.c_str(), nullptr};
            const CommandResult forgot = run_bounded(args, 1500, 128, nullptr);
            job->ok = complete(forgot) && forgot.status == 0;
            job->message = job->ok ? "Server forgotten" : "Server was not forgotten";
        } else if (job->mode == Mode::SaveSettings) {
            char width[16], height[16], fps[8], bitrate[16];
            std::snprintf(width, sizeof width, "%d", job->width);
            std::snprintf(height, sizeof height, "%d", job->height);
            std::snprintf(fps, sizeof fps, "%d", job->fps);
            std::snprintf(bitrate, sizeof bitrate, "%d", job->bitrate);
            const char* args[] = {bin.c_str(), "--set-settings", width, height, fps, bitrate, nullptr};
            const CommandResult saved = run_bounded(args, 1500, 128, nullptr);
            job->ok = complete(saved) && saved.status == 0;
            job->message = job->ok ? "Stream settings saved" : "Stream settings were not saved";
        } else if (job->mode == Mode::Discover) {
            const char* args[] = {bin.c_str(), "--discover", nullptr};
            const CommandResult result = run_bounded(args, 4000, 4096, nullptr);
            job->ok = complete(result) && result.status == 0;
            if (job->ok) {
                std::istringstream in(result.output);
                std::string line;
                while (std::getline(in, line)) {
                    if (!line.empty())
                        job->lines.push_back(line);
                }
                job->message = job->lines.empty() ? "No Moonlight server answered discovery" : "";
            } else {
                job->message = result.status == 2 ? "Discovery is unavailable" : "Discovery failed";
            }
        } else if (job->mode == Mode::Pair) {
            unlink("/tmp/zlyme-moonlight-pin");
            unlink("/tmp/zlyme-moonlight-cancel");
            const char* args[] = {bin.c_str(), "--pair", job->host.c_str(), nullptr};
            const CommandResult result = run_bounded(args, 32000, 2048, nullptr);
            std::istringstream in(result.output);
            std::string line;
            while (std::getline(in, line)) {
                if (line.rfind("pin=", 0) == 0)
                    job->pin = line.substr(4);
            }
            job->ok = complete(result) && result.status == 0 && result.output.find("result=ok") != std::string::npos;
            job->message = job->ok ? "Pairing succeeded" : "Pairing did not complete";
        } else if (job->mode == Mode::Apps) {
            const char* select_args[] = {bin.c_str(), "--select-server", job->host.c_str(), nullptr};
            run_bounded(select_args, 1500, 128, nullptr);
            const char* args[] = {bin.c_str(), "--list-apps", job->host.c_str(), nullptr};
            const CommandResult result = run_bounded(args, 8000, 4096, nullptr);
            job->ok = complete(result) && result.status == 0;
            if (job->ok) {
                std::istringstream in(result.output);
                std::string line;
                while (std::getline(in, line)) {
                    if (!line.empty())
                        job->lines.push_back(line);
                }
                job->message = job->lines.empty() ? "No applications reported" : "";
            } else {
                job->message = "Application list is unavailable";
            }
        } else if (job->mode == Mode::Settings) {
            const char* args[] = {bin.c_str(), "--get-settings", nullptr};
            const CommandResult result = run_bounded(args, 1500, 256, nullptr);
            job->ok = complete(result) && result.status == 0;
            if (job->ok) {
                std::istringstream in(result.output);
                std::string line;
                while (std::getline(in, line)) {
                    if (!line.empty())
                        job->lines.push_back(line);
                }
            } else {
                job->message = "Moonlight settings are unavailable";
            }
        } else {
            const char* args[] = {bin.c_str(), "--list-servers", nullptr};
            const CommandResult result = run_bounded(args, 1500, 4096, nullptr);
            job->ok = complete(result) && result.status == 0;
            if (job->ok) {
                std::istringstream in(result.output);
                std::string line;
                while (std::getline(in, line)) {
                    if (!line.empty())
                        job->lines.push_back(line);
                }
                job->message = job->lines.empty() ? "No saved Moonlight server" : "";
            } else {
                job->message = "Moonlight server list is unavailable";
            }
        }
        job->done.store(true);
        wake();
    });
}

bool MoonlightPanel::pump(const std::function<void()>& wake) {
    if (!active_ && !thread_.joinable())
        return false;
    bool changed = false;
    if (busy_job_ && mode_ == Mode::Pair && pin_.empty()) {
        std::ifstream in("/tmp/zlyme-moonlight-pin");
        std::string line;
        if (std::getline(in, line) && !line.empty()) {
            pin_ = line;
            changed = true;
        }
    }
    if (job_ && job_->done.load() && thread_.joinable()) {
        thread_.join();
        busy_job_ = false;
        if (active_ && job_->visit == visit_) {
            if (job_->mode == Mode::Discover) {
                servers_ = job_->ok ? job_->lines : std::vector<std::string>{};
                ready_ = true;
                list_ok_ = job_->ok;
                mode_ = Mode::Discover;
                row_ = 0;
                message_ = job_->message;
            } else if (job_->mode == Mode::Pair) {
                pin_ = job_->pin;
                message_ = job_->message;
                mode_ = Mode::Pair;
                ready_ = true;
            } else if (job_->mode == Mode::Apps) {
                apps_ = job_->ok ? job_->lines : std::vector<std::string>{};
                mode_ = Mode::Apps;
                row_ = 0;
                message_ = job_->message;
            } else if (job_->mode == Mode::Add || job_->mode == Mode::Forget) {
                message_ = job_->message;
                mode_ = Mode::Servers;
                ready_ = false;
            } else if (job_->mode == Mode::SaveSettings) {
                message_ = job_->message;
                mode_ = Mode::Settings;
                ready_ = false;
                start_job(Mode::Settings, "", wake);
            } else if (job_->mode == Mode::Settings) {
                mode_ = Mode::Settings;
                ready_ = true;
                message_ = job_->message;
                for (const auto& line : job_->lines) {
                    if (line.rfind("width=", 0) == 0)
                        width_ = std::atoi(line.c_str() + 6);
                    else if (line.rfind("height=", 0) == 0)
                        height_ = std::atoi(line.c_str() + 7);
                    else if (line.rfind("fps=", 0) == 0)
                        fps_ = std::atoi(line.c_str() + 4);
                    else if (line.rfind("bitrate=", 0) == 0)
                        bitrate_ = std::atoi(line.c_str() + 8);
                }
            } else {
                ready_ = true;
                list_ok_ = job_->ok;
                servers_ = job_->ok ? job_->lines : std::vector<std::string>{};
                message_ = job_->message;
                mode_ = Mode::Servers;
            }
            changed = true;
        }
        job_.reset();
    }
    if (active_ && !ready_ && !busy_job_ && !thread_.joinable() && mode_ == Mode::Servers)
        start_job(Mode::Servers, "", wake);
    return changed;
}

bool MoonlightPanel::input(Action action, const std::function<void()>& wake) {
    if (!active_)
        return false;
    if (keyboard_.active()) {
        const auto result = keyboard_.input(action);
        if (result == TextKeyboard::Result::Cancel)
            return true;
        if (result != TextKeyboard::Result::Submit)
            return true;
        const auto typed = keyboard_.finish();
        if (!typed.empty()) {
            ready_ = false;
            start_job(Mode::Add, typed, wake);
        }
        return true;
    }
    if (action == Action::Back) {
        if (mode_ == Mode::Apps || mode_ == Mode::Discover || mode_ == Mode::Pair ||
            mode_ == Mode::Settings || mode_ == Mode::ForgetAsk) {
            std::ofstream out("/tmp/zlyme-moonlight-cancel");
            out << "1\n";
            ++visit_;
            mode_ = Mode::Servers;
            ready_ = false;
            row_ = 0;
            return true;
        }
        leave();
        return true;
    }
    if (action == Action::Menu)
        return false;
    if ((action == Action::Up || action == Action::Down) && ready_ && !busy_job_) {
        int count = 0;
        if (mode_ == Mode::Apps)
            count = static_cast<int>(apps_.size());
        else if (mode_ == Mode::Settings)
            count = 4;
        else if (mode_ == Mode::ForgetAsk)
            count = 2;
        else
            count = static_cast<int>(servers_.size()) + 5;
        if (count > 0)
            row_ = (row_ + (action == Action::Down ? 1 : count - 1)) % count;
        if (mode_ != Mode::Apps && row_ >= 0 && static_cast<std::size_t>(row_) < servers_.size())
            selected_host_ = host_of(servers_[static_cast<std::size_t>(row_)]);
        return true;
    }
    if (action == Action::Confirm) {
        if (!ready_ || busy_job_)
            return true;
        if (mode_ == Mode::Apps) {
            if (row_ >= 0 && static_cast<std::size_t>(row_) < apps_.size()) {
                selected_app_ = apps_[static_cast<std::size_t>(row_)];
                wants_stream_ = true;
            }
            return true;
        }
        if (mode_ == Mode::Pair) {
            start_job(Mode::Pair, selected_host_, wake);
            return true;
        }
        if (mode_ == Mode::Settings) {
            if (row_ != 3)
                return true;
            if (thread_.joinable())
                return true;
            auto job = std::make_shared<Job>();
            job->visit = visit_;
            job->mode = Mode::SaveSettings;
            job->width = width_;
            job->height = height_;
            job->fps = fps_;
            job->bitrate = bitrate_;
            job_ = job;
            busy_job_ = true;
            thread_ = std::thread([job, wake] {
                const std::string bin = moonlight_bin();
                char width[16], height[16], fps[8], bitrate[16];
                std::snprintf(width, sizeof width, "%d", job->width);
                std::snprintf(height, sizeof height, "%d", job->height);
                std::snprintf(fps, sizeof fps, "%d", job->fps);
                std::snprintf(bitrate, sizeof bitrate, "%d", job->bitrate);
                const char* args[] = {bin.c_str(), "--set-settings", width, height, fps, bitrate, nullptr};
                const CommandResult saved = run_bounded(args, 1500, 128, nullptr);
                job->ok = complete(saved) && saved.status == 0;
                job->message = job->ok ? "Stream settings saved" : "Stream settings were not saved";
                job->done.store(true);
                wake();
            });
            return true;
        }
        if (mode_ == Mode::ForgetAsk) {
            if (row_ == 0 && !selected_host_.empty()) {
                ready_ = false;
                start_job(Mode::Forget, selected_host_, wake);
                return true;
            }
            mode_ = Mode::Servers;
            ready_ = false;
            row_ = 0;
            return true;
        }
        const int server_count = static_cast<int>(servers_.size());
        if (row_ < server_count) {
            selected_host_ = host_of(servers_[static_cast<std::size_t>(row_)]);
            start_job(Mode::Apps, selected_host_, wake);
            return true;
        }
        if (row_ == server_count) {
            start_job(Mode::Discover, "", wake);
            return true;
        }
        if (row_ == server_count + 1) {
            keyboard_.open("Moonlight address", "");
            return true;
        }
        if (row_ == server_count + 2) {
            if (server_count == 0) {
                fallback_ = true;
                return true;
            }
            if (selected_host_.empty())
                selected_host_ = host_of(servers_.front());
            mode_ = Mode::Pair;
            pin_.clear();
            ready_ = false;
            message_ = "Contacting host";
            start_job(Mode::Pair, selected_host_, wake);
            return true;
        }
        if (row_ == server_count + 3) {
            if (server_count == 0 || selected_host_.empty()) {
                message_ = "Select a saved server first";
                return true;
            }
            mode_ = Mode::ForgetAsk;
            row_ = 1;
            return true;
        }
        if (row_ == server_count + 4) {
            mode_ = Mode::Settings;
            row_ = 0;
            ready_ = false;
            start_job(Mode::Settings, "", wake);
            return true;
        }
        return true;
    }
    if (mode_ == Mode::Settings && (action == Action::Left || action == Action::Right)) {
        const int dir = action == Action::Right ? 1 : -1;
        if (row_ == 0) {
            if (width_ == 640)
                width_ = dir > 0 ? 1280 : 1920, height_ = dir > 0 ? 720 : 1080;
            else if (width_ == 1280)
                width_ = dir > 0 ? 1920 : 640, height_ = dir > 0 ? 1080 : 480;
            else
                width_ = dir > 0 ? 640 : 1280, height_ = dir > 0 ? 480 : 720;
        } else if (row_ == 1) {
            fps_ = fps_ == 60 ? 30 : 60;
        } else if (row_ == 2) {
            bitrate_ += dir * 5000;
            if (bitrate_ < 5000)
                bitrate_ = 30000;
            if (bitrate_ > 30000)
                bitrate_ = 5000;
        }
        return true;
    }
    return action == Action::Left || action == Action::Right;
}

std::string MoonlightPanel::markup() const {
    std::vector<PresentItem> rows;
    if (mode_ == Mode::Pair || (busy_job_ && job_ && job_->mode == Mode::Pair)) {
        PresentItem pin;
        pin.title = "PIN";
        pin.detail = pin_.empty() ? "Waiting for PIN" : pin_;
        pin.pending = pin_.empty();
        pin.role = PresentRole::Status;
        rows.push_back(pin);
        PresentItem status;
        status.title = "Pairing";
        status.detail = message_.empty() ? selected_host_ : message_;
        status.role = PresentRole::Status;
        rows.push_back(status);
        PresentItem retry;
        retry.title = "Retry pairing";
        retry.detail = selected_host_;
        retry.role = PresentRole::Nav;
        rows.push_back(retry);
        return present_value_list(rows, "Enter this PIN on the host. Pairing stops after 30 seconds. Confirm retries.");
    }
    if (mode_ == Mode::ForgetAsk) {
        PresentItem host;
        host.title = "Server";
        host.detail = selected_host_.empty() ? "None selected" : selected_host_;
        host.role = PresentRole::Status;
        rows.push_back(host);
        PresentItem yes;
        yes.title = "Forget server";
        yes.role = PresentRole::Nav;
        yes.selected = row_ == 0;
        rows.push_back(yes);
        PresentItem no;
        no.title = "Keep server";
        no.role = PresentRole::Nav;
        no.selected = row_ == 1;
        rows.push_back(no);
        std::string help = "Forgetting removes the saved host. Pairing keys stay in keydir. Back keeps it.";
        if (!selected_host_.empty())
            help = "Forget " + selected_host_ + ". " + help;
        return present_value_list(rows, help);
    }
    if (mode_ == Mode::Settings) {
        PresentItem res;
        res.title = "Resolution";
        res.detail = std::to_string(width_) + "x" + std::to_string(height_);
        res.role = PresentRole::Choice;
        res.selected = row_ == 0;
        rows.push_back(res);
        PresentItem fps;
        fps.title = "Frame rate";
        fps.detail = std::to_string(fps_);
        fps.role = PresentRole::Choice;
        fps.selected = row_ == 1;
        rows.push_back(fps);
        PresentItem rate;
        rate.title = "Bitrate";
        rate.detail = std::to_string(bitrate_ / 1000) + " Mbps";
        rate.role = PresentRole::Choice;
        rate.selected = row_ == 2;
        rows.push_back(rate);
        PresentItem save;
        save.title = "Save";
        save.detail = "Write ui.conf";
        save.role = PresentRole::Nav;
        save.selected = row_ == 3;
        rows.push_back(save);
        return present_value_list(rows, message_.empty() ? "Left and Right change a draft. Confirm saves." : message_);
    }
    if (mode_ == Mode::Apps) {
        for (int i = 0; i < static_cast<int>(apps_.size()); ++i) {
            PresentItem item;
            item.title = "Application";
            item.detail = apps_[static_cast<std::size_t>(i)];
            item.role = PresentRole::Status;
            item.selected = i == row_;
            rows.push_back(item);
        }
        if (rows.empty()) {
            PresentItem item;
            item.title = "Applications";
            item.detail = message_.empty() ? "Reading" : message_;
            item.role = PresentRole::Status;
            item.unavailable = true;
            rows.push_back(item);
        }
        return present_value_list(present_slice(rows, row_, visible_rows(Screen::Moonlight)),
                                  "Confirm starts the supervised stream session.");
    }
    for (int i = 0; i < static_cast<int>(servers_.size()); ++i) {
        PresentItem item;
        item.title = name_of(servers_[static_cast<std::size_t>(i)]);
        item.detail = host_of(servers_[static_cast<std::size_t>(i)]);
        item.role = PresentRole::Status;
        item.selected = i == row_;
        rows.push_back(item);
    }
    if (ready_) {
        PresentItem discover;
        discover.title = "Discover";
        discover.detail = "Search the local network";
        discover.role = PresentRole::Nav;
        discover.selected = row_ == static_cast<int>(servers_.size());
        rows.push_back(discover);
        PresentItem add;
        add.title = "Add server";
        add.detail = "Type a host address";
        add.role = PresentRole::Nav;
        add.selected = row_ == static_cast<int>(servers_.size()) + 1;
        rows.push_back(add);
        PresentItem pair;
        pair.title = servers_.empty() ? "Standalone Moonlight" : "Pair server";
        pair.detail = servers_.empty() ? "Open the existing Moonlight UI" : "Show a pairing PIN";
        pair.role = PresentRole::Nav;
        pair.selected = row_ == static_cast<int>(servers_.size()) + 2;
        rows.push_back(pair);
        PresentItem forget;
        forget.title = "Forget server";
        forget.detail = "Remove the selected saved host";
        forget.role = PresentRole::Nav;
        forget.selected = row_ == static_cast<int>(servers_.size()) + 3;
        rows.push_back(forget);
        PresentItem settings;
        settings.title = "Stream settings";
        settings.detail = "Resolution, frame rate and bitrate";
        settings.role = PresentRole::Nav;
        settings.selected = row_ == static_cast<int>(servers_.size()) + 4;
        rows.push_back(settings);
    }
    if (rows.empty()) {
        PresentItem item;
        item.title = "Servers";
        item.detail = message_.empty() ? "Reading" : message_;
        item.role = PresentRole::Status;
        item.unavailable = true;
        rows.push_back(item);
    }
    return present_value_list(present_slice(rows, row_, visible_rows(Screen::Moonlight)),
                              message_.empty() ? "Confirm opens applications for this server." : message_);
}

#ifdef ZLYME_UI_HOST_TEST
std::string MoonlightPanel::host_state() const {
    if (keyboard_.active())
        return "keyboard";
    if (mode_ == Mode::Pair)
        return pin_.empty() ? "pairing" : "pin";
    if (mode_ == Mode::Apps)
        return apps_.empty() ? "apps-empty" : "apps";
    if (mode_ == Mode::Settings)
        return ready_ ? "settings" : "pending";
    if (mode_ == Mode::ForgetAsk)
        return "forget";
    if (!ready_)
        return "pending";
    if (mode_ == Mode::Discover)
        return servers_.empty() ? "discover-empty" : "discover";
    if (servers_.empty())
        return "empty";
    return "servers";
}
#endif

}  // namespace zlyme
