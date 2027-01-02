#pragma once

#include "os_status.h"

#include <atomic>
#include <cstdint>
#include <string>

namespace zlyme {

// Present: the helper searched and found pico8_64 and pico8.dat.
// Absent: the helper searched and the pair is not there.
// Failed: the helper, the search file, or the process did not finish a search.
// Unchecked: no result for this request yet.
enum class PicoAnswer { Unchecked, Present, Absent, Failed };

// Every process failure is Failed. A clean exit is Present or Absent only
// when the whole record is that one status line. A substring is Failed.
PicoAnswer classify_pico(const CommandResult& result);

// A stored answer belongs to one game and one published library scan.
bool pico_result_current(const std::string& held_key, std::uint64_t held_serial, const std::string& key,
                         std::uint64_t serial);

// One cached answer. Launch also records the backend id the request named.
struct ProbeSlot {
    bool have = false;
    bool consumed = false;
    PicoAnswer answer = PicoAnswer::Unchecked;
    std::string key;
    std::uint64_t serial = 0;
    std::string backend;
};

enum class ProbeStart { None, Display, Launch };

// Display may reuse its slot. A launch does not. consume_launch is set when
// the caller should mark that launch slot used, so the next request can retry.
struct ProbeDecision {
    PicoAnswer answer = PicoAnswer::Unchecked;
    ProbeStart start = ProbeStart::None;
    bool consume_launch = false;
    // A display probe for this game has not finished. The launch uses it
    // instead of the previous display cache.
    bool promote = false;
};

ProbeDecision decide_probe(const ProbeSlot& display, const ProbeSlot& launch, bool inflight, bool inflight_launch,
                           const std::string& inflight_key, std::uint64_t inflight_serial,
                           const std::string& inflight_backend, bool fresh, const std::string& key,
                           std::uint64_t serial, const std::string& backend);

// Present or absent. Pending and failed do not authorize any backend id.
bool pico_probe_settled(PicoAnswer answer);

// getSystemVolume is the saved percent for the active route. It is not a
// measured hardware gain. effective stays unread.
struct VolumeReadback {
    std::string saved;
    std::string effective;
};

VolumeReadback volume_readback(const CommandResult& result);

// Record that a result is ready. event_type 0, or a failed push, leaves
// expect set so the shell can wake without polling while idle.
bool signal_completion(std::uint32_t event_type, std::atomic<bool>* expect, std::atomic<bool>* dirty);

// Shell text the probe runs. Exit 0 with one pico-status line. The helper's
// own exit is inside that line: 0 present, 1 absent, anything else failed.
const char* pico_probe_shell();

}  // namespace zlyme
