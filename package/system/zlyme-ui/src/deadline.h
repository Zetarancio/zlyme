// Adopted from ZlymeUI d9936f6ac74c40859b05e80375e8fb5e3538c934
// native/update-deadline.h blob 04da68eac420037fa7c1ae226bec9f4bd481c81e.
// Original work, MIT. The pacing rule is unchanged.

#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>
#include <optional>

namespace zlyme {
// RmlUi owns animation time and requests the next update in seconds.
// Only continuous updates (delay == 0) get a ~60 Hz pacing interval.
// Other finite deadlines are honoured, rounded up to whole milliseconds.
// Infinity means wait for input indefinitely, not a periodic polling timer.
using Deadline = std::optional<std::uint64_t>;

inline Deadline next_deadline(double delay, std::uint64_t frame_start) {
    if (!std::isfinite(delay)) return {};
    constexpr int max_wait = std::numeric_limits<int>::max();
    const auto milliseconds = delay <= 0.0 ? 17u :
        static_cast<unsigned>(std::clamp(std::ceil(delay * 1000.0), 1.0, double(max_wait)));
    // SDL monotonic milliseconds cannot practically wrap during this process.
    return frame_start + milliseconds;
}

// Milliseconds until the next minute. into_minute_ms is 0..59999.
// Zero means this instant is already the boundary, so the next wake
// is a full minute later. A short remainder still waits for this minute.
inline int clock_wait_ms(int into_minute_ms) {
    if (into_minute_ms < 0 || into_minute_ms >= 60000)
        return 60000;
    const int remain = 60000 - into_minute_ms;
    return remain < 1 ? 60000 : remain;
}

inline int wait_ms(Deadline deadline, std::uint64_t now) {
    if (!deadline) return -1;
    if (*deadline <= now) return 0;
    return static_cast<int>(std::min(*deadline - now,
        static_cast<std::uint64_t>(std::numeric_limits<int>::max())));
}
}
