#pragma once

#include "shell_model.h"

#include <string>
#include <vector>

namespace zlyme {

// Native Moonlight server list. Pairing and streaming stay with the existing
// SDL2 UI until a DRM handoff path is accepted.
class MoonlightPanel {
public:
    void enter();
    void leave();
    bool active() const { return active_; }
    bool done() const { return !active_; }
    bool wants_fallback() const { return fallback_; }
    void clear_fallback() { fallback_ = false; }
    bool input(Action action);
    std::string markup() const;

private:
    bool active_ = false;
    bool fallback_ = false;
    int row_ = 0;
    std::vector<std::string> servers_;
    std::string message_;
};

}  // namespace zlyme
