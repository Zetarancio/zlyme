#include "frame_loop.h"

#include <iostream>

int main() {
    bool ok = true;
    auto require = [&](bool condition, const char* message) {
        if (!condition) {
            std::cerr << message << '\n';
            ok = false;
        }
    };
    // The backend still returns true after RequestExit. The flag must stop the loop.
    require(stop_after_events(true, true), "exit flag stops before another wait");
    require(!stop_after_events(true, false), "a live backend without an exit request continues");
    require(stop_after_events(false, false), "a backend that already stopped is terminal");
    require(stop_before_wait(true, 0, 0), "exit flag skips the idle wait");
    require(stop_before_wait(false, 2, 2), "a finished frame budget skips the wait");
    require(!stop_before_wait(false, 2, 1), "an unfinished frame budget may wait");
    require(!stop_before_wait(false, 0, 5), "interactive mode does not stop for a frame count");
    require(count_presented_frame(true), "a successful present counts");
    require(!count_presented_frame(false), "a failed present does not count");
    return ok ? 0 : 1;
}
