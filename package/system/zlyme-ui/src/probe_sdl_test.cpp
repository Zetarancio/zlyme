#include "os_status.h"
#include "probe_result.h"

#include <SDL3/SDL.h>

#include <atomic>
#include <cstdlib>
#include <cstdio>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "probe-sdl: %s\n", msg);
        fails += 1;
    }
}

int main() {
    if (!SDL_Init(SDL_INIT_EVENTS)) {
        std::fprintf(stderr, "probe-sdl: SDL events did not start: %s\n", SDL_GetError());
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
    {
        // Production teardown joins the status thread. The host shell
        // _exit does not reach this path.
        setenv("ZLYME_UI_TOOL_ROOT", "/tmp/zlyme-ui-missing-tools", 1);
        zlyme::StatusWorker worker;
        worker.request();
        for (int i = 0; i < 100 && worker.busy(); ++i)
            SDL_Delay(20);
        expect(!worker.busy(), "the status worker did not finish");
        worker.stop();
        unsetenv("ZLYME_UI_TOOL_ROOT");
    }
    SDL_Quit();
    if (fails)
        return 1;
    std::printf("pico sdl ok\n");
    return 0;
}
