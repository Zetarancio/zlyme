#include "probe_result.h"

#include <cstdio>
#include <fstream>
#include <string>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "probe: %s\n", msg);
        fails += 1;
    }
}

static zlyme::CommandResult clean(const std::string& output, int status) {
    zlyme::CommandResult result;
    result.started = true;
    result.finished = true;
    result.status = status;
    result.output = output;
    return result;
}

static std::string run_probe(const std::string& work, const std::string& libraries, const std::string& runtime,
                             const std::string& path_prefix) {
    const std::string script = work + "/probe.sh";
    {
        std::ofstream out(script);
        out << zlyme::pico_probe_shell();
    }
    const std::string cmd = "ZLYME_PICO_LIBRARIES='" + libraries + "' ZLYME_PICO_RUNTIME='" + runtime + "' PATH='" +
                            path_prefix + ":/usr/bin:/bin' /bin/sh '" + script + "'";
    FILE* pipe = popen(cmd.c_str(), "r");
    if (pipe == nullptr)
        return {};
    std::string output;
    char buf[128];
    while (fgets(buf, sizeof buf, pipe) != nullptr)
        output += buf;
    pclose(pipe);
    return output;
}

static zlyme::ProbeSlot slot_for(zlyme::PicoAnswer answer, const std::string& key, std::uint64_t serial,
                                 const std::string& backend) {
    zlyme::ProbeSlot slot;
    slot.have = true;
    slot.answer = answer;
    slot.key = key;
    slot.serial = serial;
    slot.backend = backend;
    return slot;
}

