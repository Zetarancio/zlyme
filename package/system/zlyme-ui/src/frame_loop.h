#pragma once

// The RmlUi SDL backend returns the running flag it sampled before the
// event that requested exit. The tracer has to notice that request itself.

inline bool stop_after_events(bool events_ok, bool exit_requested) {
    return !events_ok || exit_requested;
}

inline bool stop_before_wait(bool exit_requested, int frames, int shown) {
    if (exit_requested)
        return true;
    if (frames > 0 && shown >= frames)
        return true;
    return false;
}

inline bool count_presented_frame(bool presented) {
    return presented;
}
