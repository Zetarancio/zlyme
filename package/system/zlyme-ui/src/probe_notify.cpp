#include "probe_result.h"

#include <SDL3/SDL.h>

namespace zlyme {

bool signal_completion(std::uint32_t event_type, std::atomic<bool>* expect, std::atomic<bool>* dirty) {
    if (dirty != nullptr)
        dirty->store(true);
    if (expect != nullptr)
        expect->store(true);
    if (event_type == 0)
        return false;
    SDL_Event event{};
    event.type = event_type;
    if (!SDL_PushEvent(&event))
        return false;
    return true;
}

}  // namespace zlyme
