#include "idle_blank.h"

namespace zlyme {

void idle_note_input(IdleBlank* idle, std::uint32_t now) {
    if (idle == nullptr)
        return;
    idle->last_input = now;
    if (idle->phase == IdlePhase::Failed) {
        idle->phase = IdlePhase::Blanked;
        idle->wake_requested = true;
    }
}

bool idle_consume_wake(IdleBlank* idle, std::uint32_t now) {
    if (idle == nullptr)
        return false;
    if (idle->phase != IdlePhase::Blanked && idle->phase != IdlePhase::Blanking &&
        idle->phase != IdlePhase::Waking && idle->phase != IdlePhase::Failed)
        return false;
    idle->last_input = now;
    idle->wake_requested = true;
    idle->suppress_until_release = true;
    return true;
}

bool idle_should_blank(const IdleBlank& idle, std::uint32_t now) {
    if (idle.phase != IdlePhase::Active || idle.timeout_s <= 0)
        return false;
    if (idle.last_input == 0)
        return false;
    return now - idle.last_input >= static_cast<std::uint32_t>(idle.timeout_s) * 1000u;
}

bool idle_should_unblank(const IdleBlank& idle) {
    if (idle.phase == IdlePhase::Failed && idle.wake_requested)
        return true;
    return idle.phase == IdlePhase::Blanked && (idle.wake_requested || idle.last_input > idle.blanked_at);
}

void idle_begin_blank(IdleBlank* idle) {
    if (idle != nullptr)
        idle->phase = IdlePhase::Blanking;
}

void idle_begin_unblank(IdleBlank* idle) {
    if (idle != nullptr)
        idle->phase = IdlePhase::Waking;
}

void idle_complete(IdleBlank* idle, bool ok, std::uint32_t now) {
    if (idle == nullptr)
        return;
    if (idle->phase == IdlePhase::Blanking) {
        if (ok) {
            idle->phase = IdlePhase::Blanked;
            idle->blanked_at = now;
        } else {
            idle->phase = IdlePhase::Failed;
        }
        return;
    }
    if (idle->phase == IdlePhase::Waking || (idle->phase == IdlePhase::Failed && idle->wake_requested)) {
        idle->phase = ok ? IdlePhase::Active : IdlePhase::Failed;
        if (ok)
            idle->wake_requested = false;
    }
}

bool idle_screen_blanked(const IdleBlank& idle) {
    return idle.phase == IdlePhase::Blanked || idle.phase == IdlePhase::Waking;
}

}  // namespace zlyme
