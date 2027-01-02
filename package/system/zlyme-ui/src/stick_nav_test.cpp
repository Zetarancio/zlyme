#include "stick_nav.h"

#include <cstdio>
#include <cstdlib>

namespace {

void expect(bool ok, const char* message) {
    if (!ok) {
        std::fprintf(stderr, "stick-nav: %s\n", message);
        std::exit(1);
    }
}

}  // namespace

int main() {
    zlyme::StickNav nav;
    expect(zlyme::stick_abs(-32768) == 32768, "axis minimum absolute value failed");
    expect(zlyme::stick_abs(32767) == 32767, "axis maximum absolute value failed");
    expect(zlyme::stick_tick(&nav, 2000, -1500, 0, false) == zlyme::StickAction::None,
           "centered noise moved");
    expect(zlyme::stick_tick(&nav, 12000, 0, 10, false) == zlyme::StickAction::None,
           "partial tilt moved before the press threshold");
    expect(zlyme::stick_tick(&nav, 16000, 0, 20, false) == zlyme::StickAction::Right,
           "press threshold did not enter");
    expect(zlyme::stick_tick(&nav, 12000, 0, 30, false) == zlyme::StickAction::None,
           "held stick repeated before the delay");
    expect(zlyme::stick_tick(&nav, 12000, 0, 320, false) == zlyme::StickAction::Right,
           "hysteresis released a held direction above the release threshold");
    expect(zlyme::stick_tick(&nav, 9000, 0, 330, false) == zlyme::StickAction::None,
           "release threshold did not stop");
    expect(nav.armed, "release did not re-arm");
    expect(zlyme::stick_tick(&nav, 20000, 0, 340, false) == zlyme::StickAction::Right,
           "positive full tilt did not move");
    expect(zlyme::stick_tick(&nav, 20000, 0, 350, false) == zlyme::StickAction::None,
           "held stick repeated before the delay");
    expect(zlyme::stick_tick(&nav, 20000, 0, 640, false) == zlyme::StickAction::Right,
           "held stick did not repeat");
    expect(zlyme::stick_tick(&nav, -20000, 0, 650, false) == zlyme::StickAction::Left,
           "direction reversal failed");
    expect(zlyme::stick_tick(&nav, 0, 0, 660, false) == zlyme::StickAction::None, "neutral did not stop");
    expect(zlyme::stick_tick(&nav, 0, -22000, 670, false) == zlyme::StickAction::Up, "up tilt failed");
    expect(zlyme::stick_tick(&nav, 0, 22000, 680, false) == zlyme::StickAction::Down, "down tilt failed");
    expect(zlyme::stick_tick(&nav, -22000, -18000, 690, false) == zlyme::StickAction::Left,
           "diagonal did not pick the dominant axis");
    expect(zlyme::stick_tick(&nav, -18000, -22000, 700, false) == zlyme::StickAction::Up,
           "diagonal did not prefer the larger vertical axis");
    zlyme::stick_reset(&nav);
    expect(zlyme::stick_tick(&nav, 32767, 0, 0, false) == zlyme::StickAction::Right,
           "positive axis maximum failed");
    zlyme::stick_reset(&nav);
    expect(zlyme::stick_tick(&nav, -32768, 0, 10, false) == zlyme::StickAction::Left,
           "full left deflection failed");
    zlyme::stick_reset(&nav);
    expect(zlyme::stick_tick(&nav, 0, -32768, 20, false) == zlyme::StickAction::Up,
           "full up deflection failed");
    zlyme::stick_reset(&nav);
    expect(zlyme::stick_tick(&nav, 0, 32767, 30, false) == zlyme::StickAction::Down,
           "full down deflection failed");
    zlyme::stick_reset(&nav);
    expect(zlyme::stick_tick(&nav, 24000, 0, 0, true) == zlyme::StickAction::None,
           "stick moved while the D-pad was held");
    expect(zlyme::stick_tick(&nav, 24000, 0, 10, false) == zlyme::StickAction::None,
           "stick moved before returning to neutral after D-pad");
    expect(zlyme::stick_tick(&nav, 0, 0, 20, false) == zlyme::StickAction::None, "re-arm neutral failed");
    expect(zlyme::stick_tick(&nav, -24000, 0, 30, false) == zlyme::StickAction::Left, "left after re-arm failed");
    zlyme::stick_reset(&nav);
    expect(nav.held == zlyme::StickAction::None && nav.armed, "reset left stale axis state");
    zlyme::DpadNav dpad;
    expect(zlyme::dpad_press(&dpad, zlyme::StickAction::Down, 0) == zlyme::StickAction::Down,
           "D-pad press did not move immediately");
    expect(zlyme::dpad_tick(&dpad, zlyme::StickAction::Down, 20) == zlyme::StickAction::None,
           "held D-pad repeated before the delay");
    expect(zlyme::dpad_tick(&dpad, zlyme::StickAction::Down, 300) == zlyme::StickAction::Down,
           "held D-pad did not repeat");
    expect(zlyme::dpad_tick(&dpad, zlyme::StickAction::Down, 350) == zlyme::StickAction::None,
           "D-pad repeated before the interval");
    expect(zlyme::dpad_tick(&dpad, zlyme::StickAction::Down, 400) == zlyme::StickAction::Down,
           "D-pad did not repeat on the interval");
    expect(zlyme::dpad_tick(&dpad, zlyme::StickAction::Up, 410) == zlyme::StickAction::Up,
           "D-pad direction change did not move immediately");
    expect(zlyme::dpad_tick(&dpad, zlyme::StickAction::None, 420) == zlyme::StickAction::None,
           "D-pad release did not stop");
    zlyme::dpad_reset(&dpad);
    expect(dpad.held == zlyme::StickAction::None, "D-pad reset left a held direction");
    std::puts("stick-nav ok");
    return 0;
}
