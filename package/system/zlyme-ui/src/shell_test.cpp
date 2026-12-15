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
    zlyme::apply_action(&lists, zlyme::Action::Back, fake_status, &reads);
    expect(lists.screen == zlyme::Screen::Home && lists.row == 0, "back from the library kept a system row");
    zlyme::Model wide;
    wide.screen = zlyme::Screen::Games;
    wide.list_count = 40;
    for (int i = 0; i < 20; ++i)
        zlyme::apply_action(&wide, zlyme::Action::Down, fake_status, &reads);
    expect(wide.row == 20, "down stopped early in a long list");
    expect(wide.window == 14 && zlyme::visible_rows(zlyme::Screen::Games) == 7 &&
               zlyme::visible_rows(zlyme::Screen::Library) == 8,
           "the seven headed rows or eight system rows do not fit the window");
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
    expect(wide.screen == zlyme::Screen::Details && wide.row == 20, "confirm did not keep the game");
    zlyme::apply_action(&wide, zlyme::Action::Back, fake_status, &reads);
    expect(wide.screen == zlyme::Screen::Games && wide.row == 20, "back did not return to the same game");
    zlyme::Model menu;
    zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&menu, zlyme::Action::Confirm, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Quick && menu.row == 0 && menu.list_count == 7,
           "confirm did not open quick");
    zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    expect(menu.row == 1, "quick did not move to the next control");
    for (int i = 0; i < 10; ++i)
        zlyme::apply_action(&menu, zlyme::Action::Down, fake_status, &reads);
    expect(menu.row == 6, "quick moved past the seven controls");
    zlyme::apply_action(&menu, zlyme::Action::Back, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Home && menu.row == 2, "back did not return to quick");
    zlyme::apply_action(&menu, zlyme::Action::Menu, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Quick && menu.row == 0, "the menu button did not open quick");
    zlyme::apply_action(&menu, zlyme::Action::Menu, fake_status, &reads);
    expect(menu.screen == zlyme::Screen::Home, "the menu button did not close quick");
    zlyme::Model games;
    games.screen = zlyme::Screen::Games;
    games.row = 4;
    games.list_count = 9;
    zlyme::apply_action(&games, zlyme::Action::Menu, fake_status, &reads);
    expect(games.screen == zlyme::Screen::Quick, "menu did not open quick from games");
    zlyme::apply_action(&games, zlyme::Action::Back, fake_status, &reads);
    expect(games.screen == zlyme::Screen::Games && games.row == 4 && games.list_count == 9,
           "closing quick did not return to the game list");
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
    settings.row = 3;
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Settings && settings.row == 0, "settings did not open");
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Appearance, "appearance did not open");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Down, fake_status, &reads);
    zlyme::apply_action(&settings, zlyme::Action::Confirm, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::About, "about did not open");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Settings && settings.row == 1, "about did not return to its row");
    zlyme::apply_action(&settings, zlyme::Action::Back, fake_status, &reads);
    expect(settings.screen == zlyme::Screen::Home && settings.row == 3, "settings did not return home");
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
