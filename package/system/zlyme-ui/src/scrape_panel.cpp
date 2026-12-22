#include "scrape_panel.h"

#include "os_status.h"
#include "present.h"

#include <cstdio>
#include <cstdlib>
#include <unistd.h>

namespace zlyme {
namespace {

std::string scrape_bin() {
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    if (root != nullptr && root[0] != '\0')
        return std::string(root) + "/zcrapegoat";
    return "/usr/lib/zlyme/zcrapegoat/zcrapegoat";
}

bool complete(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated && !result.io_error &&
           !result.wait_failed && !result.kill_failed;
}

}  // namespace

ScrapePanel::~ScrapePanel() { stop(); }

void ScrapePanel::enter() {
    leave();
    ++visit_;
    active_ = true;
    ready_ = false;
    pending_stop_ = false;
    pending_refresh_ = false;
    message_ = "Reading the scrape queue";
}

void ScrapePanel::leave() {
    cancel_.store(true);
    active_ = false;
}

void ScrapePanel::stop() {
    leave();
    cancel_.store(true);
    if (thread_.joinable())
        thread_.join();
    job_.reset();
    cancel_.store(false);
}

void ScrapePanel::start(const std::function<void()>& wake, bool stop_queue) {
    if (thread_.joinable()) {
        if (!job_ || !job_->done.load()) {
            if (stop_queue)
                pending_stop_ = true;
            else
                pending_refresh_ = true;
            return;
        }
        thread_.join();
        job_.reset();
    }
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job_ = job;
    cancel_.store(false);
    thread_ = std::thread([job, stop_queue, cancel = &cancel_, wake] {
        const std::string bin = scrape_bin();
        if (access(bin.c_str(), X_OK) != 0) {
            job->message = "ZcrapeGoat is unavailable";
            job->done.store(true);
            wake();
            return;
        }
        if (stop_queue) {
            const char* stop_args[] = {bin.c_str(), "--queue-stop", nullptr};
            const CommandResult stopped = run_bounded(stop_args, 1500, 128, cancel);
            if (!complete(stopped) || stopped.status != 0)
                job->message = "Queue stop was not confirmed";
        }
        const char* args[] = {bin.c_str(), "--queue-status", nullptr};
        const CommandResult result = run_bounded(args, 1500, 256, cancel);
        int running = 0;
        char extra = 0;
        const bool parsed = complete(result) && result.status == 0 &&
                            std::sscanf(result.output.c_str(),
                                        "running=%d\ntotal=%d\ndone=%d\nfailed=%d\npending=%d%c", &running,
                                        &job->total, &job->finished, &job->failed, &job->pending, &extra) >= 5;
        job->ok = parsed && (running == 0 || running == 1);
        job->running = running == 1;
        if (!job->ok && job->message.empty())
            job->message = complete(result) ? "Scrape queue status is unreadable" : "Scrape queue status failed";
        else if (job->ok && job->message.empty())
            job->message = job->running ? "Queue is running" : "Queue is idle";
        job->done.store(true);
        wake();
    });
}

bool ScrapePanel::pump(const std::function<void()>& wake) {
    if (!active_ && !thread_.joinable())
        return false;
    bool changed = false;
    if (job_ && job_->done.load() && thread_.joinable()) {
        thread_.join();
        if (active_ && job_->visit == visit_) {
            ready_ = job_->ok;
            running_ = job_->running;
            total_ = job_->total;
            finished_ = job_->finished;
            failed_ = job_->failed;
            pending_ = job_->pending;
            message_ = job_->message;
            changed = true;
        }
        job_.reset();
        cancel_.store(false);
    }
    if (active_ && !job_ && !thread_.joinable() && pending_stop_) {
        pending_stop_ = false;
        pending_refresh_ = false;
        start(wake, true);
    } else if (active_ && !job_ && !thread_.joinable() && (pending_refresh_ || !ready_)) {
        pending_refresh_ = false;
        start(wake, false);
    }
    return changed;
}

bool ScrapePanel::input(Action action, const std::function<void()>& wake) {
    if (!active_)
        return false;
    if (action == Action::Back) {
        leave();
        return true;
    }
    if (action == Action::Confirm) {
        ready_ = false;
        message_ = "Reading the scrape queue";
        start(wake, false);
        return true;
    }
    if (action == Action::Menu)
        return false;
    if (action == Action::Left || action == Action::Right) {
        if (!running_) {
            message_ = "No running queue to stop";
            return true;
        }
        ready_ = false;
        message_ = "Stopping the queue";
        start(wake, true);
        return true;
    }
    return action == Action::Up || action == Action::Down;
}

std::string ScrapePanel::markup() const {
    std::vector<PresentItem> rows;
    auto add = [&](const char* title, const std::string& detail, bool unavailable) {
        PresentItem item;
        item.title = title;
        item.detail = detail;
        item.role = PresentRole::Status;
        item.unavailable = unavailable;
        rows.push_back(item);
    };
    if (!ready_) {
        add("Queue", message_.empty() ? "Reading" : message_, true);
    } else {
        add("Queue", running_ ? "Running" : "Idle", false);
        add("Total", std::to_string(total_), false);
        add("Done", std::to_string(finished_), false);
        add("Failed", std::to_string(failed_), false);
        add("Pending", std::to_string(pending_), false);
    }
    std::string help = message_;
    if (message_.find("not confirmed") != std::string::npos)
        help = message_;
    else if (ready_ && running_)
        help = "Left or Right asks the queue to stop. Confirm reads again.";
    else if (ready_)
        help = "Confirm reads the queue again. This page does not start a download.";
    return present_value_list(rows, help);
}

#ifdef ZLYME_UI_HOST_TEST
std::string ScrapePanel::host_state() const {
    if (!ready_)
        return "pending";
    if (message_.find("unreadable") != std::string::npos || message_.find("failed") != std::string::npos ||
        message_.find("unavailable") != std::string::npos)
        return "failed";
    return running_ ? "running" : "idle";
}
#endif

}  // namespace zlyme
