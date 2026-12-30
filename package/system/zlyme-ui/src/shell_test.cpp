#include "deadline.h"
#include "os_status.h"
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
    expect(model.screen == zlyme::Screen::Library && model.focus == zlyme::Focus::Content,
           "startup did not open the system list");
    zlyme::apply_action(&model, zlyme::Action::Left, fake_status, &reads);
    expect(model.focus == zlyme::Focus::Rail && model.screen == zlyme::Screen::Library,
           "left did not move to the rail");
    zlyme::apply_action(&model, zlyme::Action::Confirm, fake_status, &reads);
    expect(model.focus == zlyme::Focus::Content && model.screen == zlyme::Screen::Library,
           "confirm on the rail launched a row");
    zlyme::apply_action(&model, zlyme::Action::Left, fake_status, &reads);
    zlyme::apply_action(&model, zlyme::Action::Down, fake_status, &reads);
    expect(model.focus == zlyme::Focus::Rail && model.screen == zlyme::Screen::Tools,
           "down on the rail did not open tools");
    zlyme::apply_action(&model, zlyme::Action::Down, fake_status, &reads);
    expect(model.focus == zlyme::Focus::Rail && model.screen == zlyme::Screen::Settings,
           "down on the rail did not open settings");
    zlyme::apply_action(&model, zlyme::Action::Right, fake_status, &reads);
    expect(model.focus == zlyme::Focus::Content && model.screen == zlyme::Screen::Settings,
           "right did not enter settings");
    zlyme::apply_action(&model, zlyme::Action::Back, fake_status, &reads);
    expect(model.focus == zlyme::Focus::Rail && model.screen == zlyme::Screen::Settings,
           "back from settings left the rail");

    zlyme::Model pending;
    pending.screen = zlyme::Screen::Library;
    pending.list_count = 0;
    zlyme::apply_action(&pending, zlyme::Action::Confirm, fake_status, &reads);
    expect(pending.screen == zlyme::Screen::Library, "confirm opened a placeholder system");

    zlyme::Model lists;
    lists.screen = zlyme::Screen::Library;
    lists.list_count = 3;
    lists.row = 2;
    zlyme::apply_action(&lists, zlyme::Action::Confirm, fake_status, &reads);
    expect(lists.screen == zlyme::Screen::Games && lists.system_index == 2 && lists.row == 0,
           "confirm did not open the selected system");
    lists.list_count = 8;
    zlyme::apply_action(&lists, zlyme::Action::Down, fake_status, &reads);
    expect(lists.row == 1, "down did not move within the game list");
    zlyme::apply_action(&lists, zlyme::Action::Back, fake_status, &reads);
    expect(lists.screen == zlyme::Screen::Library && lists.row == 2,
           "back kept the game index as the system row");
    lists.list_count = 3;
    zlyme::apply_action(&lists, zlyme::Action::Confirm, fake_status, &reads);
    expect(lists.screen == zlyme::Screen::Games && lists.system_index == 2 && lists.row == 1,
           "re-entering the same system lost the selected game");
    zlyme::apply_action(&lists, zlyme::Action::Back, fake_status, &reads);
    expect(lists.screen == zlyme::Screen::Library && lists.row == 2,
           "second return lost the system row");
    zlyme::apply_action(&lists, zlyme::Action::Back, fake_status, &reads);
    expect(lists.screen == zlyme::Screen::Library && lists.focus == zlyme::Focus::Rail,
           "back from the library left the system list");
    zlyme::Model wide;
    wide.screen = zlyme::Screen::Games;
    wide.list_count = 40;
    for (int i = 0; i < 20; ++i)
        zlyme::apply_action(&wide, zlyme::Action::Down, fake_status, &reads);
    expect(wide.row == 20, "down stopped early in a long list");
    expect(wide.window == 14 && zlyme::visible_rows(zlyme::Screen::Games) == 7 &&
               zlyme::visible_rows(zlyme::Screen::Library) == 8 &&
               zlyme::visible_rows(zlyme::Screen::Overlays) == 7 &&
               zlyme::visible_rows(zlyme::Screen::About) == 6 &&
               zlyme::visible_rows(zlyme::Screen::Storage) == 6,
           "the seven headed rows, eight system rows, or six help-list rows do not fit the window");
    expect(zlyme::display_game_name("Super Mario Land.gb", "Roms/Game Boy (GB)/Super Mario Land.gb") ==
               "Super Mario Land", "the raw ROM extension stayed in the visual label");
    expect(zlyme::display_game_name("Alias 1.2", "Roms/a.gb") == "Alias 1.2",
           "the alias was modified as if it were a filename");
    expect(zlyme::display_system_name("Game Boy (GB)", "GB") == "Game Boy",
           "the system tag stayed in the visual label");
    expect(zlyme::display_system_name("Super Nintendo Entertainment System (SFC)", "SFC") == "Super Nintendo",
           "the approved short system label was not used");
    expect(wide.row >= wide.window && wide.row < wide.window + zlyme::visible_rows(wide.screen),
           "the selection left the visible window");
    zlyme::apply_action(&wide, zlyme::Action::Confirm, fake_status, &reads);
    expect(wide.screen == zlyme::Screen::Games && wide.row == 20, "confirm left the selected game");
    zlyme::apply_action(&wide, zlyme::Action::Back, fake_status, &reads);
    expect(wide.screen == zlyme::Screen::Library, "back did not return to the system list");
    zlyme::Model menu;
    menu.screen = zlyme::Screen::Settings;
    menu.focus = zlyme::Focus::Content;
    menu.row = 1;
    menu.list_count = 4;
    zlyme::apply_action(&menu, zlyme::Action::Menu, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Quick && menu.row == 0 && menu.list_count == 7,
           "menu did not open quick from settings");
    zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    expect(menu.row == 1, "quick did not move to brightness");
    zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&menu, zlyme::Action::Right, fake_status, &reads);
    expect(menu.row == 3, "right did not move from Wi-Fi to Bluetooth");
    zlyme::apply_action(&menu, zlyme::Action::Left, fake_status, &reads);
    zlyme::apply_action(&menu, zlyme::Action::Left, fake_status, &reads);
    expect(menu.focus == zlyme::Focus::Rail && menu.row == 2, "left from Wi-Fi did not return to the rail");
    menu.focus = zlyme::Focus::Content;
    for (int i = 0; i < 6; ++i)
        zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    expect(menu.row >= 7, "down did not reach the unavailable power row");
    zlyme::apply_action(&menu, zlyme::Action::Right, fake_status, &reads);
    expect(menu.row == 8, "right did not move from Sleep to Shutdown");
    zlyme::apply_action(&menu, zlyme::Action::Right, fake_status, &reads);
    expect(menu.row == 9, "right did not move from Shutdown to Reboot");
    zlyme::apply_action(&menu, zlyme::Action::Up, fake_status, &reads);
    expect(menu.row == 6, "up from Reboot did not return to Syncthing");
    zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    expect(menu.row == 9, "down did not return to Reboot");
    zlyme::apply_action(&menu, zlyme::Action::Left, fake_status, &reads);
    zlyme::apply_action(&menu, zlyme::Action::Left, fake_status, &reads);
    expect(menu.row == 7 && menu.focus == zlyme::Focus::Content, "left did not return to Sleep");
    zlyme::apply_action(&menu, zlyme::Action::Left, fake_status, &reads);
    expect(menu.focus == zlyme::Focus::Rail && menu.row == 7, "left from Sleep did not keep that tile");
    zlyme::apply_action(&menu, zlyme::Action::Right, fake_status, &reads);
    expect(menu.focus == zlyme::Focus::Content && menu.row == 7, "returning from the rail selected Syncthing");
    zlyme::apply_action(&menu, zlyme::Action::Back, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Settings && menu.row == 1 && menu.focus == zlyme::Focus::Content,
           "back did not return to settings");
    zlyme::apply_action(&menu, zlyme::Action::Menu, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Quick && menu.row == 0, "the menu button did not open quick");
    zlyme::apply_action(&menu, zlyme::Action::Menu, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Settings && menu.focus == zlyme::Focus::Content,
           "the menu button did not close quick");
    zlyme::Model games;
    games.screen = zlyme::Screen::Games;
    games.row = 4;
    games.list_count = 9;
    zlyme::apply_action(&games, zlyme::Action::Menu, fake_status, &reads);
    expect(games.screen == zlyme::Screen::Quick, "menu did not open quick from games");
    zlyme::apply_action(&games, zlyme::Action::Back, fake_status, &reads);
    expect(games.screen == zlyme::Screen::Games && games.row == 4 && games.list_count == 9 &&
               games.focus == zlyme::Focus::Content,
           "closing quick did not return to the game list");
    zlyme::Model same;
    same.screen = zlyme::Screen::Games;
    same.focus = zlyme::Focus::Content;
    same.row = 0;
    same.list_count = 2;
    zlyme::apply_action(&same, zlyme::Action::Left, fake_status, &reads);
    zlyme::apply_action(&same, zlyme::Action::Confirm, fake_status, &reads);
    expect(same.screen == zlyme::Screen::Games && same.focus == zlyme::Focus::Content && same.row == 0,
           "confirm after moving to the rail opened a game");
    zlyme::apply_action(&same, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&same, zlyme::Action::Confirm, fake_status, &reads);
    expect(same.screen == zlyme::Screen::Games && same.row == 1, "confirm did not keep the row chosen in the batch");
    expect(zlyme::keeps_unavailable_selection(zlyme::Screen::Details, zlyme::Action::Down),
           "down on details was allowed to replace an unavailable game");
    expect(zlyme::keeps_unavailable_selection(zlyme::Screen::Details, zlyme::Action::Up),
           "up on details was allowed to replace an unavailable game");
    expect(!zlyme::keeps_unavailable_selection(zlyme::Screen::Games, zlyme::Action::Down),
           "down in the game list cannot choose a row");
    zlyme::Model unavailable;
    unavailable.screen = zlyme::Screen::Games;
    unavailable.list_count = 4;
    unavailable.row = -1;
    zlyme::reveal_selection(&unavailable);
    expect(unavailable.row == -1, "an unavailable row became the first game");
    zlyme::apply_action(&unavailable, zlyme::Action::Confirm, fake_status, &reads);
    expect(unavailable.screen == zlyme::Screen::Games && unavailable.row == -1,
           "confirm on an unavailable row opened another game");
    zlyme::Model details;
    details.screen = zlyme::Screen::Details;
    details.back_screen = zlyme::Screen::Games;
    details.row = -1;
    details.list_count = 4;
    zlyme::apply_action(&details, zlyme::Action::Left, fake_status, &reads);
    zlyme::apply_action(&details, zlyme::Action::Right, fake_status, &reads);
    expect(details.screen == zlyme::Screen::Details && details.row == -1,
           "left or right replaced an unavailable game");
    zlyme::apply_action(&details, zlyme::Action::Back, fake_status, &reads);
    expect(details.screen == zlyme::Screen::Games && details.row == -1,
           "back from an unavailable game selected the first row");
    zlyme::apply_action(&details, zlyme::Action::Down, fake_status, &reads);
    expect(details.screen == zlyme::Screen::Games && details.row == 0,
           "down after leaving an unavailable game did not choose a row");
    expect(zlyme::rml_text("A<B>&\"{}") == "A&lt;B&gt;&amp;&quot;&#123;&#125;",
           "a title was not inserted as text");
    zlyme::note_status(&model, -1, false, 5, true);
    expect(model.status.brightness_state == zlyme::Reading::Ready && model.status.brightness == 5,
           "a failed volume query hid the brightness");
    expect(model.status.volume_state == zlyme::Reading::Missing, "a failed volume query looked ready");
    bool held = true;
    zlyme::note_navigation(&held, zlyme::Screen::Quick, zlyme::Action::Down);
    zlyme::note_navigation(&held, zlyme::Screen::Quick, zlyme::Action::Up);
    expect(held, "quick navigation cleared an unavailable game");
    zlyme::note_navigation(&held, zlyme::Screen::Details, zlyme::Action::Confirm);
    expect(held, "confirm cleared an unavailable game");
    zlyme::note_navigation(&held, zlyme::Screen::Games, zlyme::Action::Down);
    expect(!held, "the game list could not choose another row");
    zlyme::Model held_menu;
    held_menu.screen = zlyme::Screen::Details;
    held_menu.row = -1;
    held_menu.list_count = 4;
    held_menu.back_screen = zlyme::Screen::Games;
    zlyme::apply_action(&held_menu, zlyme::Action::Menu, fake_status, &reads);
    zlyme::apply_action(&held_menu, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&held_menu, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&held_menu, zlyme::Action::Back, fake_status, &reads);
    expect(held_menu.screen == zlyme::Screen::Details && held_menu.row == -1,
           "closing quick selected another game");
    zlyme::Model settings;
    settings.screen = zlyme::Screen::Settings;
    settings.focus = zlyme::Focus::Content;
    settings.row = 0;
    settings.list_count = 6;
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::SettingsPage && settings.settings_page == 0,
           "network did not open");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Appearance, "appearance did not open");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Settings && settings.row == 2, "appearance did not return to its row");
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::About, "about did not open");
    settings.list_count = 12;
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::About && settings.row == 1, "about did not move down");
    zlyme::apply_action(&settings, zlyme::Action::Up, fake_status, &reads);
    expect(settings.row == 0, "about did not move up");
    for (int step = 0; step < 11; ++step)
        zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::About && settings.row == 11 && settings.window == 6,
           "about did not scroll to the last row");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Settings && settings.row == 5 && settings.window == 0,
           "about did not return to its row");
    settings.screen = zlyme::Screen::Controllers;
    settings.row = static_cast<int>(zlyme::ControllerRow::Values);
    settings.list_count = zlyme::kControllerCount;
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::ControllerValues, "controller values did not open");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Controllers &&
               settings.row == static_cast<int>(zlyme::ControllerRow::Values), "values did not return to controllers");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::SettingsPage && settings.settings_page == 3,
           "controllers did not return to System");
    settings.screen = zlyme::Screen::Settings;
    settings.row = 3;
    settings.list_count = 6;
    settings.focus = zlyme::Focus::Content;
    zlyme::apply_action(&settings, zlyme::Action::Left, fake_status, &reads);
    expect(settings.focus == zlyme::Focus::Rail && settings.screen == zlyme::Screen::Settings,
           "left did not return to the settings rail");
    zlyme::apply_action(&settings, zlyme::Action::Up, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Tools && settings.focus == zlyme::Focus::Rail,
           "up from settings did not open tools");
    zlyme::apply_action(&settings, zlyme::Action::Up, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Library && settings.focus == zlyme::Focus::Rail,
           "up from tools did not return to games");
    zlyme::Model settings_page;
    settings_page.screen = zlyme::Screen::Settings;
    settings_page.focus = zlyme::Focus::Content;
    settings_page.row = 0;
    settings_page.list_count = 6;
    zlyme::apply_action(&settings_page, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings_page.screen == zlyme::Screen::SettingsPage && settings_page.settings_page == 0,
           "network settings did not open");
    zlyme::apply_action(&settings_page, zlyme::Action::Back, fake_status, &reads);
    expect(settings_page.screen == zlyme::Screen::Settings && settings_page.row == 0,
           "network settings did not return");
    zlyme::Model settings_window;
    settings_window.screen = zlyme::Screen::Settings;
    settings_window.focus = zlyme::Focus::Content;
    settings_window.row = 0;
    settings_window.list_count = 6;
    for (int i = 0; i < 5; ++i)
        zlyme::apply_action(&settings_window, zlyme::Action::Down, fake_status, &reads);
    expect(settings_window.row == 5 && settings_window.window == 0 &&
               settings_window.row >= settings_window.window &&
               settings_window.row < settings_window.window + zlyme::visible_rows(settings_window.screen),
           "settings About left the visible window");
    zlyme::apply_action(&settings_window, zlyme::Action::Confirm, fake_status, &reads);
    zlyme::apply_action(&settings_window, zlyme::Action::Back, fake_status, &reads);
    expect(settings_window.screen == zlyme::Screen::Settings && settings_window.row == 5 &&
               settings_window.window == 0 &&
               settings_window.row < settings_window.window + zlyme::visible_rows(settings_window.screen),
           "back from About left the selected row off screen");
    expect(zlyme::parse_link_line("wifi=connected\n", "wifi") == zlyme::LinkState::Connected,
           "a connected link was not read");
    expect(zlyme::parse_link_line("bluetooth=disconnected\n", "bluetooth") == zlyme::LinkState::Disconnected,
           "a disconnected link was not read");
    expect(zlyme::parse_link_line("wifi=off\n", "wifi") == zlyme::LinkState::Off, "an off link was not read");
    expect(zlyme::parse_link_line("wifi=unavailable\n", "wifi") == zlyme::LinkState::Unavailable,
           "a missing adapter was not unavailable");
    expect(zlyme::parse_link_line("wifi=connected\nextra\n", "wifi") == zlyme::LinkState::Unknown,
           "a malformed link looked connected");
    expect(zlyme::parse_link_line("wifi=yes\n", "wifi") == zlyme::LinkState::Unknown,
           "an unknown link word looked connected");
    bool known = true;
    int capacity = 1;
    int charging = 1;
    zlyme::parse_power_status("capacity=82\ncharging=0\n", &known, &capacity, &charging);
    expect(known && capacity == 82 && charging == 0, "a known battery was not read");
    zlyme::parse_power_status("capacity=nope\ncharging=1\n", &known, &capacity, &charging);
    expect(!known && capacity == -1 && charging == 1, "a bad capacity hid charging");
    zlyme::parse_power_status("capacity=10\ncharging=maybe\n", &known, &capacity, &charging);
    expect(known && capacity == 10 && charging == -1, "a bad charging line hid the percentage");
    zlyme::parse_power_status("capacity=101\ncharging=0\n", &known, &capacity, &charging);
    expect(!known && charging == 0, "a percentage above 100 was shown");
    zlyme::parse_power_status("capacity=10000000000\ncharging=1\n", &known, &capacity, &charging);
    expect(!known && charging == 1, "a long capacity hid charging");
    zlyme::parse_power_status("capacity=unknown\ncharging=unknown\n", &known, &capacity, &charging);
    expect(!known && charging == -1, "an unknown supply looked numeric");
    expect(zlyme::clock_text_ok("14:37") && !zlyme::clock_text_ok("14:37:00") && !zlyme::clock_text_ok("24:00"),
           "the clock fixture accepted a bad time");
    zlyme::parse_power_status("capacity=82\ncapacity=10\ncharging=0\n", &known, &capacity, &charging);
    expect(!known && charging == 0, "a duplicate capacity stayed numeric");
    zlyme::parse_power_status("capacity=82\ncharging=0\ncharging=1\n", &known, &capacity, &charging);
    expect(known && capacity == 82 && charging == -1, "a duplicate charging line hid the percentage");
    zlyme::parse_power_status("noise=1\ncapacity=40\ncharging=1\n", &known, &capacity, &charging);
    expect(known && capacity == 40 && charging == 1, "an unexpected field hid the supply");
    expect(zlyme::parse_link_line("wifi=connected\nwifi=off\n", "wifi") == zlyme::LinkState::Unknown,
           "a duplicate link looked connected");
    expect(zlyme::clock_wait_ms(59500) == 500, "the clock skipped the rest of the minute");
    expect(zlyme::clock_wait_ms(0) == 60000, "the clock boundary did not wait a minute");
    expect(zlyme::clock_wait_ms(59999) == 1, "the last millisecond of the minute was skipped");
    if (fails)
        return 1;
    std::printf("zlyme-ui shell ok\n");
    return 0;
}
