#include "moonlight_panel.h"

#include "os_status.h"
#include "present.h"

#include <unistd.h>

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
        if (job->mode == Mode::Discover) {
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
            const std::string bin = moonlight_bin();
            const char* args[] = {bin.c_str(), "--add-server", typed.c_str(), typed.c_str(), nullptr};
            const CommandResult added = run_bounded(args, 1500, 128, nullptr);
            if (!(complete(added) && added.status == 0))
                message_ = "Server was not saved";
            ready_ = false;
        }
        return true;
    }
    if (action == Action::Back) {
        if (mode_ == Mode::Apps || mode_ == Mode::Discover || mode_ == Mode::Pair) {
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
        else
            count = static_cast<int>(servers_.size()) + 3;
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
        return present_value_list(rows, "Enter this PIN on the host. Pairing stops after 30 seconds.");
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
            item.unavailable = true;
            rows.push_back(item);
        }
        return present_value_list(rows, "Confirm starts the supervised stream session.");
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
        discover.role = PresentRole::Option;
        discover.selected = row_ == static_cast<int>(servers_.size());
        rows.push_back(discover);
        PresentItem add;
        add.title = "Add server";
        add.detail = "Type a host address";
        add.role = PresentRole::Option;
        add.selected = row_ == static_cast<int>(servers_.size()) + 1;
        rows.push_back(add);
        PresentItem pair;
        pair.title = servers_.empty() ? "Standalone Moonlight" : "Pair server";
        pair.detail = servers_.empty() ? "Open the existing Moonlight UI" : "Show a pairing PIN";
        pair.role = PresentRole::Option;
        pair.selected = row_ == static_cast<int>(servers_.size()) + 2;
        rows.push_back(pair);
    }
    if (rows.empty()) {
        PresentItem item;
        item.title = "Servers";
        item.detail = message_.empty() ? "Reading" : message_;
        item.unavailable = true;
        rows.push_back(item);
    }
    return present_value_list(rows, message_.empty() ? "Confirm opens applications for this server." : message_);
}

#ifdef ZLYME_UI_HOST_TEST
std::string MoonlightPanel::host_state() const {
    if (keyboard_.active())
        return "keyboard";
    if (mode_ == Mode::Pair)
        return pin_.empty() ? "pairing" : "pin";
    if (mode_ == Mode::Apps)
        return apps_.empty() ? "apps-empty" : "apps";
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
