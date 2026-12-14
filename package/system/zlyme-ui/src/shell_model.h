#pragma once

// Screen state for the native shell. No SDL and no process starts here.
// Original ZlymeUI work, MIT. This is not a copy of the private prototype.

namespace zlyme {

enum class Screen { Home, Library, Status };

enum class Action { Up, Down, Confirm, Back, Quit, Tick };

struct Status {
    int volume = -1;
    int brightness = -1;
    bool known = false;
};

struct Model {
    Screen screen = Screen::Home;
    int row = 0;
    Status status{};
    int status_reads = 0;
    bool quit = false;
};

using ReadStatus = Status (*)(void* ctx);

void apply_action(Model* model, Action action, ReadStatus read, void* ctx);

}  // namespace zlyme
