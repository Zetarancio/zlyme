#include "appearance_panel.h"

#include <algorithm>
#include <string_view>
#include <utility>

namespace zlyme {

AppearancePanel::AppearancePanel(std::string bundled, std::string installed, std::string prefs,
                                 bool atkinson, bool dejavu, std::string debug_font)
    : loader_(std::move(bundled), std::move(installed)), store_(std::move(prefs)),
      atkinson_(atkinson), dejavu_(dejavu), debug_font_(std::move(debug_font)) {}

AppearancePanel::~AppearancePanel() { stop(); }

bool AppearancePanel::load() {
    if (!loader_.load_default(&message_))
        return false;
    const auto file = store_.load();
    active_ = file.value;
    theme_ = loader_.resolve(active_.theme_id, &message_);
    if (file.status != AppearanceStatus::Absent && file.status != AppearanceStatus::Ready)
        message_ = "Saved Appearance could not be loaded";
    return true;
}

void AppearancePanel::start_visit() {
    row_ = 0;
    // Theme discovery is bounded and on demand; it never runs while drawing.
    choices_ = loader_.themes();
}

bool AppearancePanel::input(Action action, const std::function<void()>& wake) {
    if (action == Action::Up || action == Action::Down) {
        row_ = std::clamp(row_ + (action == Action::Up ? -1 : 1), 0, 6);
        return true;
    }
    if (action != Action::Left && action != Action::Right && action != Action::Confirm)
        return false;
    if (thread_.joinable())
        return true;
    candidate_ = active_;
    const int direction = action == Action::Left ? -1 : 1;
    switch (row_) {
    case 0: {
        if (choices_.size() < 2)
            return true;
        const auto it = std::find_if(choices_.begin(), choices_.end(), [this](const ThemeInfo& info) {
            return info.id == theme_.info().id;
        });
        const int count = static_cast<int>(choices_.size());
        const int row = it == choices_.end() ? 0 : static_cast<int>(it - choices_.begin());
        candidate_.theme_id = choices_[static_cast<std::size_t>((row + direction + count) % count)].id;
        break;
    }
    case 1:
        candidate_.font = active_.font == AppearanceFont::Atkinson ? AppearanceFont::DejaVu : AppearanceFont::Atkinson;
        if ((candidate_.font == AppearanceFont::Atkinson && !atkinson_) ||
            (candidate_.font == AppearanceFont::DejaVu && !dejavu_) || !debug_font_.empty()) {
            message_ = "That font is not available";
            return true;
        }
        break;
    case 2:
        candidate_.weight = active_.weight == AppearanceWeight::Bold ? AppearanceWeight::Normal : AppearanceWeight::Bold;
        break;
    case 3:
        candidate_.palette = active_.palette == AppearancePalette::Theme ? AppearancePalette::Zlyme : AppearancePalette::Theme;
        break;
    case 4:
        candidate_.show_recents = !active_.show_recents;
        break;
    case 5:
        candidate_.folder_backgrounds = !active_.folder_backgrounds;
        break;
    case 6:
        candidate_.prompts = static_cast<PromptStyle>((static_cast<int>(active_.prompts) + direction + 4) % 4);
        break;
    }
    message_ = "Saving…";
    done_.store(false);
    thread_ = std::thread([this, wake] {
        candidate_theme_ = loader_.resolve(candidate_.theme_id, &error_);
        // An installed theme can disappear after opening the list. Only
        // the theme row requests a new theme; unrelated changes can retain
        // the saved ID and the existing usable fallback.
        if (error_.empty() || candidate_.theme_id == active_.theme_id)
            saved_ = store_.save(candidate_, &error_);
        else
            saved_ = TextResult::Rejected;
        done_.store(true);
        wake();
    });
    return true;
}

bool AppearancePanel::pump() {
    if (!thread_.joinable() || !done_.load())
        return false;
    thread_.join();
    if (saved_ == TextResult::Published || saved_ == TextResult::Uncertain) {
        if (candidate_theme_.info().id == candidate_.theme_id)
            theme_ = candidate_theme_;
        active_ = candidate_;
        message_ = saved_ == TextResult::Published ? "Saved" : "Applied; save durability uncertain";
    } else {
        message_ = error_.empty() ? "Appearance was not saved" : error_;
    }
    return true;
}

void AppearancePanel::stop() {
    if (thread_.joinable())
        thread_.join();
}

void AppearancePanel::paint(Rml::Element& body) const {
    std::string_view fallback = debug_font_;
    if (fallback.empty() && active_.font == AppearanceFont::Atkinson && !atkinson_ && dejavu_)
        fallback = "DejaVu Sans";
    if (fallback.empty() && active_.font == AppearanceFont::DejaVu && !dejavu_ && atkinson_)
        fallback = "Atkinson Hyperlegible";
    apply_shell_appearance(body, active_, theme_, loader_.default_theme(), fallback);
}

std::string AppearancePanel::markup() const {
    const char* prompts[] = {"Text", "ABXY", "Cardinals", "Shapes"};
    const std::string values[] = {
        theme_.info().name + (theme_.info().id != active_.theme_id ? " (fallback)" : ""),
        debug_font_.empty() ? appearance_font_family(active_.font) : debug_font_,
        active_.weight == AppearanceWeight::Bold ? "Bold" : "Normal",
        active_.palette == AppearancePalette::Zlyme ? "Zlyme" :
        active_.palette == AppearancePalette::Custom ? "Custom" : "Theme",
        active_.show_recents ? "On" : "Off",
        active_.folder_backgrounds ? "On" : "Off",
        prompts[static_cast<std::size_t>(active_.prompts)]
    };
    const char* titles[] = {"Theme", "Font", "Font style", "Color Palette", "Show Recents",
                            "Folder backgrounds", "Input prompt style"};
    std::string out;
    auto label = [&](int row) {
        return std::string("<div class=\"row search-row") + (row == row_ ? " selected" : "") +
               "\"><div class=\"search-name\">" + rml_text(titles[row]) +
               "</div><div class=\"search-source\">" + rml_text(values[row]) + "</div></div>";
    };
    const int first = std::max(0, row_ - 5);
    for (int i = first; i < first + 6; ++i)
        out += label(i);
    if (!message_.empty())
        out += "<div class=\"line\">" + rml_text(message_) + "</div>";
    return out;
}

} // namespace zlyme
