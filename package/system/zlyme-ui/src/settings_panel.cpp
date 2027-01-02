#include "settings_panel.h"

#include "present.h"

#include <algorithm>
#include <cstdlib>
#include <fstream>
#include <string>

namespace zlyme {
namespace {
SettingsSection category(int index) {
    switch (index) {
    case 0: return SettingsSection::Network;
    case 1: return SettingsSection::Games;
    case 3: return SettingsSection::System;
    case 4: return SettingsSection::Update;
    default: return SettingsSection::Network;
    }
}

void restore_drafts(SettingsResult* view, std::vector<int>* drafts) {
    if (view == nullptr || drafts == nullptr)
        return;
    for (std::size_t i = 0; i < view->rows.size(); ++i) {
        auto& row = view->rows[i];
        if (row.form != SettingsForm::Value)
            continue;
        if (row.choice >= 0 && static_cast<std::size_t>(row.choice) < row.choice_ids.size())
            row.action.value = row.choice_ids[static_cast<std::size_t>(row.choice)];
    }
    drafts->assign(view->rows.size(), -1);
}

constexpr int kVisibleRows = 6;
constexpr int kVisibleNotes = 12;

// Two networks or devices may share a name. Their contextual actions carry the
// saved ID and SSID, or the address.
std::string row_key(const SettingsRow& row) {
    if (row.options.empty() || row.options.front().action.kind == SettingsActionKind::None)
        return "row\t" + row.title;
    const auto& owner = row.options.front().action;
    return "item\t" + owner.value + '\t' + owner.expected;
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
    drop_question();
    if (job_ && !job_->writing)
        cancel_.store(true);
    category_ = -1;
    jump_ = SettingsActionKind::None;
    drafts_.clear();
    parents_.clear();
    child_ = false;
    parent_view_ = {};
    anchor_.clear();
    anchor_ssid_.clear();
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
    if (child_)
        close_child();
    if (action.kind != SettingsActionKind::None) {
        const auto at = static_cast<std::size_t>(row_);
        anchor_ = at < view_.rows.size() ? row_key(view_.rows[at]) : std::string();
        anchor_ssid_ = action.kind == SettingsActionKind::WifiConnect ||
                       action.kind == SettingsActionKind::WifiConnectSecret ? action.value : std::string();
    }
    auto job = std::make_shared<Job>();
    job->visit = visit_;
    job->writing = action.kind != SettingsActionKind::None && action.kind != SettingsActionKind::WifiScan &&
                   action.kind != SettingsActionKind::BluetoothScan && action.kind != SettingsActionKind::UpdateCheck &&
                   action.kind != SettingsActionKind::UpdateDownload &&
                   action.kind != SettingsActionKind::RaAuthenticate &&
                   action.kind != SettingsActionKind::RaSync;
    job->hold = action.kind == SettingsActionKind::RecoveryArm || action.kind == SettingsActionKind::RecoveryDisarm ||
                action.kind == SettingsActionKind::RecoveryStock;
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
            drafts_.assign(view_.rows.size(), -1);
            ready_ = true;
            if (asked_.kind != SettingsActionKind::None && !view_.question.empty())
                question_.open(asked_title_, view_.question, view_.accept);
            else
                asked_ = {};
            find_anchor();
            reveal();
            if (!view_.session_task.empty()) {
                session_task_ = view_.session_task;
                jump_ = SettingsActionKind::SessionTask;
            }
        }
        job_.reset();
    }
    if (category_ >= 0 && !ready_ && !job_)
        start({SettingsActionKind::None, section_, {}}, wake);
    return changed;
}

