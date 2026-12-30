#include "scrape_panel.h"

#include "os_status.h"
#include "present.h"
#include "shell_model.h"

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <fcntl.h>
#include <sstream>
#include <sys/file.h>
#include <unistd.h>

namespace zlyme {
namespace {

std::string scrape_bin() {
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    if (root != nullptr && root[0] != '\0')
        return std::string(root) + "/zcrapegoat";
    return "/usr/lib/zlyme/zcrapegoat/zcrapegoat";
}

void ensure_catalog() {
    if (std::getenv("SCRAPEGOAT_SYSTEMS_JSON") != nullptr)
        return;
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    const std::string catalog = root && root[0]
                                    ? std::string(root) + "/systems.json"
                                    : "/usr/lib/zlyme/zcrapegoat/resources/systems.json";
    if (access(catalog.c_str(), R_OK) == 0)
        setenv("SCRAPEGOAT_SYSTEMS_JSON", catalog.c_str(), 0);
}

bool complete(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated && !result.io_error &&
           !result.wait_failed && !result.kill_failed;
}

bool field_int(const std::string& text, const char* key, int* value) {
    const std::string prefix = std::string(key) + "=";
    const auto at = text.find(prefix);
    if (at == std::string::npos || (at != 0 && text[at - 1] != '\n'))
        return false;
    const auto start = at + prefix.size();
    const auto end = text.find('\n', start);
    const std::string digits = text.substr(start, end == std::string::npos ? std::string::npos : end - start);
    if (digits.empty() || digits.size() > 6)
        return false;
    int number = 0;
    for (char ch : digits) {
        if (ch < '0' || ch > '9')
            return false;
        number = number * 10 + (ch - '0');
    }
    *value = number;
    return true;
}

bool field_text(const std::string& text, const char* key, std::string* value) {
    const std::string prefix = std::string(key) + "=";
    const auto at = text.find(prefix);
    if (at == std::string::npos || (at != 0 && text[at - 1] != '\n'))
        return false;
    const auto start = at + prefix.size();
    const auto end = text.find('\n', start);
    *value = text.substr(start, end == std::string::npos ? std::string::npos : end - start);
    return !value->empty();
}

}  // namespace

bool scrape_queue_running() {
    const char* path = "/storage/.config/ZcrapeGoat/daemon/daemon.lock";
#ifdef ZLYME_UI_HOST_TEST
    if (const char* env = std::getenv("ZLYME_UI_SCRAPE_LOCK"))
        path = env;
#endif
    const int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0)
        return false;
    const bool held = flock(fd, LOCK_SH | LOCK_NB) != 0 && errno == EWOULDBLOCK;
    close(fd);
    return held;
}

ScrapePanel::~ScrapePanel() { stop(); }

