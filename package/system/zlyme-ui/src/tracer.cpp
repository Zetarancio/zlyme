// Opt-in SDL3/RmlUi tracer. Original work, MIT.
// NextUI stays the frontend. Nothing in the boot path starts this program.

#include "deadline.h"

#include "RmlUi_Backend.h"

#include <RmlUi/Core/Context.h>
#include <RmlUi/Core/Core.h>
#include <RmlUi/Core/ElementDocument.h>

#include <SDL3/SDL.h>

#include <atomic>
#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>

namespace {

std::atomic<bool> controller_exit{false};

bool watch_controller(void* /*userdata*/, SDL_Event* event) {
    if (event != nullptr && event->type == SDL_EVENT_GAMEPAD_BUTTON_DOWN)
        controller_exit.store(true);
    return false;
}

bool on_key(Rml::Context* /*context*/, Rml::Input::KeyIdentifier key, int /*modifier*/,
            float /*scale*/, bool /*priority*/) {
    if (key == Rml::Input::KI_ESCAPE) {
        Backend::RequestExit();
        return false;
    }
    return true;
}

bool parse_frames(int argc, char** argv, int* frames) {
    if (argc == 1) {
        *frames = 0;
        return true;
    }
    if (argc == 3 && std::string(argv[1]) == "--frames") {
        char* end = nullptr;
        const long value = std::strtol(argv[2], &end, 10);
        if (end == argv[2] || *end != '\0' || value < 1 || value > 10000)
            return false;
        *frames = static_cast<int>(value);
        return true;
    }
    return false;
}

std::vector<SDL_Gamepad*> open_gamepads() {
    std::vector<SDL_Gamepad*> pads;
    int count = 0;
    SDL_JoystickID* ids = SDL_GetGamepads(&count);
    if (ids == nullptr)
        return pads;
    for (int i = 0; i < count; ++i) {
        if (SDL_Gamepad* pad = SDL_OpenGamepad(ids[i]))
            pads.push_back(pad);
    }
    SDL_free(ids);
    return pads;
}

}  // namespace

int main(int argc, char** argv) {
    int frames = 0;
    if (!parse_frames(argc, argv, &frames)) {
        std::cerr << "usage: zlyme-ui [--frames N]\n";
        return 2;
    }

    // KMSDRM on the Flip uses GLES. Do not select a desktop GL renderer.
    SDL_SetHint(SDL_HINT_RENDER_DRIVER, "opengles2");

    if (!Backend::Initialize("Zlyme", 640, 480, false)) {
        std::cerr << "zlyme-ui: display init failed: " << SDL_GetError() << '\n';
        return 1;
    }

    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD))
        std::cerr << "zlyme-ui: gamepad subsystem unavailable: " << SDL_GetError() << '\n';
    SDL_AddEventWatch(watch_controller, nullptr);
    std::vector<SDL_Gamepad*> pads = open_gamepads();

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
        // No font and no image. Text and artwork wait until their notices are approved.
        static constexpr char kDocument[] =
            "<rml><head><title>Zlyme</title><style>"
            "body { width: 640px; height: 480px; background-color: #143028; }"
            "</style></head><body/></rml>";
        document = context->LoadDocumentFromMemory(kDocument, "tracer.rml");
        if (document == nullptr) {
            std::cerr << "zlyme-ui: document failed\n";
            status = 1;
        }
    }

    if (status == 0) {
        document->Show();
        int shown = 0;
        while (Backend::ProcessEvents(context, on_key, false)) {
            if (controller_exit.load())
                break;
            context->Update();
            Backend::BeginFrame();
            context->Render();
            Backend::PresentFrame();
            ++shown;
            if (frames > 0 && shown >= frames)
                break;
            // A static document reports an infinite delay. A frame budget
            // still has to wake up. Interactive mode keeps the idle wait.
            if (frames > 0) {
                SDL_WaitEventTimeout(nullptr, 17);
                continue;
            }
            const auto start = static_cast<std::uint64_t>(SDL_GetTicks());
            const zlyme::Deadline deadline = zlyme::next_deadline(context->GetNextUpdateDelay(), start);
            const int wait = zlyme::wait_ms(deadline, static_cast<std::uint64_t>(SDL_GetTicks()));
            if (wait < 0)
                SDL_WaitEvent(nullptr);
            else if (wait > 0)
                SDL_WaitEventTimeout(nullptr, wait);
        }
    }

    if (document != nullptr)
        document->Close();
    if (rml)
        Rml::Shutdown();
    SDL_RemoveEventWatch(watch_controller, nullptr);
    for (SDL_Gamepad* pad : pads)
        SDL_CloseGamepad(pad);
    Backend::Shutdown();
    return status;
}
