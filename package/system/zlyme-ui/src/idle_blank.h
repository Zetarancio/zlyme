#pragma once

#include <cstdint>

namespace zlyme {

enum class IdlePhase { Active, Blanking, Blanked, Waking, Failed };

struct IdleBlank {
    IdlePhase phase = IdlePhase::Active;
    int timeout_s = 0;
    std::uint32_t last_input = 0;
    std::uint32_t blanked_at = 0;
    bool wake_requested = false;
    bool suppress_until_release = false;
};

void idle_note_input(IdleBlank* idle, std::uint32_t now);
bool idle_consume_wake(IdleBlank* idle, std::uint32_t now);
bool idle_should_blank(const IdleBlank& idle, std::uint32_t now);
bool idle_should_unblank(const IdleBlank& idle);
void idle_begin_blank(IdleBlank* idle);
void idle_begin_unblank(IdleBlank* idle);
void idle_complete(IdleBlank* idle, bool ok, std::uint32_t now);
bool idle_screen_blanked(const IdleBlank& idle);

}  // namespace zlyme
