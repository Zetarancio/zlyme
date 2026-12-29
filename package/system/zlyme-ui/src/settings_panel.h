#pragma once

#include "shell_games.h"
#include "shell_model.h"
#include "shell_settings.h"

#include <functional>
#include <memory>
#include <thread>
#include <utility>

namespace zlyme {

// Main-thread navigation around one bounded OS worker. Results never apply
// to a different visit. A started write may finish; no input is queued.
class SettingsPanel {
public:
    ~SettingsPanel();
    void enter(int index);
    void leave();
    void stop();
    bool pump(const std::function<void()>& wake);
    bool input(Action action, const std::function<void()>& wake);
    std::string title() const;
    std::string markup() const;
    bool keyboard_active() const { return keyboard_.active(); }
    std::string keyboard_markup() const { return keyboard_.markup(); }
    bool has_draft() const;
    SettingsActionKind take_jump();
#ifdef ZLYME_UI_HOST_TEST
    const SettingsResult* settled() const { return ready_ ? &view_ : nullptr; }
    bool pending_draft() const { return has_draft(); }
#endif

private:
    struct Job {
        std::atomic<bool> done{false};
        unsigned visit = 0;
        bool writing = false;
        SettingsResult result;
    };
    void start(SettingsAction action, const std::function<void()>& wake);
    void reveal();
    SettingsSection section_ = SettingsSection::Network;
    SettingsResult view_;
    std::vector<std::pair<SettingsSection, int>> parents_;
    unsigned visit_ = 0;
    int category_ = -1, row_ = 0, window_ = 0;
    std::vector<int> drafts_;
    bool ready_ = false;
    std::atomic<bool> cancel_{false};
    std::shared_ptr<Job> job_;
    std::thread thread_;
    TextKeyboard keyboard_;
    SettingsAction pending_{};
    SettingsAction confirm_ask_{};
    SettingsActionKind jump_ = SettingsActionKind::None;
};

} // namespace zlyme
