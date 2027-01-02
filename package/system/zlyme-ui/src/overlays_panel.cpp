#include "overlays_panel.h"

#include "os_status.h"
#include "present.h"
#include "shell_model.h"

#include <SDL3_image/SDL_image.h>

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <sstream>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

std::vector<std::string> lines_of(const std::string& text) {
    std::vector<std::string> out;
    std::istringstream in(text);
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (!line.empty())
            out.push_back(line);
    }
    return out;
}

std::string label_of(const std::string& path) {
    const auto slash = path.find_last_of('/');
    std::string name = slash == std::string::npos ? path : path.substr(slash + 1);
    const auto dot = name.find_last_of('.');
    if (dot != std::string::npos)
        name.resize(dot);
    return name;
}

bool preview_ready(const std::string& path) {
    struct stat st {};
    if (path.empty() || lstat(path.c_str(), &st) != 0 || !S_ISREG(st.st_mode) || st.st_size < 8)
        return false;
    FILE* in = std::fopen(path.c_str(), "rb");
    if (in == nullptr)
        return false;
    unsigned char magic[4] = {};
    const bool read = std::fread(magic, 1, 4, in) == 4;
    std::fclose(in);
    if (!read)
        return false;
    const bool png = magic[0] == 0x89 && magic[1] == 'P' && magic[2] == 'N' && magic[3] == 'G';
    const bool jpeg = magic[0] == 0xff && magic[1] == 0xd8;
    if (!png && !jpeg)
        return false;
    SDL_Surface* surface = IMG_Load(path.c_str());
    if (surface == nullptr)
        return false;
    const bool sized = surface->w >= 1 && surface->h >= 1 && surface->w <= 4096 && surface->h <= 4096;
    SDL_DestroySurface(surface);
    return sized;
}

}  // namespace

OverlaysPanel::~OverlaysPanel() {
    if (thread_.joinable())
        thread_.join();
}

void OverlaysPanel::start(const std::function<void()>& wake, const std::vector<std::string>& args) {
    if (thread_.joinable())
        thread_.join();
    busy_ = true;
    cancel_.store(false);
    complete_.store(false);
    failed_ = false;
    killed_ = false;
    leave_on_cancel_ = false;
    thread_ = std::thread([this, args, wake] {
        const std::string bin = status_tool("zlyme-overlays");
        std::vector<const char*> argv{bin.c_str()};
        for (const auto& arg : args)
            argv.push_back(arg.c_str());
        argv.push_back(nullptr);
        // Catalogue and image downloads keep their own curl bounds.
        // This ceiling only stops a helper that ignores cancellation.
        const auto result = run_bounded(argv.data(), 200000, 64 * 1024, &cancel_);
        const bool ok = result.started && result.finished && result.status == 0 && !result.killed &&
                        !result.truncated && !result.io_error && !result.kill_failed && !result.wait_failed &&
                        !cancel_.load();
        pending_ = ok ? result.output : std::string();
        killed_ = result.killed && !cancel_.load();
        failed_ = !ok && !result.killed && !cancel_.load();
        complete_.store(true);
        wake();
    });
}

void OverlaysPanel::open(const std::function<void()>& wake) {
    exit_ = false;
    page_ = Page::Systems;
    pending_page_ = Page::Systems;
    row_ = 0;
    message_ = "Loading catalogue";
    start(wake, {"systems"});
}

bool OverlaysPanel::pump(const std::function<void()>& wake) {
    (void)wake;
    if (!thread_.joinable() || !complete_.load())
        return false;
    thread_.join();
    busy_ = false;
    if (cancel_.load()) {
        if (leave_on_cancel_)
            exit_ = true;
        else
            message_ = "Cancelled";
        row_ = rows_.empty() ? 0 : std::min(row_, static_cast<int>(rows_.size()) - 1);
        return true;
    }
    if (failed_ || killed_) {
        message_ = killed_ ? "Request stopped"
                 : page_ == Page::Systems && rows_.empty() ? "Catalogue unavailable"
                 : page_ == Page::Preview ? "Preview failed"
                 : page_ == Page::Message ? "Install failed"
                                          : "Request failed";
        return true;
    }
    page_ = pending_page_;
    if (page_ == Page::Systems) {
        rows_ = lines_of(pending_);
        message_ = rows_.empty() ? "Overlay catalogue unavailable" : std::string();
    } else if (page_ == Page::Overlays) {
        paths_ = lines_of(pending_);
        rows_.clear();
        for (const auto& path : paths_)
            rows_.push_back(label_of(path));
        message_ = rows_.empty() ? "No overlays for this system" : std::string();
    } else if (page_ == Page::Preview) {
        preview_ok_ = preview_ready(preview_);
        message_ = preview_ok_ ? std::string() : "Preview failed";
    } else if (page_ == Page::Folders) {
        rows_ = lines_of(pending_);
        message_ = rows_.empty() ? "No ROM folder for this system" : std::string();
    } else if (page_ == Page::Message) {
        message_ = pending_.empty() ? "Install failed" : pending_;
    }
    row_ = 0;
    return true;
}

