#include "shell_model.h"

namespace zlyme {

namespace {

void enter_list(Model* model, Screen screen, int row) {
    model->screen = screen;
    model->row = row;
    model->list_count = 0;
    model->window = 0;
}

}  // namespace

bool keeps_unavailable_selection(Screen screen, Action action) {
    if (action != Action::Up && action != Action::Down)
        return true;
    return screen != Screen::Games && screen != Screen::Collection && screen != Screen::Library &&
           screen != Screen::Collections;
}

void note_navigation(bool* held, Screen screen, Action action) {
    if (held == nullptr)
        return;
    if (!keeps_unavailable_selection(screen, action))
        *held = false;
}

void apply_action(Model* model, Action action, ReadStatus read, void* ctx) {
    if (model == nullptr || model->quit)
        return;
    if (action == Action::Tick)
        return;
    if (action == Action::Quit) {
        model->quit = true;
        return;
    }
    if (action == Action::Menu) {
        if (model->screen == Screen::Quick) {
            model->screen = model->quick_from;
            model->row = model->quick_from_row;
            model->list_count = model->quick_from_count;
        } else {
            model->quick_from = model->screen;
            model->quick_from_row = model->row;
            model->quick_from_count = model->list_count;
            model->screen = Screen::Quick;
            model->row = 0;
            model->list_count = 7;
        }
        return;
    }
    if (model->screen == Screen::Home) {
        if (action == Action::Up && model->row > 0)
            model->row -= 1;
        else if (action == Action::Down && model->row + 1 < kHomeCount)
            model->row += 1;
        else if (action == Action::Back)
            model->quit = true;
        else if (action == Action::Confirm && model->row == 0)
            enter_list(model, Screen::Library, 0);
        else if (action == Action::Confirm && model->row == 2) {
            model->quick_from = Screen::Home;
            model->quick_from_row = 2;
            model->quick_from_count = kHomeCount;
            model->screen = Screen::Quick;
            model->row = 0;
            model->list_count = 7;
        } else if (action == Action::Confirm && model->row == 3) {
            model->screen = Screen::Settings;
            model->row = 0;
            model->list_count = 2;
        } else if (action == Action::Confirm && model->row == 1) {
            model->screen = Screen::Status;
            if (read != nullptr) {
                model->status = read(ctx);
                model->status_reads += 1;
            }
        }
        return;
    }
    if (model->screen == Screen::Library || model->screen == Screen::Games ||
        model->screen == Screen::Collections || model->screen == Screen::Collection) {
        const int count = model->list_count;
        if (action == Action::Up && count > 0 && model->row > 0)
            model->row -= 1;
        else if (action == Action::Down && count > 0 && model->row + 1 < count)
            model->row += 1;
        else if (action == Action::Back) {
            if (model->screen == Screen::Games)
                enter_list(model, Screen::Library, model->system_index + (model->collections_first ? 1 : 0));
            else if (model->screen == Screen::Collection)
                enter_list(model, Screen::Collections, model->collection_index);
            else if (model->screen == Screen::Collections)
                enter_list(model, Screen::Library, 0);
            else
                enter_list(model, Screen::Home, 0);
        } else if (action == Action::Confirm && model->screen == Screen::Library &&
                   count > 0 && model->row >= 0 && model->row < count) {
            if (model->collections_first && model->row == 0)
                enter_list(model, Screen::Collections, 0);
            else {
                model->system_index = model->row - (model->collections_first ? 1 : 0);
                enter_list(model, Screen::Games, 0);
            }
        } else if (action == Action::Confirm && model->screen == Screen::Games &&
                   count > 0 && model->row >= 0 && model->row < count) {
            model->back_screen = Screen::Games;
            model->screen = Screen::Details;
        } else if (action == Action::Confirm && model->screen == Screen::Collections &&
                   count > 0 && model->row >= 0 && model->row < count) {
            model->collection_index = model->row;
            enter_list(model, Screen::Collection, 0);
        }
        reveal_selection(model);
        return;
    }
    if (model->screen == Screen::Quick) {
        const int count = model->list_count > 0 ? model->list_count : 7;
        if (action == Action::Up && model->row > 0)
            model->row -= 1;
        else if (action == Action::Down && model->row + 1 < count)
            model->row += 1;
        else if (action == Action::Back) {
            model->screen = model->quick_from;
            model->row = model->quick_from_row;
            model->list_count = model->quick_from_count;
        }
        return;
    }
    if (model->screen == Screen::Settings) {
        if (action == Action::Up && model->row > 0)
            model->row -= 1;
        else if (action == Action::Down && model->row < 1)
            model->row += 1;
        else if (action == Action::Back) {
            model->screen = Screen::Home;
            model->row = 3;
            model->list_count = kHomeCount;
        } else if (action == Action::Confirm && model->row == 0) {
            model->screen = Screen::Appearance;
            model->row = 0;
            model->list_count = 0;
        } else if (action == Action::Confirm && model->row == 1) {
            model->screen = Screen::About;
            model->row = 0;
            model->list_count = 0;
        }
        return;
    }
    if (model->screen == Screen::Appearance || model->screen == Screen::About) {
        if (action == Action::Back) {
            const bool about = model->screen == Screen::About;
            model->screen = Screen::Settings;
            model->row = about ? 1 : 0;
            model->list_count = 2;
        }
        return;
    }
    if (model->screen == Screen::Details) {
        if (action == Action::Back) {
            model->screen = model->back_screen;
            if (model->back_screen == Screen::Collection)
                model->row = model->collection_row;
        }
        return;
    }
    if (action == Action::Back)
        model->screen = Screen::Home;
}

void note_status(Model* model, int volume, bool volume_ok, int brightness, bool brightness_ok) {
    if (model == nullptr)
        return;
    if (volume_ok) {
        model->status.volume = volume;
        model->status.volume_state = Reading::Ready;
    } else {
        model->status.volume = -1;
        model->status.volume_state = Reading::Missing;
    }
    if (brightness_ok) {
        model->status.brightness = brightness;
        model->status.brightness_state = Reading::Ready;
    } else {
        model->status.brightness = -1;
        model->status.brightness_state = Reading::Missing;
    }
    model->status.known = volume_ok || brightness_ok;
}

void reveal_selection(Model* model) {
    if (model == nullptr || model->list_count <= 0) {
        if (model != nullptr)
            model->window = 0;
        return;
    }
    if (model->row < 0)
        return;
    if (model->row >= model->list_count)
        model->row = model->list_count - 1;
    const int rows = visible_rows(model->screen);
    if (model->window < 0 || model->row < model->window)
        model->window = model->row;
    else if (model->row >= model->window + rows)
        model->window = model->row - rows + 1;
    const int max_start = model->list_count > rows ? model->list_count - rows : 0;
    if (model->window > max_start)
        model->window = max_start;
}

std::string display_game_name(const std::string& name, const std::string& relative) {
    const auto slash = relative.find_last_of('/');
    const std::string leaf = slash == std::string::npos ? relative : relative.substr(slash + 1);
    // An explicit map.txt title is not a filename to be shortened.
    if (name != leaf)
        return name;
    const auto dot = leaf.find_last_of('.');
    return dot == std::string::npos || dot == 0 ? name : name.substr(0, dot);
}

std::string display_system_name(const std::string& name, const std::string& tag) {
    // Short, user-facing names in the approved prototype. The catalog tag and
    // canonical system title remain unchanged.
    if (tag == "SFC" && name == "Super Nintendo Entertainment System (SFC)")
        return "Super Nintendo";
    if (tag == "MD" && name == "Sega Genesis (MD)")
        return "Mega Drive";
    if (tag == "PS" && name == "Sony PlayStation (PS)")
        return "PlayStation";
    const std::string suffix = " (" + tag + ")";
    if (name.size() > suffix.size() && name.compare(name.size() - suffix.size(), suffix.size(), suffix) == 0)
        return name.substr(0, name.size() - suffix.size());
    return name;
}

std::string rml_text(const std::string& text) {
    std::string out;
    out.reserve(text.size());
    for (char ch : text) {
        if (ch == '<')
            out += "&lt;";
        else if (ch == '>')
            out += "&gt;";
        else if (ch == '&')
            out += "&amp;";
        else if (ch == '"')
            out += "&quot;";
        else if (ch == '{')
            out += "&#123;";
        else if (ch == '}')
            out += "&#125;";
        else
            out += ch;
    }
    return out;
}

}  // namespace zlyme
