#include "shell_model.h"

namespace zlyme {

void apply_action(Model* model, Action action, ReadStatus read, void* ctx) {
    if (model == nullptr || model->quit)
        return;
    if (action == Action::Tick)
        return;
    if (action == Action::Quit) {
        model->quit = true;
        return;
    }
    if (model->screen == Screen::Home) {
        if (action == Action::Up && model->row > 0)
            model->row -= 1;
        else if (action == Action::Down && model->row < 1)
            model->row += 1;
        else if (action == Action::Back)
            model->quit = true;
        else if (action == Action::Confirm && model->row == 0)
            model->screen = Screen::Library;
        else if (action == Action::Confirm && model->row == 1) {
            model->screen = Screen::Status;
            if (read != nullptr) {
                model->status = read(ctx);
                model->status_reads += 1;
            }
        }
        return;
    }
    if (model->screen == Screen::Library || model->screen == Screen::Games) {
        const int count = model->list_count > 0 ? model->list_count : 1;
        if (action == Action::Up && model->row > 0)
            model->row -= 1;
        else if (action == Action::Down && model->row + 1 < count)
            model->row += 1;
        else if (action == Action::Back)
            model->screen = model->screen == Screen::Games ? Screen::Library : Screen::Home;
        else if (action == Action::Confirm && model->screen == Screen::Library) {
            model->system_index = model->row;
            model->screen = Screen::Games;
            model->row = 0;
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

}  // namespace zlyme