void SettingsPanel::find_anchor() {
    if (anchor_.empty())
        return;
    const auto select = [this](const auto& matches) {
        const auto found = std::find_if(view_.rows.begin(), view_.rows.end(), matches);
        if (found == view_.rows.end())
            return false;
        row_ = static_cast<int>(found - view_.rows.begin());
        return true;
    };
    const bool found =
        select([this](const SettingsRow& row) { return row_key(row) == anchor_; }) ||
        (!anchor_ssid_.empty() && select([this](const SettingsRow& row) {
            return !row.options.empty() && row.options.front().action.expected == anchor_ssid_;
        }));
    // The row is gone. Its old position may hold another action, so the scan
    // command, or the first row of a page without one, takes the selection.
    if (!found && !select([](const SettingsRow& row) {
            return row.action.kind == SettingsActionKind::WifiScan ||
                   row.action.kind == SettingsActionKind::BluetoothScan;
        }))
        row_ = 0;
    anchor_.clear();
    anchor_ssid_.clear();
}

void SettingsPanel::reveal() {
    row_ = std::clamp(row_, 0, std::max(0, static_cast<int>(view_.rows.size()) - 1));
    window_ = std::clamp(window_, std::max(0, row_ - kVisibleRows + 1), row_);
}

void SettingsPanel::open_child() {
    auto& owner = view_.rows[static_cast<std::size_t>(row_)];
    child_title_ = owner.title;
    SettingsResult child;
    child.section = view_.section;
    child.rows = owner.options;
    restore_drafts(&view_, &drafts_);
    view_.message.clear();
    parent_view_ = std::move(view_);
    parent_row_ = row_;
    parent_window_ = window_;
    view_ = std::move(child);
    drafts_.assign(view_.rows.size(), -1);
    row_ = window_ = 0;
    child_ = true;
}

void SettingsPanel::close_child() {
    view_ = std::move(parent_view_);
    parent_view_ = {};
    drafts_.assign(view_.rows.size(), -1);
    row_ = parent_row_;
    window_ = parent_window_;
    child_ = false;
}

bool SettingsPanel::reading_notes() const {
    return child_ && !view_.rows.empty() && view_.rows.front().form == SettingsForm::Note;
}

SettingsActionKind SettingsPanel::take_jump() {
    const auto jump = jump_;
    jump_ = SettingsActionKind::None;
    return jump;
}

void SettingsPanel::drop_question() {
    question_.clear();
    asked_ = {};
}

bool SettingsPanel::holding() const {
    return job_ && job_->hold;
}

bool SettingsPanel::has_draft() const {
    if (!ready_)
        return false;
    for (std::size_t i = 0; i < drafts_.size() && i < view_.rows.size(); ++i) {
        if (drafts_[i] >= 0 && drafts_[i] != view_.rows[i].choice)
            return true;
    }
    return false;
}

