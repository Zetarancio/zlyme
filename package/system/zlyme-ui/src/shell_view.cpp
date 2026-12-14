// Opt-in native shell. Original work, MIT.
// The theme files are a foundation fallback, not the approved ZlymeUI theme.
// No private prototype source or PolyForm palette is included.
// The packaged face is theme/DejaVuSans.ttf. ZLYME_UI_FONT overrides it.

#include "shell_view.h"

#include "library.h"
#include "shell_model.h"

#include "deadline.h"
#include "os_status.h"
#include "screenshot_path.h"

#include "RmlUi_Backend.h"

#include <RmlUi/Core/Context.h>
#include <RmlUi/Core/Core.h>
#include <RmlUi/Core/Element.h>
#include <RmlUi/Core/ElementDocument.h>

#include <SDL3/SDL.h>

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace zlyme {
namespace {

Model model;
bool dirty = true;
bool frame_painted = false;
int frame_nodes = 0;
std::atomic<bool> accept_pad{false};
StatusWorker* active_worker = nullptr;

enum class PadNote { Up, Down, Confirm, Back, Added, Removed };

struct Note {
    PadNote kind;
    SDL_JoystickID id;
};

std::mutex pad_mu;
std::vector<Note> pad_notes;

struct OpenPad {
    SDL_JoystickID id;
    SDL_Gamepad* pad;
};

std::string theme_dir() {
    if (const char* env = std::getenv("ZLYME_UI_THEME"))
        if (env[0] != '\0')
            return env;
    return "/usr/share/zlyme/ui";
}

void push_note(PadNote kind, SDL_JoystickID id) {
    std::lock_guard<std::mutex> lock(pad_mu);
    pad_notes.push_back(Note{kind, id});
}

bool watch_pad(void* /*userdata*/, SDL_Event* event) {
    if (event == nullptr)
        return false;
    if (event->type == SDL_EVENT_GAMEPAD_ADDED) {
        push_note(PadNote::Added, event->gdevice.which);
        return false;
    }
    if (event->type == SDL_EVENT_GAMEPAD_REMOVED) {
        push_note(PadNote::Removed, event->gdevice.which);
        return false;
    }
    if (!accept_pad.load() || event->type != SDL_EVENT_GAMEPAD_BUTTON_DOWN)
        return false;
    PadNote kind = PadNote::Up;
    switch (event->gbutton.button) {
    case SDL_GAMEPAD_BUTTON_DPAD_UP:
        kind = PadNote::Up;
        break;
    case SDL_GAMEPAD_BUTTON_DPAD_DOWN:
        kind = PadNote::Down;
        break;
    case SDL_GAMEPAD_BUTTON_SOUTH:
        kind = PadNote::Confirm;
        break;
    case SDL_GAMEPAD_BUTTON_EAST:
        kind = PadNote::Back;
        break;
    default:
        return false;
    }
    push_note(kind, event->gbutton.which);
    return false;
}

void open_current_pads(std::vector<OpenPad>* pads) {
    int count = 0;
    SDL_JoystickID* ids = SDL_GetGamepads(&count);
    if (ids == nullptr)
        return;
    for (int n = 0; n < count; ++n) {
        bool seen = false;
        for (const OpenPad& have : *pads) {
            if (have.id == ids[n]) {
                seen = true;
                break;
            }
        }
        if (!seen) {
            if (SDL_Gamepad* pad = SDL_OpenGamepad(ids[n]))
                pads->push_back(OpenPad{ids[n], pad});
        }
    }
    SDL_free(ids);
}

Status begin_pending(void* /*ctx*/) {
    if (active_worker != nullptr)
        active_worker->request();
    Status status;
    status.volume_state = Reading::Pending;
    status.brightness_state = Reading::Pending;
    return status;
}

bool on_key(Rml::Context* /*context*/, Rml::Input::KeyIdentifier key, int /*modifier*/,
            float /*scale*/, bool priority) {
    // High priority runs first. Returning false consumes the key so the
    // low-priority call does not perform the action again.
    if (!priority)
        return true;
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
    case Rml::Input::KI_ESCAPE:
        action = Action::Back;
        break;
    default:
        return true;
    }
    apply_action(&model, action, begin_pending, nullptr);
    dirty = true;
    return false;
}

void apply_note(const Note& note, std::vector<OpenPad>* pads, StatusWorker* worker) {
    if (note.kind == PadNote::Added) {
        bool seen = false;
        for (const OpenPad& have : *pads) {
            if (have.id == note.id)
                seen = true;
        }
        if (!seen) {
            if (SDL_Gamepad* pad = SDL_OpenGamepad(note.id))
                pads->push_back(OpenPad{note.id, pad});
        }
        return;
    }
    if (note.kind == PadNote::Removed) {
        for (size_t i = 0; i < pads->size(); ++i) {
            if ((*pads)[i].id != note.id)
                continue;
            SDL_CloseGamepad((*pads)[i].pad);
            pads->erase(pads->begin() + static_cast<std::ptrdiff_t>(i));
            break;
        }
        return;
    }
    Action action = Action::Up;
    if (note.kind == PadNote::Down)
        action = Action::Down;
    else if (note.kind == PadNote::Confirm)
        action = Action::Confirm;
    else if (note.kind == PadNote::Back)
        action = Action::Back;
    apply_action(&model, action, begin_pending, worker);
    dirty = true;
}

void drain_pads(std::vector<OpenPad>* pads, StatusWorker* worker) {
    std::vector<Note> notes;
    {
        std::lock_guard<std::mutex> lock(pad_mu);
        notes.swap(pad_notes);
    }
    for (const Note& note : notes)
        apply_note(note, pads, worker);
}

std::string reading_text(const char* label, Reading state, int value) {
    if (state == Reading::Ready)
        return std::string(label) + " " + std::to_string(value);
    if (state == Reading::Missing)
        return std::string(label) + " unavailable";
    return std::string(label) + " pending";
}

LibraryView library_view;
bool library_ready = false;
std::mutex library_mu;
std::thread library_thread;
std::atomic<bool> library_scanning{false};

std::string registry_path() {
    if (const char* env = std::getenv("ZLYME_LIBRARIES_FILE"))
        return env;
    return "/run/zlyme/libraries";
}

std::string generation_path() {
    if (const char* env = std::getenv("ZLYME_BIOS_GENERATION"))
        return env;
    return "/run/zlyme/bios-generation";
}

void request_library(StatusWorker* worker, bool force) {
    {
        std::lock_guard<std::mutex> lock(library_mu);
        if (library_scanning.load())
            return;
        if (library_ready && !force)
            return;
        library_scanning.store(true);
        library_ready = false;
    }
    if (library_thread.joinable())
        library_thread.join();
    library_thread = std::thread([worker] {
        LibraryView view = scan_libraries(registry_path(), generation_path());
        {
            std::lock_guard<std::mutex> lock(library_mu);
            library_view = std::move(view);
            library_ready = true;
            library_scanning.store(false);
        }
        if (worker != nullptr && worker->event_type() != 0) {
            SDL_Event event{};
            event.type = worker->event_type();
            SDL_PushEvent(&event);
        }
    });
}

bool sync_lists() {
    std::lock_guard<std::mutex> lock(library_mu);
    const bool current = library_ready && !library_scanning.load();
    if (model.screen != Screen::Library && model.screen != Screen::Games)
        return current;
    int count = 0;
    if (current && library_view.registry_ok) {
        if (model.screen == Screen::Library) {
            count = static_cast<int>(library_view.systems.size());
        } else if (model.system_index >= 0 &&
                   model.system_index < static_cast<int>(library_view.systems.size())) {
            const SystemRow& system = library_view.systems[static_cast<size_t>(model.system_index)];
            for (const GameRow& game : library_view.games) {
                if (game.library == system.library && game.folder == system.folder)
                    count += 1;
            }
        }
    }
    model.list_count = count;
    if (count <= 0)
        model.row = 0;
    else if (model.row >= count)
        model.row = count - 1;
    else if (model.row < 0)
        model.row = 0;
    return current;
}

std::string list_rml(Screen screen) {
    std::lock_guard<std::mutex> lock(library_mu);
    if (!library_ready || library_scanning.load())
        return "<div class=\"line\">Library pending</div>";
    if (!library_view.registry_ok)
        return "<div class=\"line\">Libraries unavailable</div>";
    if (screen == Screen::Library) {
        if (library_view.systems.empty())
            return "<div class=\"line\">No systems</div>";
        std::string body;
        for (int i = 0; i < static_cast<int>(library_view.systems.size()); ++i) {
            const SystemRow& system = library_view.systems[static_cast<size_t>(i)];
            body += "<div class=\"row";
            if (i == model.row)
                body += " selected";
            body += "\">";
            body += rml_text(system.folder);
            body += "</div>";
        }
        return body;
    }
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return "<div class=\"line\">No games</div>";
    const SystemRow& system = library_view.systems[static_cast<size_t>(model.system_index)];
    std::string body;
    int shown = 0;
    for (const GameRow& game : library_view.games) {
        if (game.library != system.library || game.folder != system.folder)
            continue;
        body += "<div class=\"row";
        if (shown == model.row)
            body += " selected";
        body += "\">";
        body += rml_text(game.name);
        body += "</div>";
        shown += 1;
    }
    if (shown == 0)
        return "<div class=\"line\">No games</div>";
    return body;
}

void show_screen(Rml::ElementDocument* document) {
    auto page = [&](const char* id, bool on) {
        if (Rml::Element* element = document->GetElementById(id))
            element->SetClass("hidden", !on);
    };
    page("home", model.screen == Screen::Home);
    page("library", model.screen == Screen::Library);
    page("games", model.screen == Screen::Games);
    page("status", model.screen == Screen::Status);
    if (Rml::Element* row = document->GetElementById("row-library"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 0);
    if (Rml::Element* row = document->GetElementById("row-status"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 1);
    if (Rml::Element* list = document->GetElementById("system-list"))
        list->SetInnerRML(list_rml(Screen::Library));
    if (Rml::Element* list = document->GetElementById("game-list"))
        list->SetInnerRML(list_rml(Screen::Games));
    frame_painted = false;
    frame_nodes = 0;
    const char* list_id = nullptr;
    if (model.screen == Screen::Library)
        list_id = "system-list";
    else if (model.screen == Screen::Games)
        list_id = "game-list";
    if (list_id != nullptr) {
        frame_painted = true;
        if (Rml::Element* list = document->GetElementById(list_id)) {
            const int count = list->GetNumChildren();
            for (int i = 0; i < count; ++i) {
                Rml::Element* child = list->GetChild(i);
                if (child != nullptr && child->IsClassSet("row"))
                    frame_nodes += 1;
            }
        }
    }
    if (Rml::Element* line = document->GetElementById("volume"))
        line->SetInnerRML(reading_text("Volume", model.status.volume_state, model.status.volume));
    if (Rml::Element* line = document->GetElementById("brightness"))
        line->SetInnerRML(reading_text("Brightness", model.status.brightness_state, model.status.brightness));
}

bool present(bool capture_frame, const std::string& path, bool* captured, std::string* err) {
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
    if (capture_frame && captured != nullptr && !*captured) {
        SDL_Surface* surface = SDL_RenderReadPixels(renderer, nullptr);
        if (surface == nullptr) {
            *err = SDL_GetError();
            return false;
        }
        const bool saved = save_png_exclusive(surface, path, err);
        SDL_DestroySurface(surface);
        if (!saved)
            return false;
        *captured = true;
    }
    if (!SDL_RenderPresent(renderer)) {
        *err = SDL_GetError();
        return false;
    }
    return true;
}

void push_key(SDL_Keycode key) {
    SDL_Event event{};
    event.type = SDL_EVENT_KEY_DOWN;
    event.key.key = key;
    event.key.down = true;
    SDL_PushEvent(&event);
}

void push_pad(SDL_GamepadButton button) {
    SDL_Event event{};
    event.type = SDL_EVENT_GAMEPAD_BUTTON_DOWN;
    event.gbutton.button = button;
    SDL_PushEvent(&event);
}

const char* screen_name() {
    if (model.screen == Screen::Library)
        return "library";
    if (model.screen == Screen::Games)
        return "games";
    if (model.screen == Screen::Status)
        return "status";
    return "home";
}

}  // namespace

int shell_main(int argc, char** argv) {
    bool demo = false;
    std::string screenshot;
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--shell")
            continue;
        if (arg == "--demo") {
            demo = true;
            continue;
        }
        if (arg == "--screenshot") {
            if (i + 1 >= argc)
                return 2;
            screenshot = argv[++i];
            continue;
        }
        std::cerr << "usage: zlyme-ui --shell [--demo] [--screenshot PATH]\n";
        return 2;
    }
    if (const char* driver = std::getenv("ZLYME_UI_RENDER_DRIVER"))
        SDL_SetHint(SDL_HINT_RENDER_DRIVER, driver);
    else
        SDL_SetHint(SDL_HINT_RENDER_DRIVER, "opengles2");
    if (!Backend::Initialize("Zlyme", 640, 480, false)) {
        std::cerr << "zlyme-ui: display init failed: " << SDL_GetError() << '\n';
        return 1;
    }
    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD))
        std::cerr << "zlyme-ui: gamepad subsystem unavailable: " << SDL_GetError() << '\n';
    const bool watch = SDL_AddEventWatch(watch_pad, nullptr);
    std::vector<OpenPad> pads;
    open_current_pads(&pads);
    StatusWorker worker;
    active_worker = &worker;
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
    if (rml) {
        const char* font_env = std::getenv("ZLYME_UI_FONT");
        const std::string font = (font_env != nullptr && font_env[0] != '\0')
                                      ? font_env
                                      : theme_dir() + "/DejaVuSans.ttf";
        if (!Rml::LoadFontFace(font))
            std::cerr << "zlyme-ui: font was not loaded\n";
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
        const std::string path = theme_dir() + "/shell.rml";
        document = context->LoadDocument(path);
        if (document == nullptr) {
            std::cerr << "zlyme-ui: document failed: " << path << '\n';
            status = 1;
        } else {
            document->Show();
        }
    }
    bool presented = false;
    bool demo_sent = false;
    bool games_sent = false;
    bool library_visit = false;
    bool library_painted = false;
    bool shot = screenshot.empty();
    const char* input_mode = std::getenv("ZLYME_UI_INPUT");
    const bool pad_input = input_mode != nullptr && std::strcmp(input_mode, "pad") == 0;
    const bool library_input = input_mode != nullptr && std::strcmp(input_mode, "library") == 0;
    if (status == 0) {
        while (!model.quit) {
            frame_painted = false;
            sync_lists();
            drain_pads(&pads, &worker);
            if (!Backend::ProcessEvents(context, on_key, false))
                break;
            drain_pads(&pads, &worker);
            const bool in_lists = model.screen == Screen::Library || model.screen == Screen::Games;
            if (in_lists)
                request_library(&worker, !library_visit);
            library_visit = in_lists;
            const bool library_current = sync_lists();
            if (in_lists && library_current != library_painted) {
                dirty = true;
                library_painted = library_current;
            } else if (!in_lists) {
                library_painted = false;
            }
            StatusQuery query;
            if (worker.take(&query)) {
                note_status(&model, query.volume, query.volume_ok, query.brightness, query.brightness_ok);
                dirty = true;
            }
            if (model.quit)
                break;
            if (dirty && document != nullptr) {
                show_screen(document);
                dirty = false;
            }
            context->Update();
            Backend::BeginFrame();
            context->Render();
            std::string err;
            const bool settled = model.screen == Screen::Status &&
                                 model.status.volume_state != Reading::Pending &&
                                 model.status.brightness_state != Reading::Pending;
            const bool library_done = sync_lists();
            const bool library_finished =
                library_input && library_done && library_painted &&
                (model.screen == Screen::Games ||
                 (model.screen == Screen::Library && model.list_count == 0));
            const bool want_shot = demo && settled && !screenshot.empty() && !shot;
            if (!present(want_shot, screenshot, &shot, &err)) {
                std::cerr << "zlyme-ui: " << err << '\n';
                status = 1;
                break;
            }
            if (demo && (settled || library_finished) && (screenshot.empty() || shot))
                model.quit = true;
            std::cerr << "zlyme-ui: screen " << screen_name();
            if (model.screen == Screen::Library || model.screen == Screen::Games) {
                std::cerr << " rows=" << model.list_count;
                if (frame_painted)
                    std::cerr << " painted=" << frame_nodes;
                else
                    std::cerr << " painted=stale";
            }
            if (model.screen == Screen::Status) {
                std::cerr << " volume=" << (model.status.volume_state == Reading::Ready
                                                 ? std::to_string(model.status.volume)
                                                 : (model.status.volume_state == Reading::Missing ? "unavailable" : "pending"));
                std::cerr << " brightness=" << (model.status.brightness_state == Reading::Ready
                                                     ? std::to_string(model.status.brightness)
                                                     : (model.status.brightness_state == Reading::Missing ? "unavailable" : "pending"));
            }
            std::cerr << '\n';
            if (!presented) {
                presented = true;
                accept_pad.store(true);
            }
            if (demo && presented && !demo_sent) {
                demo_sent = true;
                if (pad_input) {
                    push_pad(SDL_GAMEPAD_BUTTON_DPAD_DOWN);
                    push_pad(SDL_GAMEPAD_BUTTON_SOUTH);
                } else if (library_input) {
                    push_key(SDLK_RETURN);
                } else {
                    push_key(SDLK_DOWN);
                    push_key(SDLK_RETURN);
                }
                continue;
            }
            if (demo && library_input && library_painted && model.screen == Screen::Library &&
                model.list_count > 0 && !games_sent) {
                games_sent = true;
                push_key(SDLK_RETURN);
                continue;
            }
            if (model.quit)
                continue;
            if (dirty)
                continue;
            SDL_Event pending{};
            if (SDL_PeepEvents(&pending, 1, SDL_PEEKEVENT, SDL_EVENT_FIRST, SDL_EVENT_LAST) > 0)
                continue;
            const auto start = static_cast<std::uint64_t>(SDL_GetTicks());
            const Deadline deadline = next_deadline(context->GetNextUpdateDelay(), start);
            int wait = wait_ms(deadline, static_cast<std::uint64_t>(SDL_GetTicks()));
            if (wait < 0 && (worker.event_type() == 0 || worker.busy() || library_scanning))
                wait = 50;
            if (wait == 0)
                continue;
            if (wait < 0) {
                if (!SDL_WaitEvent(nullptr)) {
                    status = 1;
                    break;
                }
            } else {
                SDL_WaitEventTimeout(nullptr, wait);
            }
        }
    }
    if (library_thread.joinable())
        library_thread.join();
    active_worker = nullptr;
    worker.stop();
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
