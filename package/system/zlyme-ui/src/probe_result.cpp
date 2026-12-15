#include "probe_result.h"

namespace zlyme {
namespace {

std::string status_record(std::string output) {
    if (!output.empty() && output.back() == '\n')
        output.pop_back();
    if (!output.empty() && output.back() == '\r')
        output.pop_back();
    return output;
}

bool same_request(const ProbeSlot& slot, const std::string& key, std::uint64_t serial, const std::string& backend,
                  bool use_backend) {
    if (!slot.have || key.empty() || slot.key != key || slot.serial != serial)
        return false;
    return !use_backend || slot.backend == backend;
}

}  // namespace

PicoAnswer classify_pico(const CommandResult& result) {
    if (!result.started || !result.finished || result.killed || result.truncated || result.io_error ||
        result.kill_failed || result.wait_failed || result.status != 0)
        return PicoAnswer::Failed;
    const std::string record = status_record(result.output);
    if (record == "pico-status=present")
        return PicoAnswer::Present;
    if (record == "pico-status=absent")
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

ProbeDecision decide_probe(const ProbeSlot& display, const ProbeSlot& launch, bool inflight, bool inflight_launch,
                           const std::string& inflight_key, std::uint64_t inflight_serial,
                           const std::string& inflight_backend, bool fresh, const std::string& key,
                           std::uint64_t serial, const std::string& backend) {
    ProbeDecision decision;
    if (key.empty())
        return decision;
    if (fresh) {
        if (launch.have && !launch.consumed && same_request(launch, key, serial, backend, true)) {
            decision.answer = launch.answer;
            decision.consume_launch = true;
            return decision;
        }
        if (inflight && inflight_launch && inflight_key == key && inflight_serial == serial &&
            inflight_backend == backend)
            return decision;
        if (inflight && !inflight_launch && inflight_key == key && inflight_serial == serial) {
            decision.promote = true;
            return decision;
        }
        if (inflight)
            return decision;
        decision.start = ProbeStart::Launch;
        return decision;
    }
    if (same_request(display, key, serial, backend, false)) {
        decision.answer = display.answer;
        return decision;
    }
    if (inflight && !inflight_launch && inflight_key == key && inflight_serial == serial)
        return decision;
    if (inflight)
        return decision;
    decision.start = ProbeStart::Display;
    return decision;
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