bool SettingsPanel::input(Action action, const std::function<void()>& wake) {
    if (category_ < 0)
        return false;
    // The result of a preloader write decides what is safe next.
    if (holding())
        return true;
    if (question_.active()) {
        const auto answer = question_.input(action);
        if (answer == Question::Result::Accepted) {
            auto accepted = std::move(asked_);
            asked_ = {};
            accepted.confirmed = true;
            start(std::move(accepted), wake);
        } else if (answer == Question::Result::Cancelled) {
            asked_ = {};
            view_.message = "Cancelled";
        }
        return true;
    }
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
            pending_.kind == SettingsActionKind::ProxySetPort ||
            pending_.kind == SettingsActionKind::RaSetUser)
            pending_.value = typed;
        else if (pending_.kind == SettingsActionKind::WifiSetCountry) {
            pending_.value = typed;
            for (char& ch : pending_.value) {
                if (ch >= 'a' && ch <= 'z')
                    ch = static_cast<char>(ch - 'a' + 'A');
            }
        }
        else
            pending_.secret = typed;
        typed.assign(typed.size(), '\0');
        start(pending_, wake);
        pending_.secret.assign(pending_.secret.size(), '\0');
        pending_ = {};
        return true;
    }
    if (action == Action::Back && has_draft()) {
        restore_drafts(&view_, &drafts_);
        view_.message = "Unsaved change discarded";
        return true;
    }
    if (action == Action::Back && child_) {
        close_child();
        return true;
    }
    if (action == Action::Back && !parents_.empty()) {
        if (job_ && !job_->writing)
            cancel_.store(true);
        restore_drafts(&view_, &drafts_);
        section_ = parents_.back().section;
        row_ = parents_.back().row;
        anchor_ = parents_.back().key;
        anchor_ssid_.clear();
        parents_.pop_back();
        drop_question();
        ++visit_;
        ready_ = false;
        return true;
    }
    if (action != Action::Up && action != Action::Down && action != Action::Confirm &&
        action != Action::Left && action != Action::Right)
        return false;
    if (!ready_ || view_.rows.empty())
        return true;
    if (reading_notes()) {
        const int last = std::max(0, static_cast<int>(view_.rows.size()) - kVisibleNotes);
        const int step = action == Action::Up ? -1 : action == Action::Down ? 1 :
                         action == Action::Left ? -kVisibleNotes : action == Action::Right ? kVisibleNotes : 0;
        window_ = std::clamp(window_ + step, 0, last);
        return true;
    }
    if (action == Action::Left || action == Action::Right) {
        if (row_ < 0 || static_cast<std::size_t>(row_) >= view_.rows.size())
            return true;
        auto& item = view_.rows[static_cast<std::size_t>(row_)];
        if (item.form != SettingsForm::Value || item.choices.empty())
            return true;
        if (static_cast<std::size_t>(row_) >= drafts_.size())
            drafts_.assign(view_.rows.size(), -1);
        int current = drafts_[static_cast<std::size_t>(row_)];
        if (current < 0)
            current = item.choice;
        const int count = static_cast<int>(item.choices.size());
        if (count < 1 || current < 0)
            return true;
        current = (current + (action == Action::Right ? 1 : -1) + count) % count;
        drafts_[static_cast<std::size_t>(row_)] = current == item.choice ? -1 : current;
        if (drafts_[static_cast<std::size_t>(row_)] >= 0)
            item.action.value = item.choice_ids[static_cast<std::size_t>(current)];
        else if (item.choice >= 0 && static_cast<std::size_t>(item.choice) < item.choice_ids.size())
            item.action.value = item.choice_ids[static_cast<std::size_t>(item.choice)];
        view_.message.clear();
        return true;
    }
    if (action == Action::Up || action == Action::Down) {
        row_ += action == Action::Up ? -1 : 1;
        // A question or a result belongs to its row. The next row has its own help.
        view_.message.clear();
        reveal();
        return true;
    }
    if (!view_.rows[static_cast<std::size_t>(row_)].options.empty()) {
        open_child();
        return true;
    }
    auto selected = view_.rows[static_cast<std::size_t>(row_)].action;
    if (view_.rows[static_cast<std::size_t>(row_)].form == SettingsForm::Value) {
        const int drafted = static_cast<std::size_t>(row_) < drafts_.size() ? drafts_[static_cast<std::size_t>(row_)] : -1;
        const int current = drafted >= 0 ? drafted : view_.rows[static_cast<std::size_t>(row_)].choice;
        const auto& ids = view_.rows[static_cast<std::size_t>(row_)].choice_ids;
        if (current < 0 || static_cast<std::size_t>(current) >= ids.size())
            return true;
        selected.value = ids[static_cast<std::size_t>(current)];
        if (drafted < 0 || drafted == view_.rows[static_cast<std::size_t>(row_)].choice) {
            const auto& saved = selected.value;
            const bool overlay_retry = saved.compare(0, 5, "hdmi=") == 0 ||
                                       saved.compare(0, 10, "undervolt=") == 0 ||
                                       saved.compare(0, 4, "otg=") == 0 || saved.compare(0, 4, "sd2=") == 0;
            // An empty saved HDMI mode is shown as the first listed mode.
            // Confirm must still save that shown mode.
            const bool display_mode_save = saved.compare(0, 13, "display_mode=") == 0;
            if (!overlay_retry && !display_mode_save) {
                view_.message = "Saved value unchanged";
                return true;
            }
        }
    }
    if (view_.rows[static_cast<std::size_t>(row_)].form == SettingsForm::Status)
        return true;
    if (selected.kind == SettingsActionKind::OpenControllers ||
        selected.kind == SettingsActionKind::OpenStorage ||
        selected.kind == SettingsActionKind::UpdateReboot ||
        selected.kind == SettingsActionKind::PowerOff ||
        selected.kind == SettingsActionKind::Restart) {
        jump_ = selected.kind;
        return true;
    }
    if (selected.kind == SettingsActionKind::Dismiss) {
        close_child();
        return true;
    }
    if (selected.kind == SettingsActionKind::Open) {
        restore_drafts(&view_, &drafts_);
        parents_.push_back({section_, row_, row_key(view_.rows[static_cast<std::size_t>(row_)])});
        anchor_.clear();
        anchor_ssid_.clear();
        section_ = selected.section;
        row_ = window_ = 0;
        ++visit_;
        ready_ = false;
    } else if (selected.kind == SettingsActionKind::WifiConnectSecret) {
        pending_ = selected;
        keyboard_.open("Wi-Fi passcode", {}, true, false);
    } else if (selected.kind == SettingsActionKind::WifiSetCountry) {
        pending_ = selected;
        keyboard_.open("Country code", {}, false, false);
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
    } else if (selected.kind == SettingsActionKind::RaSetUser) {
        pending_ = selected;
        keyboard_.open("RetroAchievements user", {}, false, false);
    } else if (selected.kind == SettingsActionKind::RaSetPassword) {
        pending_ = selected;
        keyboard_.open("RetroAchievements password", {}, true, false);
    } else if (selected.kind == SettingsActionKind::GameCleanup ||
               selected.kind == SettingsActionKind::GameResetPortmaster ||
               selected.kind == SettingsActionKind::WifiForget ||
               selected.kind == SettingsActionKind::BluetoothForget ||
               selected.kind == SettingsActionKind::SshClear ||
               selected.kind == SettingsActionKind::UpdateDownload ||
               selected.kind == SettingsActionKind::GamesReset ||
               selected.kind == SettingsActionKind::DisplayReset ||
               selected.kind == SettingsActionKind::SystemReset ||
               selected.kind == SettingsActionKind::RaReset ||
               selected.kind == SettingsActionKind::RaSync ||
               selected.kind == SettingsActionKind::ConfigBackup ||
               selected.kind == SettingsActionKind::ConfigRestore ||
               selected.kind == SettingsActionKind::ResetSettings ||
               selected.kind == SettingsActionKind::FactoryReset ||
               selected.kind == SettingsActionKind::RecoveryArm ||
               selected.kind == SettingsActionKind::RecoveryDisarm ||
               selected.kind == SettingsActionKind::RecoveryStock) {
        const bool forget = selected.kind == SettingsActionKind::WifiForget ||
                            selected.kind == SettingsActionKind::BluetoothForget;
        asked_ = selected;
        asked_title_ = (forget ? "Forget " + child_title_ : child_ ? child_title_ :
                                 view_.rows[static_cast<std::size_t>(row_)].title) + "?";
        // A contextual page asks at once and stays open. Any other action reads
        // first what it would change.
        if (forget)
            question_.open(asked_title_, selected.kind == SettingsActionKind::WifiForget
                                             ? "The saved password is deleted." : "It has to be paired again.", "Forget");
        else if (child_)
            question_.open(asked_title_, "This writes the internal boot memory. It cannot be stopped once it starts.",
                           "Write");
        else
            start(selected, wake);
    } else if (selected.kind != SettingsActionKind::None) {
        start(selected, wake);
    }
    return true;
}

