// Opt-in SDL3/RmlUi tracer. Original work, MIT.
// NextUI stays the frontend. Nothing in the boot path starts this program.

#include "deadline.h"
#include "frame_loop.h"
#include "screenshot_path.h"
#include "shell_view.h"

#include "RmlUi_Backend.h"

#include <RmlUi/Core/Context.h>
#include <RmlUi/Core/Core.h>
#include <RmlUi/Core/ElementDocument.h>

#include <SDL3/SDL.h>

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>

namespace {

std::atomic<bool> controller_exit{false};
std::atomic<bool> accept_pad_exit{false};
std::atomic<bool> exit_requested{false};

bool watch_controller(void* /*userdata*/, SDL_Event* event) {
    // The first pump reports buttons that were already down when the pad
    // opened, including the button that launched this pak. Those are not
    // an exit. A press after the first presented frame is.
    if (event != nullptr && event->type == SDL_EVENT_GAMEPAD_BUTTON_DOWN && accept_pad_exit.load())
        controller_exit.store(true);
    return false;
}

bool on_key(Rml::Context* /*context*/, Rml::Input::KeyIdentifier key, int /*modifier*/,
            float /*scale*/, bool /*priority*/) {
    if (key == Rml::Input::KI_ESCAPE) {
        exit_requested.store(true);
        Backend::RequestExit();
        return false;
    }
    return true;
}

bool parse_frames_value(const char* text, int* frames) {
    char* end = nullptr;
    const long value = std::strtol(text, &end, 10);
    if (end == text || *end != '\0' || value < 1 || value > 10000)
        return false;
    *frames = static_cast<int>(value);
    return true;
}

bool parse_args(int argc, char** argv, int* frames, std::string* screenshot) {
    *frames = 0;
    screenshot->clear();
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--frames") {
            if (i + 1 >= argc || !parse_frames_value(argv[++i], frames))
                return false;
        } else if (arg == "--screenshot") {
            if (i + 1 >= argc || argv[i + 1][0] == '\0')
                return false;
            *screenshot = argv[++i];
        } else {
            return false;
        }
    }
    return true;
}

struct OpenPad {
    SDL_JoystickID id;
    SDL_Gamepad* pad;
};

void refresh_gamepads(std::vector<OpenPad>* pads) {
    int count = 0;
    SDL_JoystickID* ids = SDL_GetGamepads(&count);
    if (ids == nullptr)
        count = 0;
    for (size_t i = 0; i < pads->size();) {
        bool live = false;
        for (int n = 0; n < count; ++n) {
            if ((*pads)[i].id == ids[n]) {
                live = true;
                break;
            }
        }
        if (live) {
            ++i;
            continue;
        }
        SDL_CloseGamepad((*pads)[i].pad);
        pads->erase(pads->begin() + static_cast<std::ptrdiff_t>(i));
    }
    for (int n = 0; n < count; ++n) {
        bool seen = false;
        for (const OpenPad& have : *pads) {
            if (have.id == ids[n]) {
                seen = true;
                break;
            }
        }
        if (seen)
            continue;
        if (SDL_Gamepad* pad = SDL_OpenGamepad(ids[n]))
            pads->push_back(OpenPad{ids[n], pad});
    }
    SDL_free(ids);
}

bool sole_target(SDL_Window** window, SDL_Renderer** renderer, std::string* err) {
    int count = 0;
    SDL_Window** windows = SDL_GetWindows(&count);
    if (windows == nullptr || count != 1 || windows[0] == nullptr) {
        SDL_free(windows);
        *err = "renderer identity is ambiguous";
        return false;
    }
    SDL_Renderer* found = SDL_GetRenderer(windows[0]);
    SDL_Window* found_window = windows[0];
    SDL_free(windows);
    if (found == nullptr) {
        *err = "the window has no renderer";
        return false;
    }
    *window = found_window;
    *renderer = found;
    return true;
}

struct FrameFacts {
    std::string renderer;
    int window_w = 0;
    int window_h = 0;
    int output_w = 0;
    int output_h = 0;
    int shot_w = 0;
    int shot_h = 0;
    bool have = false;
};

FrameFacts frame_facts;

