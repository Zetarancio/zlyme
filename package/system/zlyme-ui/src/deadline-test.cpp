// Adopted from ZlymeUI d9936f6ac74c40859b05e80375e8fb5e3538c934
// native/update-deadline-test.cpp blob 9f9cc2c6368e76e95fcf231065f82a96d362db96.
// Original work, MIT. The include name is the only change.

#include "deadline.h"
#include <iostream>

int main() {
    using namespace zlyme;
    bool ok = true;
    auto require = [&](bool condition, const char* message) {
        if (!condition) { std::cerr << message << '\n'; ok = false; }
    };
    const auto idle = next_deadline(std::numeric_limits<double>::infinity(), 100);
    require(!idle && wait_ms(idle, 100000) == -1, "idle waits indefinitely");
    const auto active = next_deadline(0, 100);
    require(wait_ms(active, 100) == 17, "continuous update paced");
    require(wait_ms(active, 110) == 7, "render time is included in frame interval");
    require(wait_ms(active, 117) == 0 && wait_ms(active, 120) == 0, "expired deadline");
    require(wait_ms(active, 103) == 14 && wait_ms(active, 106) == 11,
            "unrelated events do not postpone a deadline");
    const auto future = next_deadline(0.125, 100);
    require(wait_ms(future, 100) == 125 && wait_ms(future, 224) == 1, "finite future deadline");
    require(wait_ms(next_deadline(0.0001, 100), 100) == 1, "round sub-ms deadline up");
    require(wait_ms(next_deadline(1e20, 100), 100) == std::numeric_limits<int>::max(),
            "clamp SDL wait range");
    return ok ? 0 : 1;
}