std::string SettingsPanel::title() const {
    if (child_)
        return child_title_;
    switch (section_) {
    case SettingsSection::Network: return "Network";
    case SettingsSection::WifiNetworks: return "Wi-Fi";
    case SettingsSection::Bluetooth: return "Bluetooth";
    case SettingsSection::Proxy: return "Proxy";
    case SettingsSection::Audio: return "Audio";
    case SettingsSection::System: return "System";
    case SettingsSection::Display: return "Display";
    case SettingsSection::Advanced: return "Advanced";
    case SettingsSection::Timezone: return "Time zone";
    case SettingsSection::Update: return "Update";
    case SettingsSection::Games: return "Games";
    case SettingsSection::RetroAchievements: return "RetroAchievements";
    case SettingsSection::Recovery: return "Recovery";
    }
    return "Settings";
}

const char* action_id(SettingsActionKind kind) {
    switch (kind) {
    case SettingsActionKind::None: return "";
    case SettingsActionKind::Open: return "open";
    case SettingsActionKind::OpenControllers: return "open-controllers";
    case SettingsActionKind::OpenStorage: return "open-storage";
    case SettingsActionKind::WifiScan: return "wifi-scan";
    case SettingsActionKind::WifiReconnect: return "wifi-reconnect";
    case SettingsActionKind::WifiDisconnect: return "wifi-disconnect";
    case SettingsActionKind::WifiSetCountry: return "wifi-country";
    case SettingsActionKind::WifiConnect: return "wifi-connect";
    case SettingsActionKind::WifiConnectSecret: return "wifi-connect-secret";
    case SettingsActionKind::WifiSetLog: return "wifi-log";
    case SettingsActionKind::BluetoothScan: return "bluetooth-scan";
    case SettingsActionKind::BluetoothPair: return "bluetooth-pair";
    case SettingsActionKind::BluetoothConnect: return "bluetooth-connect";
    case SettingsActionKind::BluetoothDisconnect: return "bluetooth-disconnect";
    case SettingsActionKind::AudioSetSink: return "audio-sink";
    case SettingsActionKind::SystemSetTimezone: return "timezone";
    case SettingsActionKind::ProxySetEnabled: return "proxy-enabled";
    case SettingsActionKind::ProxyProtocol: return "proxy-protocol";
    case SettingsActionKind::ProxySetHost: return "proxy-host";
    case SettingsActionKind::ProxySetPort: return "proxy-port";
    case SettingsActionKind::ProxyTest: return "proxy-test";
    case SettingsActionKind::SshSet: return "ssh-set";
    case SettingsActionKind::SshClear: return "ssh-clear";
    case SettingsActionKind::SambaSet: return "samba-set";
    case SettingsActionKind::SystemSetFlag: return "system-flag";
    case SettingsActionKind::ConfigBackup: return "config-backup";
    case SettingsActionKind::UpdateCancel: return "update-cancel";
    case SettingsActionKind::UpdateSetChannel: return "update-channel";
    case SettingsActionKind::UpdateCheck: return "update-check";
    case SettingsActionKind::UpdateDownload: return "update-download";
    case SettingsActionKind::UpdateReboot: return "update-reboot";
    case SettingsActionKind::UpdateLater: return "update-later";
    case SettingsActionKind::WifiForget: return "wifi-forget";
    case SettingsActionKind::BluetoothForget: return "bluetooth-forget";
    case SettingsActionKind::GamesReset: return "games-reset";
    case SettingsActionKind::DisplayReset: return "display-reset";
    case SettingsActionKind::SystemReset: return "system-reset";
    case SettingsActionKind::RaReset: return "ra-reset";
    case SettingsActionKind::RaAuthenticate: return "ra-auth";
    case SettingsActionKind::RaSync: return "ra-sync";
    case SettingsActionKind::ConfigRestore: return "config-restore";
    case SettingsActionKind::ResetSettings: return "reset-settings";
    case SettingsActionKind::FactoryReset: return "factory-reset";
    case SettingsActionKind::RecoveryArm: return "recovery-arm";
    case SettingsActionKind::RecoveryDisarm: return "recovery-disarm";
    case SettingsActionKind::RecoveryStock: return "recovery-stock";
    case SettingsActionKind::PowerOff: return "power-off";
    case SettingsActionKind::Restart: return "restart";
    case SettingsActionKind::Dismiss: return "cancel";
    case SettingsActionKind::SessionTask: return "";
    case SettingsActionKind::GamesSetFlag: return "games-flag";
    case SettingsActionKind::RaSetFlag: return "ra-flag";
    case SettingsActionKind::RaSetUser: return "ra-user";
    case SettingsActionKind::RaSetPassword: return "ra-password";
    case SettingsActionKind::GameCleanup: return "game-cleanup";
    case SettingsActionKind::GameResetPortmaster: return "reset-portmaster";
    }
    return "";
}

