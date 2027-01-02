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
    bool working() const { return job_ && !job_->done.load(); }
    SettingsActionKind take_jump();
    const Question& question() const { return question_; }
    // The answer belongs to the page and the cards it was asked on.
    void drop_question();
    const std::string& session_task() const { return session_task_; }
#ifdef ZLYME_UI_HOST_TEST
    const SettingsResult* settled() const { return ready_ ? &view_ : nullptr; }
    bool pending_draft() const { return has_draft(); }
#endif

private:
    struct Job {
        std::atomic<bool> done{false};
        unsigned visit = 0;
        bool writing = false;
        // Input waits for this one.
        bool hold = false;
        SettingsResult result;
    };
    void start(SettingsAction action, const std::function<void()>& wake);
    void reveal();
    void open_child();
    void close_child();
    bool reading_notes() const;
    bool holding() const;
    SettingsSection section_ = SettingsSection::Network;
    SettingsResult view_;
    struct Parent {
        SettingsSection section;
        int row;
        std::string key;
    };
    void find_anchor();
    std::vector<Parent> parents_;
    // One contextual page over view_. It uses the rows read with its parent, so
    // Back shows the same scan result and does not read the OS again.
    bool child_ = false;
    std::string child_title_;
    SettingsResult parent_view_;
    int parent_row_ = 0, parent_window_ = 0;
    // The exact row that owned a started action or an opened page. The next
    // read finds it again, so a list that changed cannot move Confirm to
    // another network or device. A joined SSID may return as a saved profile.
    std::string anchor_, anchor_ssid_;
    unsigned visit_ = 0;
    int category_ = -1, row_ = 0, window_ = 0;
    std::vector<int> drafts_;
    bool ready_ = false;
    std::atomic<bool> cancel_{false};
    std::shared_ptr<Job> job_;
    std::thread thread_;
    TextKeyboard keyboard_;
    SettingsAction pending_{};
    // The action that waits for the answer to question_.
    SettingsAction asked_{};
    std::string asked_title_;
    Question question_;
    SettingsActionKind jump_ = SettingsActionKind::None;
    std::string session_task_;
};

} // namespace zlyme
