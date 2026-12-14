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
    if (action == Action::Back)
        model->screen = Screen::Home;
}

}  // namespace zlyme
