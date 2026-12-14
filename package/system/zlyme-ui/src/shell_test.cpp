#include "shell_model.h"

#include <cstdio>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "shell: %s\n", msg);
        fails += 1;
    }
}

static zlyme::Status fake_status(void* ctx) {
    int* calls = static_cast<int*>(ctx);
    *calls += 1;
    zlyme::Status status;
    status.volume = 40;
    status.brightness = 5;
    status.known = true;
    return status;
}

int main() {
    int reads = 0;
    zlyme::Model model;
    zlyme::apply_action(&model, zlyme::Action::Tick, fake_status, &reads);
    expect(reads == 0, "a frame tick read status");
    expect(model.screen == zlyme::Screen::Home, "tick left home");
    zlyme::apply_action(&model, zlyme::Action::Up, fake_status, &reads);
    expect(model.row == 0, "up wrapped the home list");
    zlyme::apply_action(&model, zlyme::Action::Down, fake_status, &reads);
    expect(model.row == 1, "down did not reach status");
    zlyme::apply_action(&model, zlyme::Action::Tick, fake_status, &reads);
    zlyme::apply_action(&model, zlyme::Action::Confirm, fake_status, &reads);
    expect(model.screen == zlyme::Screen::Status, "confirm did not open status");
    expect(reads == 1 && model.status_reads == 1, "status was not read once");
    expect(model.status.known && model.status.volume == 40 && model.status.brightness == 5,
           "status values were not kept");
    zlyme::apply_action(&model, zlyme::Action::Tick, fake_status, &reads);
    expect(reads == 1, "a status frame read again");
    zlyme::apply_action(&model, zlyme::Action::Back, fake_status, &reads);
    expect(model.screen == zlyme::Screen::Home, "back did not return home");
    model.row = 0;
    zlyme::apply_action(&model, zlyme::Action::Confirm, fake_status, &reads);
    expect(model.screen == zlyme::Screen::Library, "confirm did not open the library");
    expect(reads == 1, "the library screen read status");
    zlyme::apply_action(&model, zlyme::Action::Back, fake_status, &reads);
    zlyme::apply_action(&model, zlyme::Action::Back, fake_status, &reads);
    expect(model.quit, "back on home did not quit");
    zlyme::note_status(&model, -1, false, 5, true);
    expect(model.status.brightness_state == zlyme::Reading::Ready && model.status.brightness == 5,
           "a failed volume query hid the brightness");
    expect(model.status.volume_state == zlyme::Reading::Missing, "a failed volume query looked ready");
    if (fails)
        return 1;
    std::printf("zlyme-ui shell ok\n");
    return 0;
}
