#include "appearance_panel.h"
#include "present.h"
#include "shell_appearance_apply.h"

#include <algorithm>
#include <string_view>
#include <utility>
#include <vector>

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

namespace {
int hex_digit(char ch) {
    if (ch >= '0' && ch <= '9')
        return ch - '0';
    if (ch >= 'a' && ch <= 'f')
        return ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F')
        return ch - 'A' + 10;
    return 0;
}

std::string bump_channel(std::string color, int channel, int direction) {
    if (!theme_color_ok(color))
        color = "#808080";
    const int at = 1 + channel * 2;
    int value = hex_digit(color[static_cast<std::size_t>(at)]) * 16 +
                hex_digit(color[static_cast<std::size_t>(at + 1)]);
    value = std::clamp(value + direction * 8, 0, 255);
    const char* digits = "0123456789abcdef";
    color[static_cast<std::size_t>(at)] = digits[value / 16];
    color[static_cast<std::size_t>(at + 1)] = digits[value % 16];
    return color;
}

const char* palette_label(AppearancePalette palette) {
    switch (palette) {
    case AppearancePalette::Zlyme: return "Zlyme";
    case AppearancePalette::Night: return "Night";
    case AppearancePalette::Paper: return "Paper";
    case AppearancePalette::Custom: return "Custom";
    case AppearancePalette::Theme: break;
    }
    return "Theme";
}
} // namespace

bool AppearancePanel::input(Action action, const std::function<void()>& wake) {
    const int last = active_.palette == AppearancePalette::Custom ? 13 : 6;
    if (action == Action::Up || action == Action::Down) {
        row_ = std::clamp(row_ + (action == Action::Up ? -1 : 1), 0, last);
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
        candidate_.palette = static_cast<AppearancePalette>((static_cast<int>(active_.palette) + direction + 5) % 5);
        if (candidate_.palette == AppearancePalette::Custom) {
            const auto colors = theme_.colors();
            for (std::size_t i = 0; i < candidate_.custom_colors.size(); ++i) {
                if (candidate_.custom_colors[i].empty())
                    candidate_.custom_colors[i] = colors[i];
            }
        }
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
    default: {
        if (active_.palette != AppearancePalette::Custom || row_ < 7 || row_ > 13)
            return true;
        const auto role = static_cast<ThemeColor>(row_ - 7);
        auto& color = candidate_.custom_colors[static_cast<std::size_t>(role)];
        if (color.empty())
            color = theme_.colors()[static_cast<std::size_t>(role)];
        if (action == Action::Confirm)
            channel_ = (channel_ + 1) % 3;
        else {
            const auto next = bump_channel(color, channel_, direction);
            auto trial = candidate_.custom_colors;
            trial[static_cast<std::size_t>(role)] = next;
            if (!theme_.custom_ok(trial)) {
                message_ = "Those colors do not keep enough contrast";
                return true;
            }
            color = next;
        }
        break;
    }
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
    const char* channels[] = {"R", "G", "B"};
    std::vector<PresentItem> rows;
    auto add_choice = [&](const char* title, const std::string& value) {
        PresentItem item;
        item.title = title;
        item.detail = value;
        item.role = PresentRole::Choice;
        item.selected = static_cast<int>(rows.size()) == row_;
        rows.push_back(std::move(item));
    };
    add_choice("Theme", theme_.info().name + (theme_.info().id != active_.theme_id ? " (fallback)" : ""));
    add_choice("Font", debug_font_.empty() ? appearance_font_family(active_.font) : debug_font_);
    add_choice("Font style", active_.weight == AppearanceWeight::Bold ? "Bold" : "Normal");
    add_choice("Color Palette", palette_label(active_.palette));
    add_choice("Show Recents", active_.show_recents ? "On" : "Off");
    add_choice("Folder backgrounds", active_.folder_backgrounds ? "On" : "Off");
    add_choice("Input prompt style", prompts[static_cast<std::size_t>(active_.prompts)]);
    if (active_.palette == AppearancePalette::Custom) {
        const char* names[] = {"Selected", "Secondary", "Glyph", "Text", "Selected text", "Hint", "Background"};
        const auto fallback = theme_.colors();
        for (std::size_t i = 0; i < active_.custom_colors.size(); ++i) {
            const auto& color = active_.custom_colors[i].empty() ? fallback[i] : active_.custom_colors[i];
            add_choice(names[i], color + " · " + channels[channel_]);
        }
    }
    const int first = std::max(0, row_ - 5);
    std::vector<PresentItem> visible;
    for (int i = first; i < first + 6 && i < static_cast<int>(rows.size()); ++i)
        visible.push_back(rows[static_cast<std::size_t>(i)]);
    return present_value_list(visible, message_.empty() ? "Left and Right change the current value. Back returns." : message_);
}

} // namespace zlyme