int main() {
    expect(zlyme::classify_pico(clean("pico-status=present\n", 0)) == zlyme::PicoAnswer::Present,
           "a present record was not present");
    expect(zlyme::classify_pico(clean("pico-status=absent\n", 0)) == zlyme::PicoAnswer::Absent,
           "an absent record was not absent");
    expect(zlyme::classify_pico(clean("pico-status=failed\n", 0)) == zlyme::PicoAnswer::Failed,
           "a failed record was treated as absence");
    expect(zlyme::classify_pico(clean("pico-status=presently\n", 0)) == zlyme::PicoAnswer::Failed,
           "a longer status word was accepted");
    expect(zlyme::classify_pico(clean("note pico-status=present\n", 0)) == zlyme::PicoAnswer::Failed,
           "a status substring was accepted");
    expect(zlyme::classify_pico(clean("pico-status=present\npico-status=absent\n", 0)) == zlyme::PicoAnswer::Failed,
           "two status records were accepted");
    zlyme::CommandResult killed = clean("pico-status=absent\n", 1);
    killed.killed = true;
    expect(zlyme::classify_pico(killed) == zlyme::PicoAnswer::Failed, "a killed probe was absence");
    zlyme::CommandResult io = clean("pico-status=absent\n", 0);
    io.io_error = true;
    expect(zlyme::classify_pico(io) == zlyme::PicoAnswer::Failed, "an io error was absence");
    zlyme::CommandResult truncated = clean("pico-status=absent\n", 0);
    truncated.truncated = true;
    expect(zlyme::classify_pico(truncated) == zlyme::PicoAnswer::Failed, "a truncated probe was absence");
    zlyme::CommandResult waited = clean("pico-status=absent\n", 0);
    waited.wait_failed = true;
    expect(zlyme::classify_pico(waited) == zlyme::PicoAnswer::Failed, "a failed wait was absence");
    zlyme::CommandResult kill_failed = clean("pico-status=absent\n", 0);
    kill_failed.kill_failed = true;
    expect(zlyme::classify_pico(kill_failed) == zlyme::PicoAnswer::Failed, "a failed kill was absence");
    expect(zlyme::classify_pico(zlyme::CommandResult{}) == zlyme::PicoAnswer::Failed,
           "a probe that did not start was absence");

    expect(zlyme::pico_result_current("lib\nrom\nvol", 4, "lib\nrom\nvol", 4), "the same request was stale");
    expect(!zlyme::pico_result_current("lib\nrom\nvol", 4, "lib\nother\nvol", 4), "another game reused the probe");
    expect(!zlyme::pico_result_current("lib\nrom\nvol", 4, "lib\nrom\nvol", 5), "a replaced library reused the probe");
    expect(!zlyme::pico_result_current("lib\nrom\nvol", 4, "", 4), "an empty selection reused the probe");
    expect(zlyme::pico_probe_settled(zlyme::PicoAnswer::Present) && zlyme::pico_probe_settled(zlyme::PicoAnswer::Absent),
           "a finished Pico answer was not usable");
    expect(!zlyme::pico_probe_settled(zlyme::PicoAnswer::Unchecked) &&
               !zlyme::pico_probe_settled(zlyme::PicoAnswer::Failed),
           "an unfinished Pico answer authorized a backend");

    zlyme::CommandResult volume = clean("40\n", 0);
    const zlyme::VolumeReadback saved = zlyme::volume_readback(volume);
    expect(saved.saved == "saved 40" && saved.effective == "hardware unread",
           "a route percent was called a measured gain");
    const zlyme::VolumeReadback failed_volume = zlyme::volume_readback(clean("nope\n", 1));
    expect(failed_volume.saved == "readback failed" && failed_volume.effective == "hardware unread",
           "a failed volume read looked saved");

    const std::string key = "card\nRoms/PICO/cart.p8\nvol";
    zlyme::ProbeSlot display = slot_for(zlyme::PicoAnswer::Present, key, 3, "");
    zlyme::ProbeSlot launch;
    const zlyme::ProbeDecision cached =
        zlyme::decide_probe(display, launch, false, false, "", 0, "", false, key, 3, "auto");
    expect(cached.answer == zlyme::PicoAnswer::Present && cached.start == zlyme::ProbeStart::None,
           "the display cache was not used");
    const zlyme::ProbeDecision fresh =
        zlyme::decide_probe(display, launch, false, false, "", 0, "", true, key, 3, "auto");
    expect(fresh.answer == zlyme::PicoAnswer::Unchecked && fresh.start == zlyme::ProbeStart::Launch,
           "a launch reused the display cache");
    launch = slot_for(zlyme::PicoAnswer::Absent, key, 3, "fake08");
    const zlyme::ProbeDecision other_game =
        zlyme::decide_probe(display, launch, false, false, "", 0, "", true, "card\nother\nvol", 3, "fake08");
    expect(other_game.start == zlyme::ProbeStart::Launch && other_game.answer == zlyme::PicoAnswer::Unchecked,
           "a completed probe launched another game");
    const zlyme::ProbeDecision other_backend =
        zlyme::decide_probe(display, launch, false, false, "", 0, "", true, key, 3, "native");
    expect(other_backend.start == zlyme::ProbeStart::Launch, "a probe for fake08 authorized native");
    const zlyme::ProbeDecision same =
        zlyme::decide_probe(display, launch, false, false, "", 0, "", true, key, 3, "fake08");
    expect(same.answer == zlyme::PicoAnswer::Absent && same.consume_launch, "the matching launch result was ignored");
    launch.consumed = true;
    const zlyme::ProbeDecision retry =
        zlyme::decide_probe(display, launch, false, false, "", 0, "", true, key, 3, "fake08");
    expect(retry.start == zlyme::ProbeStart::Launch && retry.answer == zlyme::PicoAnswer::Unchecked,
           "a consumed failure could not be retried");
    const zlyme::ProbeDecision promote =
        zlyme::decide_probe(display, launch, true, false, key, 3, "", true, key, 3, "auto");
    expect(promote.promote && promote.start == zlyme::ProbeStart::None, "a launch did not adopt the probe already running");
    const zlyme::ProbeDecision waiting =
        zlyme::decide_probe(display, launch, true, true, key, 3, "fake08", true, key, 3, "fake08");
    expect(waiting.start == zlyme::ProbeStart::None && waiting.answer == zlyme::PicoAnswer::Unchecked,
           "an in-flight launch started a second probe");

    const char* root = std::getenv("ZLYME_PROBE_ROOT");
    const char* work = std::getenv("ZLYME_PROBE_WORK");
    if (root == nullptr || work == nullptr) {
        std::fprintf(stderr, "probe: runtime fixtures were not provided\n");
        return 1;
    }
    const std::string runtime = std::string(root) + "/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh";
    const std::string present_libs = std::string(work) + "/present-libs";
    const std::string absent_libs = std::string(work) + "/absent-libs";
    expect(zlyme::classify_pico(clean(run_probe(work, present_libs, runtime, "/usr/bin"), 0)) ==
               zlyme::PicoAnswer::Present,
           "the pair was not present");
    expect(zlyme::classify_pico(clean(run_probe(work, absent_libs, runtime, "/usr/bin"), 0)) == zlyme::PicoAnswer::Absent,
           "a searched miss was not absent");
    std::remove((std::string(work) + "/present/Bios/PICO/pico8.dat").c_str());
    expect(zlyme::classify_pico(clean(run_probe(work, present_libs, runtime, "/usr/bin"), 0)) == zlyme::PicoAnswer::Absent,
           "removing the pair without a new library serial stayed present");
    {
        std::ofstream dat(std::string(work) + "/present/Bios/PICO/pico8.dat");
        dat << "dat";
    }
    expect(zlyme::classify_pico(clean(run_probe(work, present_libs, runtime, "/usr/bin"), 0)) ==
               zlyme::PicoAnswer::Present,
           "restoring the pair without a new library serial stayed absent");
    expect(zlyme::classify_pico(clean(run_probe(work, absent_libs, std::string(work) + "/missing-runtime.sh", "/usr/bin"),
                                      0)) == zlyme::PicoAnswer::Failed,
           "a missing helper was absence");
    expect(zlyme::classify_pico(clean(run_probe(work, absent_libs, std::string(work) + "/broken-runtime.sh", "/usr/bin"),
                                      0)) == zlyme::PicoAnswer::Failed,
           "a helper that failed to load was absence");
    expect(zlyme::classify_pico(clean(run_probe(work, present_libs, runtime, std::string(work) + "/bin"), 0)) ==
               zlyme::PicoAnswer::Failed,
           "a failed mktemp was absence");

    if (fails)
        return 1;
    std::printf("pico probe ok\n");
    return 0;
}