void OverlaysPanel::input(Action action, const std::function<void()>& wake) {
    if (busy_) {
        if (action == Action::Up && row_ > 0)
            --row_;
        if (action == Action::Down && row_ + 1 < static_cast<int>(rows_.size()))
            ++row_;
        if (action == Action::Back || action == Action::Menu) {
            cancel_.store(true);
            message_ = "Cancelling";
            // Leave only when this job is the systems catalogue or a finished
            // install. A list, preview, or folder request keeps its page.
            if ((page_ == Page::Systems && pending_page_ == Page::Systems) || page_ == Page::Message)
                leave_on_cancel_ = true;
        }
        return;
    }
    if (action == Action::Back || action == Action::Menu) {
        if (page_ == Page::Systems || page_ == Page::Message) {
            exit_ = true;
            return;
        }
        if (page_ == Page::Preview || page_ == Page::Folders) {
            if (!preview_.empty())
                unlink(preview_.c_str());
            preview_.clear();
            preview_ok_ = false;
            page_ = Page::Overlays;
            return;
        }
        pending_page_ = Page::Systems;
        message_ = "Loading overlays";
        start(wake, {"systems"});
        return;
    }
    if (action == Action::Up && row_ > 0)
        --row_;
    if (action == Action::Down && row_ + 1 < static_cast<int>(rows_.size()))
        ++row_;
    if (action != Action::Confirm || rows_.empty())
        return;
    if (page_ == Page::Systems) {
        system_ = rows_[static_cast<std::size_t>(row_)];
        pending_page_ = Page::Overlays;
        message_ = "Loading overlays";
        start(wake, {"list", system_});
    } else if (page_ == Page::Overlays) {
        chosen_ = paths_[static_cast<std::size_t>(row_)];
        preview_ok_ = false;
        {
            const auto dot = chosen_.find_last_of('.');
            const std::string ext = dot == std::string::npos ? "png" : chosen_.substr(dot + 1);
            std::string dir = "/tmp";
#ifdef ZLYME_UI_HOST_TEST
            if (const char* env = std::getenv("ZLYME_OVERLAY_PREVIEW_DIR")) {
                if (env[0] != '\0')
                    dir = env;
            }
#endif
            preview_ = dir + "/zlyme-overlay-preview-" + std::to_string(row_) + "." + ext;
        }
        unlink(preview_.c_str());
        pending_page_ = Page::Preview;
        message_ = "Loading preview";
        start(wake, {"preview", chosen_, preview_});
    } else if (page_ == Page::Preview) {
        if (!preview_ok_)
            return;
        pending_page_ = Page::Folders;
        message_ = "Loading folders";
        start(wake, {"folders", system_});
    } else if (page_ == Page::Folders) {
        pending_page_ = Page::Message;
        message_ = "Installing";
        start(wake, {"install", chosen_, rows_[static_cast<std::size_t>(row_)]});
    } else if (page_ == Page::Message) {
        exit_ = true;
    }
}

std::string OverlaysPanel::markup() const {
    std::vector<PresentItem> rows;
    if (busy_) {
        PresentItem item;
        item.title = message_.empty() ? "Loading" : message_;
        item.role = PresentRole::Nav;
        rows.push_back(item);
    }
    if (!message_.empty()) {
        PresentItem item;
        item.title = message_;
        item.role = PresentRole::Nav;
        rows.push_back(item);
    }
    if (page_ == Page::Preview && !busy_ && preview_ok_) {
        PresentItem item;
        item.title = "Install this overlay";
        item.role = PresentRole::Nav;
        item.selected = true;
        rows.push_back(item);
    }
    const int count = static_cast<int>(rows_.size());
    const int visible = visible_rows(Screen::Overlays);
    int window = present_window(row_, count, visible);
    for (int i = window; i < count && i < window + visible; ++i) {
        PresentItem item;
        item.title = rows_[static_cast<std::size_t>(i)];
        item.role = PresentRole::Nav;
        item.selected = page_ != Page::Preview && i == row_;
        rows.push_back(item);
    }
    return present_value_list(rows, "");
}

#ifdef ZLYME_UI_HOST_TEST
std::string OverlaysPanel::host_state() const {
    if (busy_)
        return "busy";
    switch (page_) {
    case Page::Systems: return "catalogue";
    case Page::Overlays: return "list";
    case Page::Preview: return preview_ok_ ? "preview" : "preview-failed";
    case Page::Folders: return "destination";
    case Page::Message: return "installed";
    }
    return "unknown";
}
#endif

}  // namespace zlyme
