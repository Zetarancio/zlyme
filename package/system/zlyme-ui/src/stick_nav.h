// Left-stick navigation for the native shell. Right stick is ignored.
// Original ZlymeUI work, MIT.
#pragma once

#include <cstdint>

namespace zlyme {

enum class StickAction { None, Up, Down, Left, Right };

struct StickNav {
    int x = 0;
    int y = 0;
    StickAction held = StickAction::None;
    std::uint64_t next_ms = 0;
    bool armed = true;
};

constexpr int kStickPress = 16000;
constexpr int kStickRelease = 10000;
// Original NextUI PAD_REPEAT_DELAY and PAD_REPEAT_INTERVAL.
constexpr std::uint64_t kDirRepeatDelayMs = 300;
constexpr std::uint64_t kDirRepeatMs = 100;
constexpr std::uint64_t kStickRepeatDelayMs = kDirRepeatDelayMs;
constexpr std::uint64_t kStickRepeatMs = kDirRepeatMs;

inline int stick_abs(int value) { return value < 0 ? -value : value; }

inline StickAction stick_direction(int x, int y, int threshold) {
    const int ax = stick_abs(x);
    const int ay = stick_abs(y);
    if (ax < threshold && ay < threshold)
        return StickAction::None;
    if (ax >= ay)
        return x < 0 ? StickAction::Left : StickAction::Right;
    return y < 0 ? StickAction::Up : StickAction::Down;
}

// dpad_held suppresses stick motion so the two sources do not double-step.
inline StickAction stick_tick(StickNav* nav, int x, int y, std::uint64_t now_ms, bool dpad_held) {
    if (nav == nullptr)
        return StickAction::None;
    nav->x = x;
    nav->y = y;
    if (dpad_held) {
        nav->held = StickAction::None;
        nav->armed = stick_direction(x, y, kStickRelease) == StickAction::None;
        return StickAction::None;
    }
    const StickAction released = stick_direction(x, y, kStickRelease);
    if (released == StickAction::None) {
        nav->held = StickAction::None;
        nav->armed = true;
        nav->next_ms = 0;
        return StickAction::None;
    }
    const StickAction pressed = stick_direction(x, y, kStickPress);
    if (nav->held == StickAction::None) {
        if (!nav->armed || pressed == StickAction::None)
            return StickAction::None;
        nav->held = pressed;
        nav->armed = false;
        nav->next_ms = now_ms + kStickRepeatDelayMs;
        return pressed;
    }
    if (pressed != StickAction::None && pressed != nav->held) {
        nav->held = pressed;
        nav->next_ms = now_ms + kStickRepeatDelayMs;
        return pressed;
    }
    if (now_ms >= nav->next_ms) {
        nav->next_ms = now_ms + kStickRepeatMs;
        return nav->held;
    }
    return StickAction::None;
}

inline void stick_reset(StickNav* nav) {
    if (nav == nullptr)
        return;
    *nav = StickNav{};
}

struct DpadNav {
    StickAction held = StickAction::None;
    std::uint64_t next_ms = 0;
};

inline StickAction dpad_press(DpadNav* nav, StickAction direction, std::uint64_t now_ms) {
    if (nav == nullptr || direction == StickAction::None)
        return StickAction::None;
    nav->held = direction;
    nav->next_ms = now_ms + kDirRepeatDelayMs;
    return direction;
}

inline StickAction dpad_tick(DpadNav* nav, StickAction direction, std::uint64_t now_ms) {
    if (nav == nullptr)
        return StickAction::None;
    if (direction == StickAction::None) {
        nav->held = StickAction::None;
        nav->next_ms = 0;
        return StickAction::None;
    }
    if (nav->held == StickAction::None) {
        nav->held = direction;
        nav->next_ms = now_ms + kDirRepeatDelayMs;
        return direction;
    }
    if (direction != nav->held) {
        nav->held = direction;
        nav->next_ms = now_ms + kDirRepeatDelayMs;
        return direction;
    }
    if (now_ms >= nav->next_ms) {
        nav->next_ms = now_ms + kDirRepeatMs;
        return nav->held;
    }
    return StickAction::None;
}

inline void dpad_reset(DpadNav* nav) {
    if (nav == nullptr)
        return;
    *nav = DpadNav{};
}

}  // namespace zlyme