bool write_screenshot(SDL_Renderer* renderer, const std::string& path, std::string* err) {
    SDL_Surface* surface = SDL_RenderReadPixels(renderer, nullptr);
    if (surface == nullptr) {
        *err = SDL_GetError();
        return false;
    }
    frame_facts.shot_w = surface->w;
    frame_facts.shot_h = surface->h;
    const bool saved = save_png_exclusive(surface, path, err);
    SDL_DestroySurface(surface);
    return saved;
}

bool present_frame(bool capture, const std::string& path, bool* captured, std::string* err) {
    SDL_Window* window = nullptr;
    SDL_Renderer* renderer = nullptr;
    if (!sole_target(&window, &renderer, err))
        return false;
    if (!frame_facts.have) {
        if (const char* name = SDL_GetRendererName(renderer))
            frame_facts.renderer = name;
        SDL_GetWindowSize(window, &frame_facts.window_w, &frame_facts.window_h);
        SDL_GetCurrentRenderOutputSize(renderer, &frame_facts.output_w, &frame_facts.output_h);
        frame_facts.have = true;
    }
    if (capture && !*captured) {
        if (!write_screenshot(renderer, path, err))
            return false;
        *captured = true;
    }
    if (!SDL_RenderPresent(renderer)) {
        *err = SDL_GetError();
        return false;
    }
    return true;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc >= 2 && std::string(argv[1]) == "--shell") {
        if (argc != 2) {
            std::cerr << "usage: zlyme-ui --shell\n";
            return 2;
        }
        return zlyme::shell_main();
    }
    int frames = 0;
    std::string screenshot;
    if (!parse_args(argc, argv, &frames, &screenshot)) {
        std::cerr << "usage: zlyme-ui [--frames N] [--screenshot PATH]\n";
        return 2;
    }

    const auto started = std::chrono::steady_clock::now();
    // KMSDRM on the Flip uses GLES. Do not select a desktop GL renderer.
    SDL_SetHint(SDL_HINT_RENDER_DRIVER, "opengles2");

    if (!Backend::Initialize("Zlyme", 640, 480, false)) {
        std::cerr << "zlyme-ui: display init failed: " << SDL_GetError() << '\n';
        return 1;
    }

    if (const char* video = SDL_GetCurrentVideoDriver())
        std::cerr << "zlyme-ui: video driver " << video << '\n';
    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD))
        std::cerr << "zlyme-ui: gamepad subsystem unavailable: " << SDL_GetError() << '\n';
    const bool event_watch_added = SDL_AddEventWatch(watch_controller, nullptr);
    if (!event_watch_added)
        std::cerr << "zlyme-ui: event watch unavailable: " << SDL_GetError() << '\n';
    std::vector<OpenPad> pads;
    refresh_gamepads(&pads);

    int status = 0;
    bool rml = false;
    Rml::ElementDocument* document = nullptr;

    Rml::SetSystemInterface(Backend::GetSystemInterface());
    Rml::SetRenderInterface(Backend::GetRenderInterface());
    if (!Rml::Initialise()) {
        std::cerr << "zlyme-ui: RmlUi init failed\n";
        status = 1;
    } else {
        rml = true;
    }

    Rml::Context* context = nullptr;
    if (status == 0) {
        context = Rml::CreateContext("main", Rml::Vector2i(640, 480));
        if (context == nullptr) {
            std::cerr << "zlyme-ui: context failed\n";
            status = 1;
        }
    }

    if (status == 0) {
        // No font and no image. The marks are asymmetric so a later
        // capture can show orientation, clipping, and which edges were drawn.
        static constexpr char kDocument[] =
            "<rml><head><title>Zlyme</title><style>"
            "body { width: 640px; height: 480px; background-color: #102018; }"
            "#west { position: absolute; left: 0px; top: 0px; width: 36px; height: 480px;"
            " background-color: #e8d44d; }"
            "#mark { position: absolute; left: 64px; top: 28px; width: 148px; height: 84px;"
            " background-color: #3aa0d8; }"
            "#corner { position: absolute; left: 588px; top: 12px; width: 40px; height: 40px;"
            " background-color: #f4f1e8; }"
            "#south { position: absolute; left: 64px; top: 440px; width: 520px; height: 24px;"
            " background-color: #d24b3a; }"
            "</style></head><body>"
            "<div id=\"west\"/><div id=\"mark\"/><div id=\"corner\"/><div id=\"south\"/>"
            "</body></rml>";
        document = context->LoadDocumentFromMemory(kDocument, "tracer.rml");
        if (document == nullptr) {
            std::cerr << "zlyme-ui: document failed\n";
            status = 1;
        }
    }

    if (status == 0) {
        document->Show();
        int shown = 0;
        bool captured = false;
        Uint64 first_present_ms = 0;
        std::string exit_reason = "loop";
        while (true) {
            refresh_gamepads(&pads);
            const bool events_ok = Backend::ProcessEvents(context, on_key, false);
            const bool leave = exit_requested.load() || controller_exit.load();
            if (stop_after_events(events_ok, leave)) {
                if (exit_requested.load())
                    exit_reason = "escape";
                else if (controller_exit.load())
                    exit_reason = "gamepad";
                else
                    exit_reason = "quit";
                break;
            }
            context->Update();
            Backend::BeginFrame();
            context->Render();
            std::string present_err;
            const bool presented = present_frame(!screenshot.empty(), screenshot, &captured, &present_err);
            if (!presented) {
                std::cerr << "zlyme-ui: " << present_err << '\n';
                exit_reason = captured ? "present-failed" : "screenshot-or-present-failed";
                status = 1;
                break;
            }
            if (count_presented_frame(presented)) {
                if (shown == 0)
                    first_present_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                                           std::chrono::steady_clock::now() - started)
                                           .count();
                ++shown;
                accept_pad_exit.store(true);
            }
            const bool leave_now = exit_requested.load() || controller_exit.load();
            if (stop_before_wait(leave_now, frames, shown)) {
                if (exit_requested.load())
                    exit_reason = "escape";
                else if (controller_exit.load())
                    exit_reason = "gamepad";
                else
                    exit_reason = "frames";
                break;
            }
            if (frames > 0) {
                SDL_WaitEventTimeout(nullptr, 17);
                continue;
            }
            const auto start = static_cast<std::uint64_t>(SDL_GetTicks());
            const zlyme::Deadline deadline = zlyme::next_deadline(context->GetNextUpdateDelay(), start);
            const int wait = zlyme::wait_ms(deadline, static_cast<std::uint64_t>(SDL_GetTicks()));
            if (wait < 0) {
                if (!SDL_WaitEvent(nullptr)) {
                    std::cerr << "zlyme-ui: event wait failed: " << SDL_GetError() << '\n';
                    exit_reason = "event-wait-failed";
                    status = 1;
                    break;
                }
            } else if (wait > 0) {
                SDL_WaitEventTimeout(nullptr, wait);
            }
        }
        if (status == 0 && !screenshot.empty() && !captured && exit_reason != "escape" &&
            exit_reason != "quit" && exit_reason != "gamepad") {
            std::cerr << "zlyme-ui: screenshot was not written\n";
            exit_reason = "screenshot-missing";
            status = 1;
        }
        std::cerr << "zlyme-ui: renderer " << (frame_facts.renderer.empty() ? "unknown" : frame_facts.renderer);
        if (!frame_facts.renderer.empty() && frame_facts.renderer != "opengles2")
            std::cerr << " differs from requested opengles2";
        std::cerr << "\n"
                  << "zlyme-ui: window " << frame_facts.window_w << "x" << frame_facts.window_h
                  << " output " << frame_facts.output_w << "x" << frame_facts.output_h
                  << " context 640x480"
                  << " screenshot-surface " << frame_facts.shot_w << "x" << frame_facts.shot_h
                  << "\n"
                  << "zlyme-ui: first-present-ms " << first_present_ms
                  << " frames " << shown
                  << " screenshot " << (screenshot.empty() ? "none" : screenshot)
                  << " captured " << (captured ? "yes" : "no")
                  << "\n"
                  << "zlyme-ui: exit " << exit_reason << " status " << status << "\n";
        std::cerr << "zlyme-ui: a renderer readback is not physical scanout\n";
    }

    if (document != nullptr)
        document->Close();
    if (rml)
        Rml::Shutdown();
    if (event_watch_added)
        SDL_RemoveEventWatch(watch_controller, nullptr);
    for (const OpenPad& pad : pads)
        SDL_CloseGamepad(pad.pad);
    Backend::Shutdown();
    return status;
}
