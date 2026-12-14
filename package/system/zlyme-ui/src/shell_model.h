#pragma once

// Screen state for the native shell. No SDL and no process starts here.
// Original ZlymeUI work, MIT. This is not a copy of the private prototype.

namespace zlyme {

enum class Screen { Home, Library, Games, Status };

enum class Action { Up, Down, Confirm, Back, Quit, Tick };

enum class Reading { Pending, Ready, Missing };

struct Status {
    Reading volume_state = Reading::Pending;
    Reading brightness_state = Reading::Pending;
    int volume = -1;
    int brightness = -1;
    bool known = false;
};

struct Model {
    Screen screen = Screen::Home;
    int row = 0;
    int list_count = 1;
    int system_index = 0;
    Status status{};
    int status_reads = 0;
    bool quit = false;
};

using ReadStatus = Status (*)(void* ctx);

void apply_action(Model* model, Action action, ReadStatus read, void* ctx);

// Volume and brightness are independent. A missing volume does not clear brightness.
void note_status(Model* model, int volume, bool volume_ok, int brightness, bool brightness_ok);

}  // namespace zlyme
