// Opt-in native shell. Original work, MIT.
// The colours are a foundation fallback, not the approved ZlymeUI theme.
// No prototype palette, font, or artwork is included. Text waits for an
// approved font. NextUI stays the product frontend.

#include "shell_view.h"

#include "deadline.h"
#include "os_status.h"

#include "RmlUi_Backend.h"

#include <RmlUi/Core/Context.h>
#include <RmlUi/Core/Core.h>
#include <RmlUi/Core/ElementDocument.h>

#include <SDL3/SDL.h>

#include <atomic>
#include <cstdint>
#include <iostream>
#include <string>
#include <vector>

namespace zlyme {
namespace {

Model model;
bool dirty = true;
std::atomic<bool> quit_key{false};
std::atomic<bool> accept_pad{false};
std::atomic<int> pending_pad{-1};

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

Status read_for_model(void* /*ctx*/) {
    return read_os_status();
}

bool on_key(Rml::Context* /*context*/, Rml::Input::KeyIdentifier key, int /*modifier*/,
            float /*scale*/, bool /*priority*/) {
    Action action = Action::Tick;
    switch (key) {
    case Rml::Input::KI_UP:
        action = Action::Up;
        break;
    case Rml::Input::KI_DOWN:
        action = Action::Down;
        break;
    case Rml::Input::KI_RETURN:
        action = Action::Confirm;
        break;
    case Rml::Input::KI_BACK:
        action = Action::Back;
        break;
    case Rml::Input::KI_ESCAPE:
        action = Action::Quit;
        break;
    default:
        return true;
    }
    const Screen before = model.screen;
    const int row = model.row;
    const bool known = model.status.known;
    apply_action(&model, action, read_for_model, nullptr);
    if (model.quit)
        quit_key.store(true);
    if (model.screen != before || model.row != row || model.status.known != known)
        dirty = true;
    return true;
}

bool watch_pad(void* /*userdata*/, SDL_Event* event) {
    if (!accept_pad.load())
        return false;
    if (event == nullptr || event->type != SDL_EVENT_GAMEPAD_BUTTON_DOWN)
        return false;
    int action = -1;
    switch (event->gbutton.button) {
    case SDL_GAMEPAD_BUTTON_DPAD_UP:
        action = static_cast<int>(Action::Up);
        break;
    case SDL_GAMEPAD_BUTTON_DPAD_DOWN:
        action = static_cast<int>(Action::Down);
        break;
    case SDL_GAMEPAD_BUTTON_SOUTH:
        action = static_cast<int>(Action::Confirm);
        break;
    case SDL_GAMEPAD_BUTTON_EAST:
        action = static_cast<int>(Action::Back);
        break;
    default:
        return false;
    }
    pending_pad.store(action);
    return false;
}

std::string document_rml() {
    const char* bg = "#1a1c1f";
    const char* on = "#d7d2c8";
    const char* off = "#3d4450";
    std::string body = "<body>";
    if (model.screen == Screen::Home) {
        body += "<div id=\"a\"/><div id=\"b\"/>";
    } else if (model.screen == Screen::Library) {
        body += "<div id=\"library\"/>";
    } else if (model.status.known) {
        body += "<div id=\"volume\"/><div id=\"brightness\"/>";
    } else {
        body += "<div id=\"unknown\"/>";
    }
    body += "</body>";
    std::string style = "body { width: 640px; height: 480px; background-color: ";
    style += bg;
    style += "; }";
    auto bar = [&](const char* id, int top, const char* color) {
        style += std::string(id) + " { position: absolute; left: 24px; top: " + std::to_string(top) +
                 "px; width: 592px; height: 72px; background-color: " + color + "; }";
    };
    if (model.screen == Screen::Home) {
        bar("#a", 24, model.row == 0 ? on : off);
        bar("#b", 112, model.row == 1 ? on : off);
    } else if (model.screen == Screen::Library) {
        bar("#library", 24, on);
    } else if (model.status.known) {
        bar("#volume", 24, on);
        bar("#brightness", 112, off);
    } else {
        bar("#unknown", 24, off);
    }
    return "<rml><head><title>Zlyme</title><style>" + style + "</style></head>" + body + "</rml>";
}

bool present(std::string* err) {
    int count = 0;
    SDL_Window** windows = SDL_GetWindows(&count);
    if (windows == nullptr || count != 1 || windows[0] == nullptr) {
        SDL_free(windows);
        *err = "renderer identity is ambiguous";
        return false;
    }
    SDL_Renderer* renderer = SDL_GetRenderer(windows[0]);
    SDL_free(windows);
    if (renderer == nullptr) {
        *err = "the window has no renderer";
        return false;
    }
    if (!SDL_RenderPresent(renderer)) {
        *err = SDL_GetError();
        return false;
    }
    return true;
}

}  // namespace

int shell_main() {
    SDL_SetHint(SDL_HINT_RENDER_DRIVER, "opengles2");
    if (!Backend::Initialize("Zlyme", 640, 480, false)) {
        std::cerr << "zlyme-ui: display init failed: " << SDL_GetError() << '\n';
        return 1;
    }
    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD))
        std::cerr << "zlyme-ui: gamepad subsystem unavailable: " << SDL_GetError() << '\n';
    const bool watch = SDL_AddEventWatch(watch_pad, nullptr);
    std::vector<OpenPad> pads;
    refresh_gamepads(&pads);
    bool presented = false;
    int status = 0;
    bool rml = false;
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
        context = Rml::CreateContext("shell", Rml::Vector2i(640, 480));
        if (context == nullptr) {
            std::cerr << "zlyme-ui: context failed\n";
            status = 1;
        }
    }
    Rml::ElementDocument* document = nullptr;
    if (status == 0) {
        while (!model.quit && !quit_key.load()) {
            refresh_gamepads(&pads);
            const int pad = pending_pad.exchange(-1);
            if (pad >= 0) {
                const Screen before = model.screen;
                const int row = model.row;
                const bool known = model.status.known;
                apply_action(&model, static_cast<Action>(pad), read_for_model, nullptr);
                if (model.quit)
                    quit_key.store(true);
                if (model.screen != before || model.row != row || model.status.known != known)
                    dirty = true;
            }
            apply_action(&model, Action::Tick, read_for_model, nullptr);
            if (dirty) {
                if (document != nullptr)
                    document->Close();
                const std::string rml_text = document_rml();
                document = context->LoadDocumentFromMemory(rml_text, "shell.rml");
                if (document == nullptr) {
                    std::cerr << "zlyme-ui: document failed\n";
                    status = 1;
                    break;
                }
                document->Show();
                dirty = false;
            }
            if (!Backend::ProcessEvents(context, on_key, false) || model.quit || quit_key.load())
                break;
            context->Update();
            Backend::BeginFrame();
            context->Render();
            std::string err;
            if (!present(&err)) {
                std::cerr << "zlyme-ui: " << err << '\n';
                status = 1;
                break;
            }
            if (!presented) {
                presented = true;
                accept_pad.store(true);
            }
            const auto start = static_cast<std::uint64_t>(SDL_GetTicks());
            const Deadline deadline = next_deadline(context->GetNextUpdateDelay(), start);
            const int wait = wait_ms(deadline, static_cast<std::uint64_t>(SDL_GetTicks()));
            if (wait < 0) {
                if (!SDL_WaitEvent(nullptr)) {
                    status = 1;
                    break;
                }
            } else if (wait > 0) {
                SDL_WaitEventTimeout(nullptr, wait);
            }
        }
    }
    if (document != nullptr)
        document->Close();
    if (rml)
        Rml::Shutdown();
    if (watch)
        SDL_RemoveEventWatch(watch_pad, nullptr);
    for (const OpenPad& pad : pads)
        SDL_CloseGamepad(pad.pad);
    Backend::Shutdown();
    std::cerr << "zlyme-ui: shell exit status " << status << "\n";
    return status;
}

}  // namespace zlyme
