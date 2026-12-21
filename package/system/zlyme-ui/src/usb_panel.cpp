#include "usb_panel.h"

namespace zlyme {

UsbPanel::~UsbPanel() {
    if (thread_.joinable())
        thread_.join();
}

void UsbPanel::start(UsbAction action, const std::function<void()>& wake) {
    if (thread_.joinable())
        return;
    action_ = action;
    complete_.store(false);
    thread_ = std::thread([this, action, wake] {
        next_ = session_.run(action);
        complete_.store(true);
        wake();
    });
}

bool UsbPanel::pump(std::uint64_t now, const std::function<void()>& wake) {
    if (thread_.joinable() && complete_.load()) {
        thread_.join();
        const auto previous = view_.message;
        const auto outcome = view_.outcome;
        view_ = std::move(next_);
        if (action_ == UsbAction::Status && view_.message.empty()) {
            view_.message = previous;
            if (!previous.empty())
                view_.outcome = outcome;
        }
        refresh_ = now + 1000;
        if (exit_after_stop_ && action_ == UsbAction::Stop &&
            view_.outcome == UsbOutcome::Verified && !view_.requires_stop)
            exit_ = true;
        exit_after_stop_ = false;
        if (stop_pending_ && !exit_) {
            stop_pending_ = false;
            if (view_.requires_stop) {
                start(UsbAction::Stop, wake);
                return true;
            }
        }
        if (back_pending_) {
            back_pending_ = false;
            if (!exit_)
                input(Action::Back, wake);
        }
        return true;
    }
    if (first_ || (deadline() && now >= *deadline())) {
        first_ = false;
        start(UsbAction::Status, wake);
        return true;
    }
    return false;
}

std::optional<std::uint64_t> UsbPanel::deadline() const {
    if (!thread_.joinable() && (view_.state == UsbState::Waiting || view_.state == UsbState::Bound ||
                               (view_.state == UsbState::Unknown && view_.requires_stop)))
        return refresh_;
    return {};
}

void UsbPanel::input(Action action, const std::function<void()>& wake) {
    if (thread_.joinable()) {
        if (action == Action::Confirm && view_.requires_stop && action_ == UsbAction::Status)
            stop_pending_ = true;
        else if ((action == Action::Back || action == Action::Quit) && action_ != UsbAction::Stop)
            back_pending_ = true;
        return;
    }
    if (action == Action::Back || action == Action::Quit) {
        if (!view_.requires_stop)
            exit_ = true;
        else {
            exit_after_stop_ = true;
            start(UsbAction::Stop, wake);
        }
    } else if (action == Action::Confirm) {
        if (view_.requires_stop)
            start(UsbAction::Stop, wake);
        else if (view_.state == UsbState::Off)
            start(UsbAction::Start, wake);
        else if (view_.state == UsbState::Unknown)
            start(UsbAction::Status, wake);
    }
}

void UsbPanel::prompts(std::string* primary_key, std::string* primary, std::string* back) const {
    *primary_key = "";
    *primary = "";
    *back = view_.requires_stop ? "Stop" : "Back";
    if (thread_.joinable() && action_ != UsbAction::Status)
        return;
    if (view_.requires_stop) {
        *primary_key = "A";
        *primary = "Stop";
    } else if (view_.state == UsbState::Off) {
        *primary_key = "A";
        *primary = "Start";
    } else if (!view_.requires_stop && view_.state == UsbState::Unknown) {
        *primary_key = "A";
        *primary = "Refresh";
    }
}

std::string UsbPanel::markup() const {
    const auto row = [](const std::string& value, bool selected) {
        return std::string("<div class=\"row") + (selected ? " selected" : "") + "\">" + rml_text(value) +
               "</div>";
    };
    const char* state = "Unknown";
    switch (view_.state) {
    case UsbState::Off: state = "Off"; break;
    case UsbState::Waiting: state = "Waiting for a data cable"; break;
    case UsbState::Bound: state = "Bound"; break;
    case UsbState::Partial: state = "Cleanup incomplete"; break;
    case UsbState::Unknown: break;
    }
    const char* host = "unknown";
    switch (view_.host) {
    case UsbHost::Unbound: host = "unbound"; break;
    case UsbHost::NotConfigured: host = "not configured"; break;
    case UsbHost::Configured: host = "configured"; break;
    case UsbHost::Suspended: host = "suspended"; break;
    case UsbHost::Unknown: break;
    }
    const bool working = thread_.joinable() && action_ != UsbAction::Status;
    const bool start = !working && !view_.requires_stop && view_.state == UsbState::Off;
    const bool refresh = !working && !view_.requires_stop && view_.state == UsbState::Unknown;
    const bool stop = !working && view_.requires_stop;
    std::string result = row("Lower USB-C port", false);
    result += row(std::string("State · ") + state, false);
    result += row(std::string("Host · ") + host, false);
    if (working)
        result += row(action_ == UsbAction::Start ? "Starting" : "Stopping", true);
    else if (start)
        result += row("Start", true);
    else if (refresh)
        result += row("Refresh", true);
    else if (stop)
        result += row("Stop", true);
    if (!view_.message.empty())
        result += row(view_.message, false);
    for (std::size_t i = 0; i < view_.exports.size() && i < 3; ++i) {
        const auto& item = view_.exports[i];
        result += row(item.name + (item.access == UsbAccess::ReadOnly ? " · read only" : " · read/write"), false);
    }
    if (view_.exports_truncated || view_.volumes_skipped || view_.exports.size() > 3)
        result += row("Some volumes are not listed or not exported", false);
    if (!working && !view_.requires_stop && view_.state != UsbState::Off && view_.state != UsbState::Unknown)
        result += row("Another session owns this transfer", false);
    if (view_.state == UsbState::Partial)
        result += row("Cleanup is incomplete", false);
    return result;
}

} // namespace zlyme
