#include "moonlight_panel.h"

#include "os_status.h"
#include "present.h"

#include <cstdlib>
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

}  // namespace

MoonlightPanel::~MoonlightPanel() { stop(); }

void MoonlightPanel::enter() {
    leave();
    ++visit_;
    active_ = true;
    fallback_ = false;
    ready_ = false;
    list_ok_ = false;
    selecting_ = false;
    row_ = 0;
    servers_.clear();
    selected_host_.clear();
    message_ = "Reading saved servers";
}

void MoonlightPanel::leave() { active_ = false; }

void MoonlightPanel::stop() {
    leave();
    if (thread_.joinable())
        thread_.join();
    job_.reset();
}

bool MoonlightPanel::pump(const std::function<void()>& wake) {
    if (!active_ && !thread_.joinable())
        return false;
    bool changed = false;
    if (job_ && job_->done.load() && thread_.joinable()) {
        thread_.join();
        if (active_ && job_->visit == visit_) {
            if (job_->selecting) {
                selecting_ = false;
                if (job_->ok) {
                    selected_host_ = job_->host;
                    fallback_ = true;
                } else {
                    message_ = "Server was not selected";
                }
            } else {
                ready_ = true;
                list_ok_ = job_->ok;
                servers_ = job_->ok ? job_->lines : std::vector<std::string>{};
                message_ = job_->message;
            }
            changed = true;
        }
        job_.reset();
    }
    if (active_ && selecting_ && !thread_.joinable()) {
        auto job = std::make_shared<Job>();
        job->visit = visit_;
        job->selecting = true;
        job->host = selected_host_;
        job_ = job;
        thread_ = std::thread([job, wake] {
            const std::string bin = moonlight_bin();
            const char* args[] = {bin.c_str(), "--select-server", job->host.c_str(), nullptr};
            const CommandResult result = run_bounded(args, 1500, 128, nullptr);
            job->ok = complete(result) && result.status == 0;
            job->done.store(true);
            wake();
        });
    } else if (active_ && !ready_ && !thread_.joinable()) {
        auto job = std::make_shared<Job>();
        job->visit = visit_;
        job_ = job;
        thread_ = std::thread([job, wake] {
            const std::string bin = moonlight_bin();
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
            job->done.store(true);
            wake();
        });
    }
    return changed;
}

bool MoonlightPanel::input(Action action, const std::function<void()>& wake) {
    if (!active_)
        return false;
    if (action == Action::Back) {
        leave();
        return true;
    }
    if (action == Action::Menu)
        return false;
    const int extra = list_ok_ ? 1 : 0;
    if ((action == Action::Up || action == Action::Down) && ready_) {
        const int count = static_cast<int>(servers_.size()) + extra;
        if (count > 0)
            row_ = (row_ + (action == Action::Down ? 1 : count - 1)) % count;
        return true;
    }
    if (action == Action::Confirm) {
        if (!ready_ || selecting_)
            return true;
        if (!list_ok_)
            return true;
        if (servers_.empty() || row_ == static_cast<int>(servers_.size())) {
            fallback_ = true;
            return true;
        }
        if (row_ >= 0 && static_cast<std::size_t>(row_) < servers_.size()) {
            const std::string& line = servers_[static_cast<std::size_t>(row_)];
            const auto tab = line.find('\t');
            selected_host_ = tab == std::string::npos ? line : line.substr(tab + 1);
            selecting_ = true;
            pump(wake);
        }
        return true;
    }
    return action == Action::Left || action == Action::Right;
}

std::string MoonlightPanel::markup() const {
    std::vector<PresentItem> rows;
    for (int i = 0; i < static_cast<int>(servers_.size()); ++i) {
        PresentItem item;
        const std::string& line = servers_[static_cast<std::size_t>(i)];
        const auto tab = line.find('\t');
        item.title = tab == std::string::npos ? "Server" : line.substr(0, tab);
        item.detail = tab == std::string::npos ? line : line.substr(tab + 1);
        item.role = PresentRole::Status;
        item.selected = i == row_;
        rows.push_back(item);
    }
    if (ready_ && list_ok_) {
        PresentItem item;
        item.title = servers_.empty() ? "Add server" : "Pair server";
        item.detail = "Open the existing Moonlight UI";
        item.role = PresentRole::Option;
        item.selected = row_ == static_cast<int>(servers_.size());
        rows.push_back(item);
    }
    if (rows.empty()) {
        PresentItem item;
        item.title = "Servers";
        item.detail = message_.empty() ? "Reading" : message_;
        item.unavailable = true;
        rows.push_back(item);
    }
    return present_value_list(rows, servers_.empty() ? "Add or pair a server in the existing Moonlight UI."
                                                     : "Confirm selects this server, then opens pairing and streaming.");
}

#ifdef ZLYME_UI_HOST_TEST
std::string MoonlightPanel::host_state() const {
    if (!ready_)
        return "pending";
    if (servers_.empty())
        return "empty";
    return "servers";
}
#endif

}  // namespace zlyme
