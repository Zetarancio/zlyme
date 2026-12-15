#include "probe_result.h"

#include <SDL3/SDL.h>

namespace zlyme {
namespace {

bool has_status(const std::string& output, const char* status) {
    return output.find(status) != std::string::npos;
}

}  // namespace

PicoAnswer classify_pico(const CommandResult& result) {
    if (!result.started || !result.finished || result.killed || result.truncated || result.io_error ||
        result.kill_failed || result.wait_failed || result.status != 0)
        return PicoAnswer::Failed;
    const bool present = has_status(result.output, "pico-status=present");
    const bool absent = has_status(result.output, "pico-status=absent");
    const bool failed = has_status(result.output, "pico-status=failed");
    if (present && !absent && !failed)
        return PicoAnswer::Present;
    if (absent && !present && !failed)
        return PicoAnswer::Absent;
    return PicoAnswer::Failed;
}

bool pico_result_current(const std::string& held_key, std::uint64_t held_serial, const std::string& key,
                         std::uint64_t serial) {
    return !key.empty() && held_key == key && held_serial == serial;
}

bool pico_probe_settled(PicoAnswer answer) {
    return answer == PicoAnswer::Present || answer == PicoAnswer::Absent;
}

VolumeReadback volume_readback(const CommandResult& result) {
    VolumeReadback lines;
    lines.effective = "hardware unread";
    int number = -1;
    if (!parse_tool_number(result, 100, &number))
        lines.saved = "readback failed";
    else
        lines.saved = "saved " + std::to_string(number);
    return lines;
}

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

const char* pico_probe_shell() {
    return "rt=${ZLYME_PICO_RUNTIME:-/usr/share/zlyme/pico-runtime.sh}\n"
           "if [ ! -r \"$rt\" ]; then\n"
           "\tprintf '%s\\n' 'pico-status=failed'\n"
           "\texit 0\n"
           "fi\n"
           ". \"$rt\" || {\n"
           "\tprintf '%s\\n' 'pico-status=failed'\n"
           "\texit 0\n"
           "}\n"
           "zlyme_pico_any\n"
           "rc=$?\n"
           "if [ \"$rc\" -eq 0 ]; then\n"
           "\tprintf '%s\\n' 'pico-status=present'\n"
           "elif [ \"$rc\" -eq 1 ]; then\n"
           "\tprintf '%s\\n' 'pico-status=absent'\n"
           "else\n"
           "\tprintf '%s\\n' 'pico-status=failed'\n"
           "fi\n"
           "exit 0\n";
}

}  // namespace zlyme
