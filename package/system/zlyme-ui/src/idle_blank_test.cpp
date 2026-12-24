#include "idle_blank.h"

#include <cstdio>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "idle-blank: %s\n", msg);
        fails += 1;
    }
}

int main() {
    zlyme::IdleBlank idle;
    idle.timeout_s = 1;
    zlyme::idle_note_input(&idle, 1000);
    expect(!zlyme::idle_should_blank(idle, 1500), "blanked before the deadline");
    expect(zlyme::idle_should_blank(idle, 2000), "deadline did not request blank");

    zlyme::idle_begin_blank(&idle);
    expect(idle.phase == zlyme::IdlePhase::Blanking, "blank did not enter blanking");
    expect(zlyme::idle_consume_wake(&idle, 2100), "wake during blanking was not consumed");
    zlyme::idle_complete(&idle, true, 2200);
    expect(idle.phase == zlyme::IdlePhase::Blanked, "successful blank was lost");
    expect(zlyme::idle_should_unblank(idle), "wake during blanking did not request unblank");
    expect(zlyme::idle_screen_blanked(idle), "blanked state was not visible");

    expect(zlyme::idle_consume_wake(&idle, 2300), "first wake was not consumed");
    expect(zlyme::idle_should_unblank(idle), "wake did not request unblank");
    zlyme::idle_begin_unblank(&idle);
    zlyme::idle_complete(&idle, true, 2400);
    expect(idle.phase == zlyme::IdlePhase::Active, "successful unblank did not return to active");

    zlyme::idle_begin_blank(&idle);
    zlyme::idle_complete(&idle, false, 2500);
    expect(idle.phase == zlyme::IdlePhase::Failed, "failed blank was marked successful");
    expect(!zlyme::idle_screen_blanked(idle), "failed blank claimed a blanked screen");
    zlyme::idle_note_input(&idle, 2600);
    expect(idle.phase == zlyme::IdlePhase::Blanked, "failed blank did not recover toward unblank");
    expect(zlyme::idle_should_unblank(idle), "failed blank recovery did not request unblank");

    idle.phase = zlyme::IdlePhase::Blanked;
    idle.blanked_at = 3000;
    zlyme::idle_note_input(&idle, 3100);
    zlyme::idle_begin_unblank(&idle);
    zlyme::idle_complete(&idle, false, 3200);
    expect(idle.phase == zlyme::IdlePhase::Failed, "failed unblank was marked successful");
    expect(zlyme::idle_consume_wake(&idle, 3300), "failed unblank wake was not consumed");
    expect(idle.suppress_until_release, "failed unblank did not suppress later held input");
    expect(zlyme::idle_should_unblank(idle), "failed unblank did not request recovery");

    if (fails)
        return 1;
    std::printf("idle blank ok\n");
    return 0;
}