std::string SettingsPanel::markup() const {
    if (!ready_) {
        if (section_ == SettingsSection::Update) {
            const char* env = std::getenv("ZLYME_UPDATE_PROGRESS");
            const std::string path = env && env[0] ? env : "/run/zlyme/update-progress";
            std::ifstream in(path);
            std::string line, percent, rate;
            while (std::getline(in, line)) {
                if (line.compare(0, 8, "PERCENT=") == 0)
                    percent = line.substr(8);
                else if (line.compare(0, 5, "RATE=") == 0)
                    rate = line.substr(5);
            }
            if (!percent.empty())
                return present_value_list({}, "Downloading " + percent + "% · " +
                                              (rate.empty() ? "0" : rate) + " B/s. Back cancels.");
        }
        return present_value_list({}, holding() ? "Writing internal boot memory. Do not power off." : "Working");
    }
    std::vector<PresentItem> rows;
    std::string help;
    if (reading_notes()) {
        const int total = static_cast<int>(view_.rows.size());
        const int last = std::min(total, window_ + kVisibleNotes);
        for (int i = window_; i < last; ++i) {
            PresentItem item;
            item.title = view_.rows[static_cast<std::size_t>(i)].title;
            item.role = PresentRole::Notice;
            rows.push_back(std::move(item));
        }
        return present_value_list(rows, "Lines " + std::to_string(window_ + 1) + "–" + std::to_string(last) + " of " +
                                            std::to_string(total) + ". Up and Down scroll. Left and Right turn pages.");
    }
    for (int i = window_; i < static_cast<int>(view_.rows.size()) && i < window_ + kVisibleRows; ++i) {
        const auto& row = view_.rows[static_cast<std::size_t>(i)];
        PresentItem item;
        item.title = row.title;
        item.selected = i == row_;
        item.action = action_id(row.action.kind);
        int shown = row.choice;
        if (static_cast<std::size_t>(i) < drafts_.size() && drafts_[static_cast<std::size_t>(i)] >= 0)
            shown = drafts_[static_cast<std::size_t>(i)];
        if (row.form == SettingsForm::Value && shown >= 0 &&
            static_cast<std::size_t>(shown) < row.choices.size()) {
            item.detail = row.choices[static_cast<std::size_t>(shown)];
            item.role = PresentRole::Choice;
            item.pending = shown != row.choice;
        } else if (row.form == SettingsForm::Nav) {
            item.detail = row.detail;
            item.role = PresentRole::Nav;
        } else if (row.form == SettingsForm::Submenu) {
            item.detail = row.detail;
            item.role = PresentRole::Status;
        } else if (row.form == SettingsForm::Command) {
            item.role = PresentRole::Nav;
        } else {
            item.detail = row.detail;
            item.role = PresentRole::Status;
            // Read-only facts stay readable. Only a refused row is dimmed.
            item.unavailable = row.form == SettingsForm::Status && row.detail == "Unavailable";
        }
        if (i == row_) {
            // A short fact is already complete beside its label.
            help = row.help.empty() && row.detail.size() > 24 ? row.detail : row.help;
            // A network or device name can be longer than its label.
            if (!row.options.empty() && row.title.size() > 20)
                help = row.title + ". " + help;
        }
        rows.push_back(std::move(item));
    }
    if (has_draft())
        help = "Unsaved. Confirm saves. Back restores the saved value.";
    else if (!view_.message.empty())
        help = view_.message;
    return present_value_list(rows, help);
}

} // namespace zlyme
