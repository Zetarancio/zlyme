#include "moonlight_panel.h"

#include "os_status.h"
#include "present.h"

#include <cstdlib>
#include <sstream>

namespace zlyme {

void MoonlightPanel::enter() {
    active_ = true;
    fallback_ = false;
    row_ = 0;
    servers_.clear();
    message_.clear();
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    const std::string bin = root && root[0] ? std::string(root) + "/zlyme-moonlight-ui"
                                            : "/usr/lib/zlyme/moonlight/zlyme-moonlight-ui";
    const char* args[] = {bin.c_str(), "--list-servers", nullptr};
    const CommandResult result = run_bounded(args, 1500, 2048, nullptr);
    if (!result.started || !result.finished || result.killed || result.truncated || result.io_error ||
        result.wait_failed || result.kill_failed || result.status != 0) {
        message_ = "Moonlight server list is unavailable";
        return;
    }
    std::istringstream in(result.output);
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty())
            servers_.push_back(line);
    }
    if (servers_.empty())
        message_ = "No saved Moonlight server";
}

void MoonlightPanel::leave() { active_ = false; }

bool MoonlightPanel::input(Action action) {
    if (!active_)
        return false;
    if (action == Action::Back) {
        leave();
        return true;
    }
    if (action == Action::Menu)
        return false;
    if ((action == Action::Up || action == Action::Down) && !servers_.empty()) {
        const int count = static_cast<int>(servers_.size());
        row_ = (row_ + (action == Action::Down ? 1 : count - 1)) % count;
        return true;
    }
    if (action == Action::Confirm) {
        fallback_ = true;
        return true;
    }
    return action == Action::Left || action == Action::Right;
}

std::string MoonlightPanel::markup() const {
    std::vector<PresentItem> rows;
    for (int i = 0; i < static_cast<int>(servers_.size()); ++i) {
        PresentItem item;
        item.title = "Server";
        item.detail = servers_[static_cast<std::size_t>(i)];
        item.role = PresentRole::Status;
        item.selected = i == row_;
        rows.push_back(item);
    }
    if (rows.empty()) {
        PresentItem item;
        item.title = "Servers";
        item.detail = message_.empty() ? "None" : message_;
        item.unavailable = true;
        rows.push_back(item);
    }
    return present_value_list(rows, "Confirm opens the existing Moonlight UI. Pairing and streaming stay there.");
}

}  // namespace zlyme