void ScrapePanel::enter() {
    leave();
    ++visit_;
    active_ = true;
    fallback_ = false;
    pending_stop_ = false;
    pending_refresh_ = false;
    step_ = Step::Root;
    row_ = 0;
    ready_ = false;
    settled_ = false;
    stop_requested_ = false;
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

void ScrapePanel::start(const std::function<void()>& wake, JobKind kind) {
    if (thread_.joinable()) {
        if (!job_ || !job_->done.load()) {
            if (kind == JobKind::Stop)
                pending_stop_ = true;
            else
                pending_refresh_ = true;
            pending_kind_ = kind;
            return;
        }
        thread_.join();
        job_.reset();
    }
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->kind = kind;
    job_ = job;
    cancel_.store(false);
    job->library = library_;
    job->console = console_;
    job->mode = mode_;
    job->volume = kind == JobKind::Start ? prepared_volume_ : volume_;
    job->force = force_;
    const std::string library = job->library;
    const std::string console = job->console;
    const std::string mode = job->mode;
    const std::string volume = job->volume;
    const bool force = job->force;
    const bool replace = replace_;
    const std::string identity = identity_;
    const std::string reviewed = reviewed_identity_;
    thread_ = std::thread([job, library, console, mode, volume, force, replace, identity, reviewed, cancel = &cancel_,
                           wake] {
        const std::string bin = scrape_bin();
        ensure_catalog();
        if (access(bin.c_str(), X_OK) != 0) {
            job->message = "ZcrapeGoat is unavailable";
            job->done.store(true);
            wake();
            return;
        }
        if (job->kind == JobKind::Stop) {
            const char* stop_args[] = {bin.c_str(), "--queue-stop", nullptr};
            const CommandResult stopped = run_bounded(stop_args, 1500, 128, cancel);
            job->requested = complete(stopped) && stopped.status == 0 &&
                             stopped.output.find("requested=1") != std::string::npos;
            if (!job->requested)
                job->message = "Queue stop was not confirmed";
        }
        if (job->kind == JobKind::Libraries) {
            const char* args[] = {bin.c_str(), "--libraries", nullptr};
            const CommandResult result = run_bounded(args, 1500, 2048, cancel);
            job->ok = complete(result) && result.status == 0;
            if (job->ok) {
                std::istringstream in(result.output);
                std::string line;
                while (std::getline(in, line)) {
                    if (!line.empty())
                        job->lines.push_back(line);
                }
            }
            if (!job->ok)
                job->message = "Library list failed";
            else if (job->lines.empty())
                job->message = "No published library";
        } else if (job->kind == JobKind::Consoles) {
            const char* args[] = {bin.c_str(), "--consoles", library.c_str(), nullptr};
            const CommandResult result = run_bounded(args, 1500, 4096, cancel);
            job->ok = complete(result) && result.status == 0;
            if (job->ok) {
                std::istringstream in(result.output);
                std::string line;
                while (std::getline(in, line)) {
                    if (!line.empty())
                        job->lines.push_back(line);
                }
            }
            if (!job->ok)
                job->message = "Console list failed";
        } else if (job->kind == JobKind::Prepare) {
            const char* flag = force ? "1" : "0";
            const char* replace_flag = replace ? "1" : "0";
            const char* args[] = {bin.c_str(), "--queue-prepare", library.c_str(), console.c_str(),
                                  mode.c_str(), flag, volume.c_str(), replace_flag, reviewed.c_str(), nullptr};
            const CommandResult result = run_bounded(args, 4000, 256, cancel);
            job->action_ok = complete(result) && result.status == 0 &&
                             field_int(result.output, "total", &job->prepared_total) &&
                             field_text(result.output, "identity", &job->identity);
            job->ok = job->action_ok;
            job->message = job->action_ok ? "Queue prepared. Select Start to run it." : "Queue was not prepared";
        } else if (job->kind == JobKind::Start) {
            const char* args[] = {bin.c_str(), "--queue-start", identity.c_str(), volume.c_str(), nullptr};
            const CommandResult result = run_bounded(args, 4000, 128, cancel);
            job->action_ok = complete(result) && result.status == 0 && result.output.find("started=1") != std::string::npos;
            job->message = job->action_ok ? "Queue start requested" : "Queue did not start";
        } else if (job->kind == JobKind::Restore) {
            const char* args[] = {bin.c_str(), "--queue-restore", nullptr};
            const CommandResult result = run_bounded(args, 1500, 256, cancel);
            job->action_ok = complete(result) && result.status == 0 &&
                             result.output.find("restored=1") != std::string::npos;
            job->message = job->action_ok ? "Saved queue restored" : "Saved queue was not restored";
        } else if (job->kind == JobKind::Settings) {
            const char* args[] = {bin.c_str(), "--settings-status", nullptr};
            const CommandResult result = run_bounded(args, 1500, 512, cancel);
            job->ok = complete(result) && result.status == 0;
            if (job->ok)
                job->message = result.output;
            else
                job->message = "Scraper settings are unavailable";
        } else if (job->kind == JobKind::Items) {
            const char* args[] = {bin.c_str(), "--queue-items", nullptr};
            const CommandResult result = run_bounded(args, 1500, 4096, cancel);
            job->ok = complete(result) && result.status == 0;
            std::istringstream in(result.output);
            std::string line;
            while (std::getline(in, line)) {
                if (!line.empty())
                    job->lines.push_back(line);
            }
        }
        const char* args[] = {bin.c_str(), "--queue-status", nullptr};
        const CommandResult result = run_bounded(args, 1500, 512, cancel);
        int running = 0;
        const bool parsed = complete(result) &&
                            field_text(result.output, "state", &job->state) &&
                            field_text(result.output, "owner", &job->owner) &&
                            field_text(result.output, "identity", &job->identity) &&
                            field_int(result.output, "running", &running) &&
                            field_int(result.output, "total", &job->total) &&
                            field_int(result.output, "done", &job->finished) &&
                            field_int(result.output, "failed", &job->failed) &&
                            field_int(result.output, "pending", &job->pending) &&
                            field_int(result.output, "skipped", &job->skipped) &&
                            (running == 0 || running == 1) &&
                            job->total == job->finished + job->failed + job->pending + job->skipped;
        const bool valid = parsed && result.status == 0 && (job->state == "ok" || job->state == "empty") &&
                           (job->owner == "running" || job->owner == "idle");
        job->settled = complete(result);
        if (job->kind == JobKind::Status || job->kind == JobKind::Stop || job->kind == JobKind::Start ||
            job->kind == JobKind::Restore || job->kind == JobKind::Settings)
            job->ok = valid;
        job->running = valid && running == 1;
        if (!valid && job->message.empty())
            job->message = job->state.empty() ? "Scrape queue status failed" : "Scrape queue is " + job->state;
        else if (valid && job->message.empty())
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
            if ((job_->kind == JobKind::Libraries || job_->kind == JobKind::Consoles || job_->kind == JobKind::Items) &&
                job_->ok)
                choices_ = job_->lines;
            settled_ = job_->settled || job_->kind == JobKind::Libraries || job_->kind == JobKind::Consoles ||
                       job_->kind == JobKind::Prepare;
            ready_ = job_->ok || job_->kind == JobKind::Libraries || job_->kind == JobKind::Consoles;
            running_ = job_->running;
            total_ = job_->total;
            finished_ = job_->finished;
            failed_ = job_->failed;
            pending_ = job_->pending;
            skipped_ = job_->skipped;
            state_ = job_->state;
            owner_ = job_->owner;
            if (job_->kind == JobKind::Stop)
                stop_requested_ = job_->requested;
            if (job_->kind == JobKind::Prepare && job_->action_ok) {
                prepared_total_ = job_->prepared_total;
                identity_ = job_->identity;
                prepared_library_ = job_->library;
                prepared_console_ = job_->console;
                prepared_mode_ = job_->mode;
                prepared_volume_ = job_->volume;
                prepared_force_ = job_->force;
                step_ = Step::Review;
                row_ = 5;
            }
            if (job_->kind == JobKind::Status && !job_->identity.empty())
                identity_ = job_->identity;
            if (job_->kind == JobKind::Start && job_->action_ok)
                step_ = Step::Progress;
            message_ = job_->message;
            changed = true;
        }
        job_.reset();
        cancel_.store(false);
    }
    if (active_ && !job_ && !thread_.joinable() && pending_stop_) {
        pending_stop_ = false;
        pending_refresh_ = false;
        start(wake, JobKind::Stop);
    } else if (active_ && !job_ && !thread_.joinable() && pending_refresh_) {
        pending_refresh_ = false;
        start(wake, pending_kind_);
    } else if (active_ && !job_ && !thread_.joinable() && !settled_) {
        start(wake, JobKind::Status);
    } else if (active_ && step_ == Step::Progress && !job_ && !thread_.joinable() &&
               std::chrono::steady_clock::now() - progress_at_ >= std::chrono::seconds(1)) {
        progress_at_ = std::chrono::steady_clock::now();
        start(wake, JobKind::Items);
    }
    return changed;
}

bool ScrapePanel::input(Action action, const std::function<void()>& wake) {
    if (!active_)
        return false;
    if (action == Action::Menu)
        return false;
    if (action == Action::Back) {
        if (step_ == Step::StopAsk) {
            step_ = Step::Root;
            row_ = 0;
            return true;
        }
        if (step_ != Step::Root) {
            ++visit_;
            step_ = Step::Root;
            row_ = 0;
            return true;
        }
        leave();
        return true;
    }
    if (step_ == Step::ReplaceAsk) {
        if (action == Action::Confirm) {
            replace_ = true;
            start(wake, JobKind::Prepare);
        }
        return true;
    }
    if (step_ == Step::StopAsk) {
        if (action == Action::Confirm) {
            step_ = Step::Progress;
            ready_ = false;
            message_ = "Requesting queue stop";
            start(wake, JobKind::Stop);
        }
        return true;
    }
    if (action == Action::Up || action == Action::Down) {
        const int count = step_ == Step::Root ? 6
                          : step_ == Step::Review ? 6
                          : step_ == Step::Mode ? 2
                          : step_ == Step::Progress ? 5 + static_cast<int>(choices_.size())
                          : static_cast<int>(choices_.size());
        if (count > 0)
            row_ = (row_ + (action == Action::Down ? 1 : count - 1)) % count;
        return true;
    }
    if (step_ == Step::Mode && (action == Action::Left || action == Action::Right)) {
        if (row_ == 0)
            mode_ = mode_ == "artwork" ? "manual" : mode_ == "manual" ? "cheat" : "artwork";
        else
            force_ = !force_;
        choices_ = {mode_ == "manual" ? "Manuals" : mode_ == "cheat" ? "Cheats" : "Artwork", force_ ? "Overwrite" : "Skip"};
        return true;
    }
    if (action != Action::Confirm)
        return action == Action::Left || action == Action::Right;
    if (step_ == Step::Root) {
        if (row_ == 0) {
            ready_ = false;
            start(wake, JobKind::Status);
        } else if (row_ == 1) {
            step_ = Step::Libraries;
            row_ = 0;
            choices_.clear();
            start(wake, JobKind::Libraries);
        } else if (row_ == 2) {
            if (!running_ || owner_ != "running") {
                message_ = "No verified running queue to stop";
                return true;
            }
            step_ = Step::StopAsk;
        } else if (row_ == 3) {
            ready_ = false;
            start(wake, JobKind::Restore);
        } else if (row_ == 4) {
            ready_ = false;
            start(wake, JobKind::Settings);
        } else {
            fallback_ = true;
        }
        return true;
    }
    if (step_ == Step::Libraries && row_ >= 0 && static_cast<std::size_t>(row_) < choices_.size()) {
        {
            const std::string& line = choices_[static_cast<std::size_t>(row_)];
            const auto tab = line.find('\t');
            library_ = tab == std::string::npos ? line : line.substr(0, tab);
            volume_ = tab == std::string::npos ? std::string() : line.substr(tab + 1);
        }
        step_ = Step::Consoles;
        row_ = 0;
        choices_.clear();
        start(wake, JobKind::Consoles);
        return true;
    }
    if (step_ == Step::Consoles && row_ >= 0 && static_cast<std::size_t>(row_) < choices_.size()) {
        const std::string& line = choices_[static_cast<std::size_t>(row_)];
        const auto tab = line.find('\t');
        console_ = tab == std::string::npos ? line : line.substr(tab + 1);
        step_ = Step::Mode;
        row_ = 0;
        choices_ = {"Artwork", "Skip"};
        return true;
    }
    if (step_ == Step::Mode) {
        if (pending_ > 0) {
            reviewed_identity_ = identity_;
            step_ = Step::ReplaceAsk;
            return true;
        }
        replace_ = false;
        start(wake, JobKind::Prepare);
        return true;
    }
    if (step_ == Step::Review) {
        if (row_ != 5)
            return true;
        ready_ = false;
        message_ = "Starting the queue";
        start(wake, JobKind::Start);
        return true;
    }
    if (step_ == Step::Progress) {
        start(wake, JobKind::Items);
        return true;
    }
    return true;
}

std::string ScrapePanel::markup() const {
    std::vector<PresentItem> rows;
    auto add = [&](const std::string& title, const std::string& detail, bool unavailable) {
        PresentItem item;
        item.title = title;
        item.detail = detail;
        item.role = PresentRole::Status;
        item.unavailable = unavailable;
        item.selected = static_cast<int>(rows.size()) == row_;
        rows.push_back(item);
    };
    auto nav = [&](const std::string& title, bool unavailable) {
        PresentItem item;
        item.title = title;
        item.role = PresentRole::Nav;
        item.unavailable = unavailable;
        item.selected = static_cast<int>(rows.size()) == row_;
        rows.push_back(item);
    };
    if (step_ == Step::Root) {
        const char* queue = !settled_ ? "Reading" : !ready_ ? "Unavailable" : running_ ? "Running" : "Idle";
        add("Queue", queue, !ready_);
        nav("Scrape", false);
        nav("Stop", !running_);
        nav("Restore", false);
        nav("Settings", false);
        nav("Fallback", false);
        if (ready_) {
            add("Total", std::to_string(total_), false);
            add("Skipped", std::to_string(skipped_), false);
        }
    } else if (step_ == Step::StopAsk) {
        nav("Stop queue", false);
        nav("Cancel", false);
    } else if (step_ == Step::ReplaceAsk) {
        nav("Replace queue", false);
    } else if (step_ == Step::Review) {
        add("Library", prepared_library_, false);
        const auto slash = prepared_console_.find_last_of('/');
        add("System", slash == std::string::npos ? prepared_console_ : prepared_console_.substr(slash + 1), false);
        add("Content", prepared_mode_ == "manual" ? "Manuals" : prepared_mode_ == "cheat" ? "Cheats" : "Artwork", false);
        add("Existing", prepared_force_ ? "Overwrite" : "Skip", false);
        add("Queued", std::to_string(prepared_total_), false);
        add("Start", "Start queue", false);
    } else if (step_ == Step::Progress) {
        add("Owner", owner_.empty() ? "unknown" : owner_, owner_ != "running" && owner_ != "idle");
        add("Done", std::to_string(finished_), false);
        add("Failed", std::to_string(failed_), false);
        add("Pending", std::to_string(pending_), false);
        add("Skipped", std::to_string(skipped_), false);
        for (const auto& line : choices_)
            add("Item", line, false);
    } else {
        for (const auto& line : choices_) {
            std::string shown = line;
            const auto tab = shown.find('\t');
            if (tab != std::string::npos)
                shown = shown.substr(0, tab);
            const auto slash = shown.find_last_of('/');
            if (slash != std::string::npos)
                shown = shown.substr(slash + 1);
            PresentItem item;
            item.title = step_ == Step::Libraries ? "Library"
                         : step_ == Step::Mode ? (shown == "Skip" || shown == "Overwrite" ? "Existing" : "Content")
                                               : "System";
            item.detail = shown;
            item.role = step_ == Step::Mode ? PresentRole::Choice : PresentRole::Status;
            item.selected = static_cast<int>(rows.size()) == row_;
            rows.push_back(item);
            continue;
        }
        if (choices_.empty())
            add("List", message_.empty() ? "Reading" : message_, true);
    }
    std::string help = message_;
    if (step_ == Step::StopAsk)
        help = "Confirm requests a stop. This does not claim the queue has stopped.";
    else if (step_ == Step::ReplaceAsk)
        help = "Replace queue discards unfinished work.";
    else if (stop_requested_ && running_)
        help = "Stop requested. The queue is still running.";
    else if (step_ == Step::Root && message_.empty() && row_ == 3)
        help = "Restore reloads a saved queue. It does not start workers.";
    else if (step_ == Step::Root && message_.empty() && row_ == 4)
        help = "Settings reports saved account and artwork status. Secrets are not shown.";
    else if (step_ == Step::Root && message_.empty())
        help = "Start scrape stays in ZlymeUI. Standalone scraper is a temporary fallback.";
    return present_value_list(present_slice(rows, row_, visible_rows(Screen::Scrape)), help);
}

#ifdef ZLYME_UI_HOST_TEST
std::string ScrapePanel::host_state() const {
    if (!settled_ && step_ == Step::Root)
        return "pending";
    if (settled_ && !ready_ && step_ == Step::Root)
        return "failed";
    if (step_ == Step::StopAsk)
        return "stop-ask";
    if (step_ == Step::ReplaceAsk)
        return "replace";
    if (step_ == Step::Review)
        return prepared_force_ ? "overwrite" : "skip";
    if (step_ == Step::Libraries)
        return choices_.empty() ? "pending" : "libraries";
    if (step_ == Step::Consoles)
        return choices_.empty() ? "pending" : "consoles";
    if (step_ == Step::Mode)
        return "mode";
    if (step_ == Step::Progress)
        return running_ ? "running" : "progress";
    if (!ready_)
        return "pending";
    if (state_ != "ok" && state_ != "empty" && !state_.empty())
        return "failed";
    return running_ ? "running" : "idle";
}
#endif

}  // namespace zlyme
