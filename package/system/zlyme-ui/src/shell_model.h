#pragma once

#include <string>

// Screen state for the native shell. No SDL and no process starts here.
// Original ZlymeUI work, MIT. This is not a copy of the private prototype.

namespace zlyme {

enum class Screen {
    Home,
    Library,
    Games,
    Collections,
    Collection,
    Recents,
    Details,
    Status,
    Quick,
    Settings,
    Appearance,
    About,
    Storage,
    Controllers,
    ControllerValues,
    ControllerTool,
    Tools,
    SettingsPage,
    Search,
    Usb,
    Overlays,
    Scrape,
    Moonlight,
    Music
};

constexpr int kHomeCount = 4;
constexpr int kSettingsCount = 6;

// The original Joysticks order, then the native ownership rows.
enum class ControllerRow {
    TestSticks, CalibrateLeft, CalibrateRight, TuneLeft, TuneRight, Values,
    RumbleStrength, TestRumble, Reclaim, Release, Count
};
constexpr int kControllerCount = static_cast<int>(ControllerRow::Count);

enum class Action { Up, Down, Left, Right, Confirm, Back, Menu, Search, Aux, Quit, Tick };

// Rail focus and content focus are one field. The selected row is the
// content identity and is not a second focus machine.
enum class Focus { Rail, Content };

enum class Reading { Pending, Ready, Missing };

struct Status {
    Reading volume_state = Reading::Pending;
    Reading brightness_state = Reading::Pending;
    int volume = -1;
    int brightness = -1;
    bool known = false;
};

struct Model {
    Screen screen = Screen::Library;
    Focus focus = Focus::Content;
    int row = 0;
    // 0 means the current list has no selectable row. The shell fills this
    // after a scan. A placeholder line is not a system.
    int list_count = 0;
    int window = 0;
    int system_index = 0;
    int collection_index = 0;
    int collection_row = 0;
    int recents_row = 0;
    int search_row = 0;
    // Where Quick Menu was opened from. Closing it returns here.
    Screen quick_from = Screen::Library;
    Focus quick_from_focus = Focus::Content;
    int quick_from_row = 0;
    int quick_from_count = 0;
    // Games place kept while the rail shows Settings or Quick.
    Screen games_place = Screen::Library;
    int games_row = 0;
    int games_count = 0;
    // Last Games list row, kept after Back so re-entering the same system restores it.
    int games_list_row = 0;
    int games_list_system = -1;
    int settings_row = 0;
    int settings_page = 0;
    int tools_row = 0;
    // Column within a Quick Menu tile row. Sliders ignore it.
    int quick_col = 0;
    bool collections_first = false;
    bool recents_first = false;
    Screen back_screen = Screen::Games;
    Status status{};
    int status_reads = 0;
    bool quit = false;
};

using ReadStatus = Status (*)(void* ctx);

// The system list has no heading. Headed lists without in-page help have seven
// complete 54 px rows. A list that keeps help under the rows shows six, so the
// 40 px help line stays inside the 378 px page.
constexpr int kListWindow = 8;
constexpr int kHelpListRows = 6;
constexpr int visible_rows(Screen screen) {
    if (screen == Screen::Library)
        return kListWindow;
    if (screen == Screen::Games || screen == Screen::Collections || screen == Screen::Collection ||
        screen == Screen::Recents || screen == Screen::Search || screen == Screen::Tools ||
        screen == Screen::Overlays)
        return 7;
    return kHelpListRows;
}

// Presentation only; never use these labels as launch or persistent identity.
std::string display_game_name(const std::string& name, const std::string& relative);
std::string display_system_name(const std::string& name, const std::string& tag);

void apply_action(Model* model, Action action, ReadStatus read, void* ctx);

// Up and Down keep an unavailable game except on a list that is choosing
// another row. Quick Menu, Home, Status, and Settings do not.
bool keeps_unavailable_selection(Screen screen, Action action);

// Clear a held unavailable game only when this action chooses another row.
void note_navigation(bool* held, Screen screen, Action action);

// Keep the selected row inside the visible window. An empty list does
// not clear a row that is waiting for the next scan.
void reveal_selection(Model* model);

// Volume and brightness are independent. A missing volume does not clear brightness.
void note_status(Model* model, int volume, bool volume_ok, int brightness, bool brightness_ok);

// Text inserted into RML. Encodes the characters SetInnerRML treats as markup
// or as a data expression. Numeric braces decode back to { and }.
std::string rml_text(const std::string& text);

}  // namespace zlyme
