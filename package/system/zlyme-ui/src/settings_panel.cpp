#include "settings_panel.h"

#include "present.h"

#include <algorithm>

namespace zlyme {
namespace {
SettingsSection category(int index) {
    switch (index) {
    case 4: return SettingsSection::Network;
    case 5: return SettingsSection::Audio;
    case 6: return SettingsSection::System;
    default: return SettingsSection::Update;
    }
}
} // namespace

SettingsPanel::~SettingsPanel() { stop(); }

void SettingsPanel::enter(int index) {
    if (category_ == index)
        return;
    leave();
    category_ = index;
    section_ = category(index);
    row_ = window_ = 0;
}

void SettingsPanel::leave() {
    if (category_ < 0)
        return;
    ++visit_;
    keyboard_.clear();
    pending_.secret.assign(pending_.secret.size(), '\0');
    pending_ = {};
    if (job_ && !job_->writing)
        cancel_.store(true);
    category_ = -1;
    choice_focus_ = false;
    parents_.clear();
    ready_ = false;
}

void SettingsPanel::stop() {
    if (job_ && !job_->writing)
        cancel_.store(true);
    if (thread_.joinable())
        thread_.join();
    job_.reset();
}

void SettingsPanel::start(SettingsAction action, const std::function<void()>& wake) {
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->writing = action.kind != SettingsActionKind::None && action.kind != SettingsActionKind::WifiScan &&
                   action.kind != SettingsActionKind::BluetoothScan;
    job_ = job;
    cancel_.store(false);
    ready_ = false;
    thread_ = std::thread([this, job, action = std::move(action), wake] {
        job->result = action.kind == SettingsActionKind::None
                          ? read_settings(action.section, &cancel_)
                          : apply_settings(action, &cancel_);
        job->done.store(true);
        wake();
    });
}

bool SettingsPanel::pump(const std::function<void()>& wake) {
    bool changed = false;
    if (job_ && job_->done.load()) {
        thread_.join();
        // OS state can change even after the user leaves this visit.
        changed = true;
        if (job_->visit == visit_ && category_ >= 0) {
            view_ = std::move(job_->result);
            ready_ = true;
            reveal();
        }
        job_.reset();
    }
    if (category_ >= 0 && !ready_ && !job_)
        start({SettingsActionKind::None, section_, {}}, wake);
    return changed;
}

void SettingsPanel::reveal() {
    row_ = std::clamp(row_, 0, std::max(0, static_cast<int>(view_.rows.size()) - 1));
    window_ = std::clamp(window_, std::max(0, row_ - 4), row_);
}

bool SettingsPanel::input(Action action, const std::function<void()>& wake) {
    if (category_ < 0)
        return false;
    if (keyboard_.active()) {
        const auto result = keyboard_.input(action);
        if (result == TextKeyboard::Result::Cancel) {
            pending_ = {};
            return true;
        }
        if (result != TextKeyboard::Result::Submit)
            return true;
        auto typed = keyboard_.finish();
        if (pending_.kind == SettingsActionKind::ProxySetHost ||
            pending_.kind == SettingsActionKind::ProxySetPort)
            pending_.value = typed;
        else
            pending_.secret = typed;
        typed.assign(typed.size(), '\0');
        start(pending_, wake);
        pending_.secret.assign(pending_.secret.size(), '\0');
        pending_ = {};
        return true;
    }
    if (action == Action::Back && !parents_.empty()) {
        if (job_ && !job_->writing)
            cancel_.store(true);
        section_ = parents_.back().first;
        row_ = parents_.back().second;
        parents_.pop_back();
        ++visit_;
        ready_ = false;
        return true;
    }
    if (action != Action::Up && action != Action::Down && action != Action::Confirm &&
        action != Action::Left && action != Action::Right)
        return false;
    if (!ready_ || view_.rows.empty())
        return true;
    if (action == Action::Left) {
        if (!choice_focus_)
            return false;
        choice_focus_ = false;
        return true;
    }
    if (action == Action::Right) {
        const auto kind = view_.rows[static_cast<std::size_t>(row_)].action.kind;
        choice_focus_ = kind != SettingsActionKind::None && kind != SettingsActionKind::UpdateCancel;
        return true;
    }
    if (action == Action::Up || action == Action::Down) {
        choice_focus_ = false;
        row_ += action == Action::Up ? -1 : 1;
        reveal();
        return true;
    }
    const auto selected = view_.rows[static_cast<std::size_t>(row_)].action;
    if (selected.kind == SettingsActionKind::Open) {
        parents_.emplace_back(section_, row_);
        section_ = selected.section;
        row_ = window_ = 0;
        ++visit_;
        ready_ = false;
    } else if (selected.kind == SettingsActionKind::WifiConnectSecret) {
        pending_ = selected;
        keyboard_.open("Wi-Fi passphrase", {}, true, false);
    } else if (selected.kind == SettingsActionKind::SshSet) {
        pending_ = selected;
        keyboard_.open("SSH password", {}, true, false);
    } else if (selected.kind == SettingsActionKind::SambaSet) {
        pending_ = selected;
        keyboard_.open("Samba password", {}, true, false);
    } else if (selected.kind == SettingsActionKind::ProxySetHost) {
        pending_ = selected;
        keyboard_.open("Proxy host", {}, false, true);
    } else if (selected.kind == SettingsActionKind::ProxySetPort) {
        pending_ = selected;
        keyboard_.open("Proxy port", {}, false, false);
    } else if (selected.kind != SettingsActionKind::None) {
        start(selected, wake);
    }
    return true;
}

std::string SettingsPanel::title() const {
    switch (section_) {
    case SettingsSection::Network: return "Network";
    case SettingsSection::WifiNetworks: return "Wi-Fi networks";
    case SettingsSection::WifiCountry: return "Wi-Fi country";
    case SettingsSection::Bluetooth: return "Bluetooth";
    case SettingsSection::Proxy: return "Proxy";
    case SettingsSection::SshAuth: return "SSH password";
    case SettingsSection::SambaAuth: return "Samba password";
    case SettingsSection::Syncthing: return "Syncthing";
    case SettingsSection::Audio: return "Audio";
    case SettingsSection::System: return "System";
    case SettingsSection::Timezone: return "Timezone";
    case SettingsSection::Update: return "Update";
    }
    return "Settings";
}

const char* action_id(SettingsActionKind kind) {
    switch (kind) {
    case SettingsActionKind::None: return "";
    case SettingsActionKind::Open: return "open";
    case SettingsActionKind::WifiScan: return "wifi-scan";
    case SettingsActionKind::WifiReconnect: return "wifi-reconnect";
    case SettingsActionKind::WifiDisconnect: return "wifi-disconnect";
    case SettingsActionKind::WifiSetCountry: return "wifi-country";
    case SettingsActionKind::WifiConnect: return "wifi-connect";
    case SettingsActionKind::WifiConnectSecret: return "wifi-connect-secret";
    case SettingsActionKind::BluetoothScan: return "bluetooth-scan";
    case SettingsActionKind::BluetoothPair: return "bluetooth-pair";
    case SettingsActionKind::BluetoothConnect: return "bluetooth-connect";
    case SettingsActionKind::BluetoothDisconnect: return "bluetooth-disconnect";
    case SettingsActionKind::AudioSetSink: return "audio-sink";
    case SettingsActionKind::SystemSetTimezone: return "timezone";
    case SettingsActionKind::ProxyEnable: return "proxy-enable";
    case SettingsActionKind::ProxyDisable: return "proxy-disable";
    case SettingsActionKind::ProxyProtocol: return "proxy-protocol";
    case SettingsActionKind::ProxySetHost: return "proxy-host";
    case SettingsActionKind::ProxySetPort: return "proxy-port";
    case SettingsActionKind::ProxyTest: return "proxy-test";
    case SettingsActionKind::SshSet: return "ssh-set";
    case SettingsActionKind::SshClear: return "ssh-clear";
    case SettingsActionKind::SambaSet: return "samba-set";
    case SettingsActionKind::SystemSetFlag: return "system-flag";
    case SettingsActionKind::UpdateCancel: return "update-cancel";
    }
    return "";
}

bool choice_page(SettingsSection section) {
    return section == SettingsSection::WifiNetworks || section == SettingsSection::WifiCountry ||
           section == SettingsSection::Timezone;
}

std::string SettingsPanel::markup() const {
    PresentView pane;
    pane.help = title();
    if (!ready_) {
        pane.notice = "Working";
        return present_markup(pane);
    }
    if (choice_page(section_)) {
        PresentItem option;
        option.title = title();
        option.role = PresentRole::Option;
        option.selected = false;
        option.action = "section";
        pane.options.push_back(option);
        for (int i = window_; i < static_cast<int>(view_.rows.size()) && i < window_ + 5; ++i) {
            const auto& row = view_.rows[static_cast<std::size_t>(i)];
            PresentItem choice;
            choice.title = row.title;
            choice.detail = row.detail;
            choice.action = action_id(row.action.kind);
            const bool blocked = row.action.kind == SettingsActionKind::None ||
                                 row.action.kind == SettingsActionKind::UpdateCancel;
            choice.role = blocked ? PresentRole::Status : PresentRole::Choice;
            choice.unavailable = blocked;
            choice.selected = i == row_ && !blocked;
            pane.choices.push_back(choice);
        }
    } else {
        for (int i = window_; i < static_cast<int>(view_.rows.size()) && i < window_ + 5; ++i) {
            const auto& row = view_.rows[static_cast<std::size_t>(i)];
            PresentItem option;
            option.title = row.title;
            option.detail = row.detail;
            option.action = action_id(row.action.kind);
            option.role = PresentRole::Option;
            option.selected = i == row_ && !choice_focus_;
            option.unavailable = row.action.kind == SettingsActionKind::None ||
                                 row.action.kind == SettingsActionKind::UpdateCancel;
            pane.options.push_back(option);
        }
        if (!view_.rows.empty()) {
            const auto& row = view_.rows[static_cast<std::size_t>(row_)];
            PresentItem choice;
            choice.title = row.action.kind == SettingsActionKind::None ? "Status" : "Apply";
            choice.detail = row.detail;
            choice.action = action_id(row.action.kind);
            choice.role = row.action.kind == SettingsActionKind::None ? PresentRole::Status : PresentRole::Choice;
            choice.selected = choice_focus_ && row.action.kind != SettingsActionKind::None &&
                              row.action.kind != SettingsActionKind::UpdateCancel;
            choice.unavailable = row.action.kind == SettingsActionKind::None ||
                                 row.action.kind == SettingsActionKind::UpdateCancel;
            pane.choices.push_back(choice);
            pane.help = row.detail;
        }
    }
    pane.notice = view_.message;
    return present_markup(pane);
}

} // namespace zlyme
