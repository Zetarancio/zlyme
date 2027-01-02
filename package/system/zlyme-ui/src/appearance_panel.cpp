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
    draft_ = active_;
    theme_ = loader_.resolve(active_.theme_id, &message_);
    if (file.status != AppearanceStatus::Absent && file.status != AppearanceStatus::Ready)
        message_ = "Saved Appearance could not be loaded";
    load_notice_ = message_;
    return true;
}

void AppearancePanel::start_visit() {
    row_ = AppearanceRow::Theme;
    draft_ = active_;
    channel_ = 0;
    message_ = load_notice_;
    question_.clear();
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

bool same_appearance(const ShellAppearance& a, const ShellAppearance& b) {
    return a.theme_id == b.theme_id && a.font == b.font && a.weight == b.weight &&
           a.palette == b.palette && a.show_recents == b.show_recents &&
           a.folder_backgrounds == b.folder_backgrounds && a.prompts == b.prompts &&
           a.custom_colors == b.custom_colors;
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

bool color_row(AppearanceRow row) {
    return row >= AppearanceRow::MainColor && row <= AppearanceRow::Background;
}

ThemeColor row_color(AppearanceRow row) {
    return static_cast<ThemeColor>(static_cast<int>(row) - static_cast<int>(AppearanceRow::MainColor));
}
} // namespace

std::vector<AppearanceRow> AppearancePanel::rows() const {
    std::vector<AppearanceRow> list;
    for (int i = 0; i <= static_cast<int>(AppearanceRow::Reset); ++i) {
        const auto row = static_cast<AppearanceRow>(i);
        if (!color_row(row) || draft_.palette == AppearancePalette::Custom)
            list.push_back(row);
    }
    return list;
}

bool AppearancePanel::input(Action action, const std::function<void()>& wake) {
    if (question_.active()) {
        const auto answer = question_.input(action);
        if (answer == Question::Result::Accepted) {
            draft_ = ShellAppearance{};
            row_ = AppearanceRow::Theme;
            channel_ = 0;
            save(wake);
        } else if (answer == Question::Result::Cancelled)
            message_ = "Cancelled";
        return true;
    }
    if (action == Action::Up || action == Action::Down) {
        if (same_appearance(draft_, active_) && !thread_.joinable())
            message_.clear();
        const auto list = rows();
        const int at = static_cast<int>(std::find(list.begin(), list.end(), row_) - list.begin());
        row_ = list[static_cast<std::size_t>(
            std::clamp(at + (action == Action::Up ? -1 : 1), 0, static_cast<int>(list.size()) - 1))];
        return true;
    }
    if (action == Action::Back) {
        if (thread_.joinable())
            return true;
        if (!same_appearance(draft_, active_)) {
            draft_ = active_;
            // The color rows leave with a discarded Custom palette.
            if (color_row(row_) && draft_.palette != AppearancePalette::Custom)
                row_ = AppearanceRow::Palette;
            message_ = "Unsaved change discarded";
            return true;
        }
        return false;
    }
    if (action != Action::Left && action != Action::Right && action != Action::Confirm)
        return false;
    if (thread_.joinable())
        return true;
    if (action == Action::Confirm) {
        if (row_ == AppearanceRow::Reset) {
            if (same_appearance(ShellAppearance{}, active_) && same_appearance(draft_, active_))
                message_ = "Appearance already at defaults";
            else
                question_.open("Reset Appearance?", "Theme, font and your own colors go back to the defaults.", "Reset");
            return true;
        }
        if (same_appearance(draft_, active_)) {
            if (color_row(row_))
                channel_ = (channel_ + 1) % 3;
            return true;
        }
        save(wake);
        return true;
    }
    candidate_ = draft_;
    const int direction = action == Action::Left ? -1 : 1;
    switch (row_) {
    case AppearanceRow::Theme: {
        if (choices_.size() < 2)
            return true;
        const auto it = std::find_if(choices_.begin(), choices_.end(), [this](const ThemeInfo& info) {
            return info.id == draft_.theme_id;
        });
        const int count = static_cast<int>(choices_.size());
        const int row = it == choices_.end() ? 0 : static_cast<int>(it - choices_.begin());
        candidate_.theme_id = choices_[static_cast<std::size_t>((row + direction + count) % count)].id;
        break;
    }
    case AppearanceRow::Font:
        candidate_.font = draft_.font == AppearanceFont::Atkinson ? AppearanceFont::DejaVu : AppearanceFont::Atkinson;
        if ((candidate_.font == AppearanceFont::Atkinson && !atkinson_) ||
            (candidate_.font == AppearanceFont::DejaVu && !dejavu_) || !debug_font_.empty()) {
            message_ = "That font is not available";
            return true;
        }
        break;
    case AppearanceRow::FontStyle:
        candidate_.weight = draft_.weight == AppearanceWeight::Bold ? AppearanceWeight::Normal : AppearanceWeight::Bold;
        break;
    case AppearanceRow::Palette:
        candidate_.palette = static_cast<AppearancePalette>((static_cast<int>(draft_.palette) + direction + 5) % 5);
        if (candidate_.palette == AppearancePalette::Custom) {
            const auto colors = theme_.colors();
            for (std::size_t i = 0; i < candidate_.custom_colors.size(); ++i) {
                if (candidate_.custom_colors[i].empty())
                    candidate_.custom_colors[i] = colors[i];
            }
        }
        break;
    case AppearanceRow::ShowRecents:
        candidate_.show_recents = !draft_.show_recents;
        break;
    case AppearanceRow::FolderBackgrounds:
        candidate_.folder_backgrounds = !draft_.folder_backgrounds;
        break;
    case AppearanceRow::PromptStyle:
        candidate_.prompts = static_cast<PromptStyle>((static_cast<int>(draft_.prompts) + direction + 4) % 4);
        break;
    case AppearanceRow::Reset:
        return true;
    default: {
        if (draft_.palette != AppearancePalette::Custom)
            return true;
        const auto role = row_color(row_);
        auto& color = candidate_.custom_colors[static_cast<std::size_t>(role)];
        if (color.empty())
            color = theme_.colors()[static_cast<std::size_t>(role)];
        const auto next = bump_channel(color, channel_, direction);
        auto trial = candidate_.custom_colors;
        trial[static_cast<std::size_t>(role)] = next;
        if (!theme_.custom_ok(trial)) {
            message_ = "Those colors do not keep enough contrast";
            return true;
        }
        color = next;
        break;
    }
    }
    draft_ = candidate_;
    message_ = "Unsaved. Confirm saves. Back restores the saved value.";
    return true;
}

void AppearancePanel::save(const std::function<void()>& wake) {
    candidate_ = draft_;
    message_ = "Saving…";
    done_.store(false);
    thread_ = std::thread([this, wake] {
        candidate_theme_ = loader_.resolve(candidate_.theme_id, &error_);
        if (error_.empty() || candidate_.theme_id == active_.theme_id)
            saved_ = store_.save(candidate_, &error_);
        else
            saved_ = TextResult::Rejected;
        done_.store(true);
        wake();
    });
}

bool AppearancePanel::pump() {
    if (!thread_.joinable() || !done_.load())
        return false;
    thread_.join();
    if (saved_ == TextResult::Published || saved_ == TextResult::Uncertain) {
        if (candidate_theme_.info().id == candidate_.theme_id)
            theme_ = candidate_theme_;
        active_ = candidate_;
        draft_ = active_;
        load_notice_.clear();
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
    std::string theme_name = theme_.info().name;
    for (const auto& info : choices_) {
        if (info.id == draft_.theme_id)
            theme_name = info.name;
    }
    const auto list = rows();
    const int at = static_cast<int>(std::find(list.begin(), list.end(), row_) - list.begin());
    const int first = present_window(at, static_cast<int>(list.size()), visible_rows(Screen::Appearance));
    std::string help;
    std::vector<PresentItem> visible;
    for (int i = first; i < static_cast<int>(list.size()) && i < first + visible_rows(Screen::Appearance); ++i) {
        const auto row = list[static_cast<std::size_t>(i)];
        PresentItem item;
        item.role = PresentRole::Choice;
        item.selected = row == row_;
        switch (row) {
        case AppearanceRow::Theme:
            if (item.selected)
                help = "Layout and artwork of the interface.";
            item.title = "Theme";
            item.detail = theme_name + (theme_.info().id != draft_.theme_id && draft_.theme_id == active_.theme_id
                                            ? " (fallback)" : "");
            item.pending = draft_.theme_id != active_.theme_id;
            break;
        case AppearanceRow::Font:
            if (item.selected)
                help = "Typeface of the interface.";
            item.title = "Font";
            item.detail = debug_font_.empty() ? appearance_font_family(draft_.font) : debug_font_;
            item.pending = draft_.font != active_.font;
            break;
        case AppearanceRow::FontStyle:
            if (item.selected)
                help = "Weight of the interface text.";
            item.title = "Font style";
            item.detail = draft_.weight == AppearanceWeight::Bold ? "Bold" : "Normal";
            item.pending = draft_.weight != active_.weight;
            break;
        case AppearanceRow::Palette:
            if (item.selected)
                help = "Set of interface colors.";
            item.title = "Color palette";
            item.detail = palette_label(draft_.palette);
            item.pending = draft_.palette != active_.palette;
            break;
        case AppearanceRow::ShowRecents:
            if (item.selected)
                help = "Recently played games in the main menu.";
            item.title = "Show Recents";
            item.detail = draft_.show_recents ? "On" : "Off";
            item.pending = draft_.show_recents != active_.show_recents;
            break;
        case AppearanceRow::FolderBackgrounds:
            if (item.selected)
                help = "Artwork behind the game folders.";
            item.title = "Folder backgrounds";
            item.detail = draft_.folder_backgrounds ? "On" : "Off";
            item.pending = draft_.folder_backgrounds != active_.folder_backgrounds;
            break;
        case AppearanceRow::PromptStyle:
            if (item.selected)
                help = "How buttons are drawn in the hints.";
            item.title = "Input prompt style";
            item.detail = prompts[static_cast<std::size_t>(draft_.prompts)];
            item.pending = draft_.prompts != active_.prompts;
            break;
        case AppearanceRow::Reset:
            item.title = "Reset to defaults";
            item.role = PresentRole::Option;
            if (item.selected)
                help = "Go back to the default look.";
            break;
        default: {
            // The original labels. The help names the native role they color.
            const char* names[] = {"Main color", "Primary accent", "Secondary accent", "List text",
                                   "List text selected", "Hint info", "Background"};
            const char* uses[] = {"Selected row.", "Raised and secondary surfaces.", "Icons.", "Text.",
                                  "Text of the selected row.", "Button hints.", "Background."};
            const auto role = static_cast<std::size_t>(row_color(row));
            const auto& own = draft_.custom_colors[role];
            const auto& saved = active_.custom_colors[role];
            item.title = names[role];
            item.detail = (own.empty() ? theme_.colors()[role] : own) + " · " + channels[channel_];
            item.pending = own != saved;
            if (item.selected)
                help = std::string(uses[role]) + " A saves, then picks the next of R, G and B.";
            break;
        }
        }
        visible.push_back(std::move(item));
    }
    return present_value_list(visible, message_.empty() ? help : message_);
}

} // namespace zlyme
