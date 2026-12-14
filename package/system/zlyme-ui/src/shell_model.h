#pragma once

#include <string>

// Screen state for the native shell. No SDL and no process starts here.
// Original ZlymeUI work, MIT. This is not a copy of the private prototype.

namespace zlyme {

enum class Screen { Home, Library, Games, Collections, Collection, Details, Status, Quick };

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
    // 0 means the current list has no selectable row. The shell fills this
    // after a scan. A placeholder line is not a system.
    int list_count = 0;
    int window = 0;
    int system_index = 0;
    int collection_index = 0;
    int collection_row = 0;
    bool collections_first = false;
    Screen back_screen = Screen::Home;
    Status status{};
    int status_reads = 0;
    bool quit = false;
};

using ReadStatus = Status (*)(void* ctx);

constexpr int kListWindow = 8;

void apply_action(Model* model, Action action, ReadStatus read, void* ctx);

// Keep the selected row inside the visible window. An empty list does
// not clear a row that is waiting for the next scan.
void reveal_selection(Model* model);

// Volume and brightness are independent. A missing volume does not clear brightness.
void note_status(Model* model, int volume, bool volume_ok, int brightness, bool brightness_ok);

// Text inserted into RML. Encodes the characters SetInnerRML treats as markup
// or as a data expression. Numeric braces decode back to { and }.
std::string rml_text(const std::string& text);

}  // namespace zlyme
