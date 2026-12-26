#pragma once

#include "shell_appearance.h"
#include "shell_model.h"
#include "theme_loader.h"

#include <atomic>
#include <functional>
#include <thread>

namespace zlyme {

class AppearancePanel {
public:
    AppearancePanel(std::string bundled, std::string installed, std::string prefs,
                    bool atkinson, bool dejavu, std::string debug_font);
    ~AppearancePanel();
    bool load();
    void start_visit();
    bool input(Action action, const std::function<void()>& wake);
    bool pump();
    void stop();
    void paint(Rml::Element& body) const;
    std::string markup() const;
    const ShellAppearance& active() const { return active_; }
    const ShellTheme& theme() const { return theme_; }
    const std::string& theme_id() const { return theme_.info().id; }
    const std::string& message() const { return message_; }
    const std::string& bundled() const { return loader_.builtin_dir(); }

private:
    ThemeLoader loader_;
    ShellAppearanceStore store_;
    ShellAppearance active_, candidate_, draft_;
    ShellTheme theme_, candidate_theme_;
    std::vector<ThemeInfo> choices_;
    std::string message_, error_;
    TextResult saved_ = TextResult::Rejected;
    bool atkinson_, dejavu_;
    std::string debug_font_;
    int row_ = 0;
    int channel_ = 0;
    std::thread thread_;
    std::atomic<bool> done_{false};
};

} // namespace zlyme
