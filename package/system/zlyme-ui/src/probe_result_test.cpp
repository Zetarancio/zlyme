#include "probe_result.h"

#include <SDL3/SDL.h>

#include <cstdio>
#include <cstdlib>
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

int main() {
    expect(zlyme::classify_pico(clean("pico-status=present\n", 0)) == zlyme::PicoAnswer::Present,
           "a present status was not present");
    expect(zlyme::classify_pico(clean("pico-status=absent\n", 0)) == zlyme::PicoAnswer::Absent,
           "an absent status was not absent");
    expect(zlyme::classify_pico(clean("pico-status=failed\n", 0)) == zlyme::PicoAnswer::Failed,
           "a failed status was treated as absence");
    zlyme::CommandResult killed = clean("pico-status=absent\n", 1);
    killed.killed = true;
    expect(zlyme::classify_pico(killed) == zlyme::PicoAnswer::Failed, "a killed probe was absence");
    zlyme::CommandResult timed = clean("", -1);
    timed.killed = true;
    timed.wait_failed = false;
    expect(zlyme::classify_pico(timed) == zlyme::PicoAnswer::Failed, "a timeout was absence");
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
    zlyme::CommandResult not_started;
    expect(zlyme::classify_pico(not_started) == zlyme::PicoAnswer::Failed, "a probe that did not start was absence");
    expect(zlyme::classify_pico(clean("noise\n", 0)) == zlyme::PicoAnswer::Failed,
           "unrecognized output was absence");

    expect(zlyme::pico_result_current("lib\nrom\nvol", 4, "lib\nrom\nvol", 4), "the same request was stale");
    expect(!zlyme::pico_result_current("lib\nrom\nvol", 4, "lib\nother\nvol", 4),
           "another game reused the probe");
    expect(!zlyme::pico_result_current("lib\nrom\nvol", 4, "lib\nrom\nvol", 5),
           "a replaced library reused the probe");
    expect(!zlyme::pico_result_current("lib\nrom\nvol", 4, "", 4), "an empty selection reused the probe");
    expect(zlyme::pico_probe_settled(zlyme::PicoAnswer::Present) &&
               zlyme::pico_probe_settled(zlyme::PicoAnswer::Absent),
           "a finished Pico answer was not usable");
    expect(!zlyme::pico_probe_settled(zlyme::PicoAnswer::Unchecked) &&
               !zlyme::pico_probe_settled(zlyme::PicoAnswer::Failed),
           "an unfinished Pico answer authorized a backend");

    zlyme::CommandResult volume = clean("40\n", 0);
    const zlyme::VolumeReadback saved = zlyme::volume_readback(volume);
    expect(saved.saved == "saved 40" && saved.effective == "hardware unread",
           "a route percent was called a measured gain");
    zlyme::CommandResult bad_volume = clean("nope\n", 1);
    const zlyme::VolumeReadback failed_volume = zlyme::volume_readback(bad_volume);
    expect(failed_volume.saved == "readback failed" && failed_volume.effective == "hardware unread",
           "a failed volume read looked saved");

    if (SDL_Init(SDL_INIT_EVENTS) == false) {
        std::fprintf(stderr, "probe: SDL events did not start: %s\n", SDL_GetError());
        return 1;
    }
    const Uint32 event_type = SDL_RegisterEvents(1);
    expect(event_type != static_cast<Uint32>(-1), "SDL did not register an event");
    std::atomic<bool> expect_flag{false};
    std::atomic<bool> dirty{false};
    expect(zlyme::signal_completion(event_type, &expect_flag, &dirty), "the completion event was not pushed");
    expect(expect_flag.load() && dirty.load(), "a pushed completion was not marked ready");
    SDL_Event event{};
    bool saw = false;
    while (SDL_PollEvent(&event)) {
        if (event.type == event_type)
            saw = true;
    }
    expect(saw, "the completion event was not in the SDL queue");
    expect_flag.store(false);
    dirty.store(false);
    expect(!zlyme::signal_completion(0, &expect_flag, &dirty), "a missing event type looked delivered");
    expect(expect_flag.load() && dirty.load(), "a failed push left the result undisplayed");

    const char* sleep_args[] = {"/bin/sleep", "5", nullptr};
    const zlyme::CommandResult timeout = zlyme::run_bounded(sleep_args, 200, 32, nullptr);
    expect(zlyme::classify_pico(timeout) == zlyme::PicoAnswer::Failed, "a timed-out helper was absence");

    const char* root = std::getenv("ZLYME_PROBE_ROOT");
    const char* work = std::getenv("ZLYME_PROBE_WORK");
    if (root != nullptr && work != nullptr) {
        const std::string runtime = std::string(root) + "/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh";
        const std::string present_libs = std::string(work) + "/present-libs";
        const std::string absent_libs = std::string(work) + "/absent-libs";
        const std::string present = run_probe(work, present_libs, runtime, "/usr/bin");
        const std::string absent = run_probe(work, absent_libs, runtime, "/usr/bin");
        const std::string missing = run_probe(work, absent_libs, std::string(work) + "/missing-runtime.sh", "/usr/bin");
        const std::string broken = run_probe(work, absent_libs, std::string(work) + "/broken-runtime.sh", "/usr/bin");
        const std::string mktemp_failed = run_probe(work, present_libs, runtime, std::string(work) + "/bin");
        expect(zlyme::classify_pico(clean(present, 0)) == zlyme::PicoAnswer::Present, "the pair was not present");
        expect(zlyme::classify_pico(clean(absent, 0)) == zlyme::PicoAnswer::Absent, "a searched miss was not absent");
        expect(zlyme::classify_pico(clean(missing, 0)) == zlyme::PicoAnswer::Failed,
               "a missing helper was absence");
        expect(zlyme::classify_pico(clean(broken, 0)) == zlyme::PicoAnswer::Failed,
               "a helper that failed to load was absence");
        expect(zlyme::classify_pico(clean(mktemp_failed, 0)) == zlyme::PicoAnswer::Failed,
               "a failed mktemp was absence");
    }
    SDL_Quit();
    if (fails)
        return 1;
    std::printf("pico probe ok\n");
    return 0;
}
