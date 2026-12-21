#include "overlays_panel.h"

#include "os_status.h"

#include <algorithm>
#include <sstream>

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

}  // namespace

OverlaysPanel::~OverlaysPanel() {
    if (thread_.joinable())
        thread_.join();
}

void OverlaysPanel::start(const std::function<void()>& wake, const std::vector<std::string>& args) {
    if (thread_.joinable())
        thread_.join();
    busy_ = true;
    complete_.store(false);
    thread_ = std::thread([this, args, wake] {
        const std::string bin = status_tool("zlyme-overlays");
        std::vector<const char*> argv{bin.c_str()};
        for (const auto& arg : args)
            argv.push_back(arg.c_str());
        argv.push_back(nullptr);
        const auto result = run_bounded(argv.data(), 20000, 64 * 1024);
        pending_ = (result.started && result.finished && result.status == 0 && !result.killed)
                       ? result.output
                       : std::string();
        complete_.store(true);
        wake();
    });
}

void OverlaysPanel::open(const std::function<void()>& wake) {
    exit_ = false;
    page_ = Page::Systems;
    row_ = 0;
    message_ = "Loading overlays";
    start(wake, {"systems"});
}

bool OverlaysPanel::pump(const std::function<void()>& wake) {
    (void)wake;
    if (!thread_.joinable() || !complete_.load())
        return false;
    thread_.join();
    busy_ = false;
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
        if (pending_.empty() && preview_.empty())
            message_ = "Preview failed";
        else
            message_.clear();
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
    if (busy_)
        return;
    if (action == Action::Back || action == Action::Menu) {
        if (page_ == Page::Systems || page_ == Page::Message) {
            exit_ = true;
            return;
        }
        if (page_ == Page::Preview || page_ == Page::Folders) {
            page_ = Page::Overlays;
            return;
        }
        page_ = Page::Systems;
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
        page_ = Page::Overlays;
        start(wake, {"list", system_});
    } else if (page_ == Page::Overlays) {
        chosen_ = paths_[static_cast<std::size_t>(row_)];
        preview_ = "/tmp/zlyme-overlay-preview.png";
        page_ = Page::Preview;
        start(wake, {"preview", chosen_, preview_});
    } else if (page_ == Page::Preview) {
        page_ = Page::Folders;
        start(wake, {"folders", system_});
    } else if (page_ == Page::Folders) {
        page_ = Page::Message;
        start(wake, {"install", chosen_, rows_[static_cast<std::size_t>(row_)]});
    } else if (page_ == Page::Message) {
        exit_ = true;
    }
}

std::string OverlaysPanel::markup() const {
    std::string body;
    if (busy_)
        body += "<div class=\"row\">Working</div>";
    if (!message_.empty())
        body += "<div class=\"row\">" + message_ + "</div>";
    if (page_ == Page::Preview && !busy_)
        body += "<div class=\"row selected\">Install this overlay</div>";
    const int count = static_cast<int>(rows_.size());
    for (int i = 0; i < count && i < 8; ++i) {
        body += std::string("<div class=\"row") + (i == row_ ? " selected" : "") + "\">" +
                rows_[static_cast<std::size_t>(i)] + "</div>";
    }
    return body;
}

}  // namespace zlyme
