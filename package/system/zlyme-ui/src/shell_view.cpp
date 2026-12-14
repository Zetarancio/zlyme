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

namespace zlyme {
namespace {

Model model;
bool dirty = true;
std::atomic<bool> quit_key{false};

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
    if (event == nullptr || event->type != SDL_EVENT_GAMEPAD_BUTTON_DOWN)
        return false;
    Action action = Action::Tick;
    switch (event->gbutton.button) {
    case SDL_GAMEPAD_BUTTON_DPAD_UP:
        action = Action::Up;
        break;
    case SDL_GAMEPAD_BUTTON_DPAD_DOWN:
        action = Action::Down;
        break;
    case SDL_GAMEPAD_BUTTON_SOUTH:
        action = Action::Confirm;
        break;
    case SDL_GAMEPAD_BUTTON_EAST:
        action = Action::Back;
        break;
    default:
        return false;
    }
    const Screen before = model.screen;
    const int row = model.row;
    const bool known = model.status.known;
    apply_action(&model, action, read_for_model, nullptr);
    if (model.quit)
        quit_key.store(true);
    if (model.screen != before || model.row != row || model.status.known != known)
        dirty = true;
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
    const bool watch = SDL_AddEventWatch(watch_pad, nullptr);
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
    Backend::Shutdown();
    std::cerr << "zlyme-ui: shell exit status " << status << "\n";
    return status;
}

}  // namespace zlyme
