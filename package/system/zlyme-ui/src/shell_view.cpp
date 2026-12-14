// Opt-in native shell. Original work, MIT.
// The theme files are a foundation fallback, not the approved ZlymeUI theme.
// No private prototype source or PolyForm palette is included.
// The packaged face is theme/DejaVuSans.ttf. ZLYME_UI_FONT overrides it.

#include "shell_view.h"

#include "launch_record.h"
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
#include <chrono>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

Model model;
bool dirty = true;
bool try_launch();
bool open_collection_entry();
void start_quick(int row, int direction);
void stop_quick();
void cycle_emulator(int direction);
std::vector<std::string> emulator_choices(const std::string& tag, bool fresh = false);
void apply_return_record();
std::string quick_lines[7] = {"unread", "unread", "unread", "unread", "unread", "unread", "unread"};
std::mutex quick_mu;
std::thread quick_thread;
std::atomic<bool> quick_running{false};
std::atomic<bool> quick_dirty{false};
std::atomic<bool> quick_cancel{false};
std::atomic<bool> quick_expect{false};
bool selection_held = false;
bool frame_painted = false;
int frame_nodes = 0;
std::atomic<bool> accept_pad{false};
StatusWorker* active_worker = nullptr;

enum class PadNote { Up, Down, Left, Right, Confirm, Back, Menu, Added, Removed };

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
    case SDL_GAMEPAD_BUTTON_DPAD_LEFT:
        kind = PadNote::Left;
        break;
    case SDL_GAMEPAD_BUTTON_DPAD_RIGHT:
        kind = PadNote::Right;
        break;
    case SDL_GAMEPAD_BUTTON_SOUTH:
        kind = PadNote::Confirm;
        break;
    case SDL_GAMEPAD_BUTTON_EAST:
        kind = PadNote::Back;
        break;
    case SDL_GAMEPAD_BUTTON_GUIDE:
        kind = PadNote::Menu;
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
    case Rml::Input::KI_LEFT:
        action = Action::Left;
        break;
    case Rml::Input::KI_RIGHT:
        action = Action::Right;
        break;
    case Rml::Input::KI_F1:
        action = Action::Menu;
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
    if (model.screen == Screen::Details && action == Action::Confirm) {
        if (!selection_held && try_launch())
            model.quit = true;
        dirty = true;
        return false;
    }
    if (model.screen == Screen::Collection && action == Action::Confirm) {
        if (!selection_held)
            open_collection_entry();
        dirty = true;
        return false;
    }
    if (model.screen == Screen::Quick &&
        (action == Action::Confirm || action == Action::Left || action == Action::Right)) {
        const int direction = action == Action::Left ? -1 : 1;
        start_quick(model.row, direction);
        dirty = true;
        return false;
    }
    if (model.screen == Screen::Details && (action == Action::Left || action == Action::Right)) {
        cycle_emulator(action == Action::Right ? 1 : -1);
        dirty = true;
        return false;
    }
    if ((action == Action::Up || action == Action::Down) &&
        !keeps_unavailable_selection(model.screen, action))
        selection_held = false;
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
    else if (note.kind == PadNote::Left)
        action = Action::Left;
    else if (note.kind == PadNote::Right)
        action = Action::Right;
    else if (note.kind == PadNote::Confirm)
        action = Action::Confirm;
    else if (note.kind == PadNote::Back)
        action = Action::Back;
    else if (note.kind == PadNote::Menu)
        action = Action::Menu;
    if (model.screen == Screen::Details && action == Action::Confirm) {
        if (!selection_held && try_launch())
            model.quit = true;
        dirty = true;
        return;
    }
    if (model.screen == Screen::Collection && action == Action::Confirm) {
        if (!selection_held)
            open_collection_entry();
        dirty = true;
        return;
    }
    if (model.screen == Screen::Quick &&
        (action == Action::Confirm || action == Action::Left || action == Action::Right)) {
        const int direction = action == Action::Left ? -1 : 1;
        start_quick(model.row, direction);
        dirty = true;
        return;
    }
    if (model.screen == Screen::Details && (action == Action::Left || action == Action::Right)) {
        cycle_emulator(action == Action::Right ? 1 : -1);
        dirty = true;
        return;
    }
    if ((action == Action::Up || action == Action::Down) &&
        !keeps_unavailable_selection(model.screen, action))
        selection_held = false;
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

struct ScanState {
    std::mutex mu;
    std::condition_variable cv;
    std::atomic<bool> cancel{false};
    std::atomic<bool> done{false};
    bool drop = false;
    std::uint64_t id = 0;
    LibraryView view;
};

LibraryView library_view;
bool library_ready = false;
std::mutex library_mu;
std::mutex sdl_wake_mu;
std::atomic<bool> wake_live{true};
std::thread library_thread;
std::shared_ptr<ScanState> scan_state;
std::atomic<bool> library_scanning{false};
std::atomic<bool> library_refresh{false};
bool library_retry = false;
std::uint64_t request_id = 0;
std::uint64_t library_serial = 0;
std::uint64_t applied_serial = 0;
std::string selected_tag;
std::string selected_library;
std::string selected_relative;
std::string selected_volume;
std::string selected_collection_owner;
std::string selected_collection_name;
std::string selected_entry_key;
int selected_entry_seen = -1;
bool return_pending = false;
std::string chosen_emulator;
std::string chosen_key;
GenerationKind selected_kind = GenerationKind::Absent;
int selected_generation = 0;
std::thread watch_thread;
int watch_wake = -1;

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

std::string systems_dir() {
    if (const char* env = std::getenv("ZLYME_SYSTEMS_DIR"))
        return env;
    return "/usr/share/zlyme/systems";
}

const GameRow* game_at(const std::string& tag, int index) {
    int seen = 0;
    for (const GameRow& game : library_view.games) {
        if (game.tag != tag)
            continue;
        if (seen == index)
            return &game;
        seen += 1;
    }
    return nullptr;
}

int games_for(const std::string& tag) {
    int count = 0;
    for (const GameRow& game : library_view.games) {
        if (game.tag == tag)
            count += 1;
    }
    return count;
}

void request_library(StatusWorker* worker, bool force) {
    if (library_scanning.load())
        return;
    if (library_ready && !force && !library_retry)
        return;
    library_retry = false;
    if (library_thread.joinable())
        library_thread.join();
    auto state = std::make_shared<ScanState>();
    state->id = ++request_id;
    scan_state = state;
    library_scanning.store(true);
    {
        std::lock_guard<std::mutex> lock(library_mu);
        library_ready = false;
    }
    dirty = true;
    const Uint32 event_type = worker != nullptr ? worker->event_type() : 0;
    library_thread = std::thread([state, event_type] {
        LibraryView view = scan_libraries(registry_path(), generation_path(), systems_dir(), &state->cancel);
        const bool drop = state->cancel.load() || view.cancelled || view.stale ||
                          !same_publication(view.seen, read_publication(registry_path(), generation_path()));
        {
            std::lock_guard<std::mutex> lock(state->mu);
            state->drop = drop;
            if (!drop)
                state->view = std::move(view);
        }
        state->done.store(true);
        state->cv.notify_all();
        if (!wake_live.load() || event_type == 0)
            return;
        std::lock_guard<std::mutex> wake(sdl_wake_mu);
        if (!wake_live.load())
            return;
        SDL_Event event{};
        event.type = event_type;
        SDL_PushEvent(&event);
    });
}

void apply_return_record() {
    static bool consumed = false;
    if (consumed)
        return;
    const char* session = std::getenv("ZLYME_UI_SESSION");
    if (session == nullptr || std::strcmp(session, "1") != 0)
        return;
    const char* env = std::getenv("ZLYME_UI_RETURN");
    const std::string path = (env != nullptr && env[0] != '\0') ? env : "/run/zlyme/ui-return";
    std::ifstream in(path);
    if (!in)
        return;
    consumed = true;
    std::string library;
    std::string relative;
    std::string volume;
    std::string tag;
    std::string line;
    while (std::getline(in, line)) {
        auto take = [&](const char* key, std::string* out) {
            const std::string prefix = std::string(key) + "=";
            if (line.compare(0, prefix.size(), prefix) == 0)
                *out = line.substr(prefix.size());
        };
        take("library", &library);
        take("relative", &relative);
        take("volume", &volume);
        take("tag", &tag);
    }
    in.close();
    unlink(path.c_str());
    return_pending = false;
    if (library.empty() || relative.empty() || volume.empty() || tag.empty())
        return;
    const int system = find_system(library_view, tag);
    const int row = system < 0 ? -1 : find_game_row(library_view, tag, library, relative, volume, true);
    selected_tag = tag;
    selected_library = library;
    selected_relative = relative;
    selected_volume = volume;
    selected_kind = library_view.generation_kind;
    selected_generation = library_view.generation;
    if (system < 0 || row < 0) {
        selection_held = true;
        model.screen = Screen::Details;
        model.back_screen = Screen::Games;
        return;
    }
    model.system_index = system;
    model.row = row;
    model.screen = Screen::Details;
    model.back_screen = Screen::Games;
    selection_held = false;
}

void take_library() {
    if (scan_state == nullptr || !scan_state->done.load())
        return;
    LibraryView view;
    bool drop = false;
    const std::uint64_t id = scan_state->id;
    {
        std::lock_guard<std::mutex> lock(scan_state->mu);
        drop = scan_state->drop;
        view = std::move(scan_state->view);
    }
    if (library_thread.joinable())
        library_thread.join();
    scan_state.reset();
    library_scanning.store(false);
    if (drop || id != request_id) {
        library_retry = true;
        return;
    }
    {
        std::lock_guard<std::mutex> lock(library_mu);
        library_view = std::move(view);
        library_ready = true;
        apply_return_record();
    }
    library_serial += 1;
    dirty = true;
}

void stop_library() {
    wake_live.store(false);
    {
        std::lock_guard<std::mutex> wake(sdl_wake_mu);
    }
    if (scan_state != nullptr)
        scan_state->cancel.store(true);
    if (scan_state != nullptr) {
        std::unique_lock<std::mutex> lock(scan_state->mu);
        scan_state->cv.wait_for(lock, std::chrono::milliseconds(400), [&] { return scan_state->done.load(); });
    }
    if (library_thread.joinable()) {
        if (scan_state != nullptr && scan_state->done.load())
            library_thread.join();
        else {
            // A blocked directory read cannot be killed. The thread
            // keeps only this ScanState. It does not touch the shell.
            library_thread.detach();
        }
    }
    scan_state.reset();
    library_scanning.store(false);
}

void start_watch(StatusWorker* worker) {
    int pipe_fd[2];
    if (pipe(pipe_fd) != 0)
        return;
    const int inotify_fd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (inotify_fd < 0) {
        close(pipe_fd[0]);
        close(pipe_fd[1]);
        return;
    }
    const auto watch_dir = [&](const std::string& path) {
        const auto slash = path.find_last_of('/');
        const std::string dir = slash == std::string::npos ? std::string(".") : path.substr(0, slash);
        inotify_add_watch(inotify_fd, dir.c_str(),
                          IN_CLOSE_WRITE | IN_MOVED_TO | IN_DELETE | IN_CREATE | IN_ATTRIB);
    };
    watch_dir(registry_path());
    watch_dir(generation_path());
    watch_wake = pipe_fd[1];
    const int read_fd = pipe_fd[0];
    const auto leaf = [](const std::string& path) {
        const auto slash = path.find_last_of('/');
        return slash == std::string::npos ? path : path.substr(slash + 1);
    };
    const std::string registry_name = leaf(registry_path());
    const std::string generation_name = leaf(generation_path());
    watch_thread = std::thread([inotify_fd, read_fd, worker, registry_name, generation_name] {
        for (;;) {
            pollfd fds[2];
            fds[0].fd = read_fd;
            fds[0].events = POLLIN;
            fds[0].revents = 0;
            fds[1].fd = inotify_fd;
            fds[1].events = POLLIN;
            fds[1].revents = 0;
            if (poll(fds, 2, -1) < 0) {
                if (errno == EINTR)
                    continue;
                break;
            }
            if ((fds[0].revents & POLLIN) != 0)
                break;
            char buf[4096];
            bool relevant = false;
            ssize_t got = 0;
            while ((got = read(inotify_fd, buf, sizeof buf)) > 0) {
                for (ssize_t offset = 0; offset < got;) {
                    const auto* event = reinterpret_cast<const inotify_event*>(buf + offset);
                    if (event->len > 0) {
                        const std::string name(event->name);
                        if (name == registry_name || name == generation_name)
                            relevant = true;
                    }
                    offset += static_cast<ssize_t>(sizeof(inotify_event) + event->len);
                }
            }
            if (!relevant)
                continue;
            library_refresh.store(true);
            if (worker != nullptr && worker->event_type() != 0) {
                SDL_Event event{};
                event.type = worker->event_type();
                SDL_PushEvent(&event);
            }
        }
        close(inotify_fd);
        close(read_fd);
    });
}

void stop_watch() {
    if (watch_wake >= 0) {
        const char wake = 1;
        if (write(watch_wake, &wake, 1) < 0) {
        }
        close(watch_wake);
        watch_wake = -1;
    }
    if (watch_thread.joinable())
        watch_thread.join();
}

bool collection_changed(const CollectionEntry& entry, const std::string& owner, const std::string& name, bool any) {
    return !any || entry.owner != owner || entry.collection != name;
}

int find_collection_index(const std::string& owner, const std::string& name) {
    int index = 0;
    std::string prev_owner;
    std::string prev_name;
    bool any = false;
    for (const CollectionEntry& entry : library_view.collections) {
        if (!collection_changed(entry, prev_owner, prev_name, any))
            continue;
        if (entry.owner == owner && entry.collection == name)
            return index;
        index += 1;
        any = true;
        prev_owner = entry.owner;
        prev_name = entry.collection;
    }
    return -1;
}

bool collection_identity(int index, std::string* owner, std::string* name) {
    int seen = 0;
    std::string prev_owner;
    std::string prev_name;
    bool any = false;
    for (const CollectionEntry& entry : library_view.collections) {
        if (!collection_changed(entry, prev_owner, prev_name, any))
            continue;
        if (seen == index) {
            *owner = entry.owner;
            *name = entry.collection;
            return true;
        }
        seen += 1;
        any = true;
        prev_owner = entry.owner;
        prev_name = entry.collection;
    }
    return false;
}

void remember_selection() {
    std::lock_guard<std::mutex> lock(library_mu);
    if (!library_ready)
        return;
    if (model.screen == Screen::Library) {
        int index = model.row;
        if (model.collections_first) {
            if (model.row == 0)
                return;
            index = model.row - 1;
        }
        if (index >= 0 && index < static_cast<int>(library_view.systems.size()))
            selected_tag = library_view.systems[static_cast<size_t>(index)].tag;
        return;
    }
    if (model.screen == Screen::Collections || model.screen == Screen::Collection) {
        if (selection_held || model.row < 0)
            return;
        std::string owner;
        std::string name;
        const int index = model.screen == Screen::Collections ? model.row : model.collection_index;
        if (collection_identity(index, &owner, &name)) {
            selected_collection_owner = owner;
            selected_collection_name = name;
        }
        if (model.screen == Screen::Collection && model.row >= 0) {
            int at = 0;
            for (const CollectionEntry& entry : library_view.collections) {
                if (entry.owner != owner || entry.collection != name)
                    continue;
                if (at == model.row) {
                    selected_entry_key = collection_entry_key(entry);
                    int prior = 0;
                    int walk = 0;
                    for (const CollectionEntry& earlier : library_view.collections) {
                        if (earlier.owner != owner || earlier.collection != name)
                            continue;
                        if (walk == at)
                            break;
                        if (collection_entry_key(earlier) == selected_entry_key)
                            prior += 1;
                        walk += 1;
                    }
                    selected_entry_seen = prior;
                    break;
                }
                at += 1;
            }
        }
        return;
    }
    if (model.screen != Screen::Games && model.screen != Screen::Details)
        return;
    if (selection_held || model.row < 0)
        return;
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return;
    selected_tag = library_view.systems[static_cast<size_t>(model.system_index)].tag;
    if (const GameRow* game = game_at(selected_tag, model.row)) {
        selected_library = game->library;
        selected_relative = game->relative;
        selected_volume = game->volume_id;
        selected_kind = library_view.generation_kind;
        selected_generation = library_view.generation;
    }
}

bool sync_lists() {
    std::lock_guard<std::mutex> lock(library_mu);
    const bool current = library_ready && !library_scanning.load();
    const bool listing = model.screen == Screen::Library || model.screen == Screen::Games ||
                         model.screen == Screen::Details || model.screen == Screen::Collections ||
                         model.screen == Screen::Collection;
    if (!listing)
        return current;
    int count = 0;
    if (current && library_view.registry_ok && library_view.catalog_ok) {
        model.collections_first = !library_view.collections.empty();
        if (library_serial != applied_serial) {
            selection_held = false;
            if (!selected_tag.empty()) {
                const bool generation_changed = library_view.generation_kind != selected_kind ||
                                                library_view.generation != selected_generation;
                const int system = find_system(library_view, selected_tag);
            if (model.screen == Screen::Library)
                model.row = system >= 0 ? system + (model.collections_first ? 1 : 0) : 0;
            if (model.screen == Screen::Games || model.screen == Screen::Details) {
                if (system < 0) {
                    model.system_index = -1;
                    selection_held = true;
                } else {
                    model.system_index = system;
                    const int restored =
                        find_game_row(library_view, selected_tag, selected_library, selected_relative,
                                      selected_volume, generation_changed);
                    if (restored < 0)
                        selection_held = true;
                    else
                        model.row = restored;
                }
            }
            }
            if ((model.screen == Screen::Collections || model.screen == Screen::Collection) &&
                !selected_collection_name.empty()) {
                const int restored =
                    find_collection_index(selected_collection_owner, selected_collection_name);
                if (restored < 0) {
                    selection_held = true;
                    model.collection_index = -1;
                } else {
                    model.collection_index = restored;
                    if (model.screen == Screen::Collections)
                        model.row = restored;
                    if (model.screen == Screen::Collection && !selected_entry_key.empty()) {
                        const int entry_row = find_collection_entry(library_view, selected_collection_owner,
                                                                    selected_collection_name, selected_entry_key,
                                                                    selected_entry_seen);
                        if (entry_row < 0)
                            selection_held = true;
                        else
                            model.row = entry_row;
                    }
                }
            }
            applied_serial = library_serial;
        }
        if (model.screen == Screen::Library)
            count = static_cast<int>(library_view.systems.size()) + (model.collections_first ? 1 : 0);
        else if (model.screen == Screen::Collections) {
            std::string owner;
            std::string name;
            bool any = false;
            for (const CollectionEntry& entry : library_view.collections) {
                if (!collection_changed(entry, owner, name, any))
                    continue;
                count += 1;
                any = true;
                owner = entry.owner;
                name = entry.collection;
            }
        } else if (model.screen == Screen::Collection) {
            std::string owner;
            std::string name;
            if (collection_identity(model.collection_index, &owner, &name)) {
                for (const CollectionEntry& entry : library_view.collections) {
                    if (entry.owner == owner && entry.collection == name)
                        count += 1;
                }
            }
        } else if (model.system_index >= 0 &&
                   model.system_index < static_cast<int>(library_view.systems.size()))
            count = games_for(library_view.systems[static_cast<size_t>(model.system_index)].tag);
    }
    model.list_count = count;
    if (selection_held) {
        model.row = -1;
        return current;
    }
    // A scan has not published a list yet. The previous row stays.
    // An empty count here is not the first game.
    if (!current)
        return current;
    if (count <= 0)
        model.row = 0;
    else if (model.row >= count)
        model.row = count - 1;
    else if (model.row < 0)
        model.row = 0;
    reveal_selection(&model);
    return current;
}

std::string list_rml(Screen screen) {
    std::lock_guard<std::mutex> lock(library_mu);
    if (!library_ready || library_scanning.load())
        return "<div class=\"line\">Library pending</div>";
    if (!library_view.registry_ok || !library_view.catalog_ok)
        return "<div class=\"line\">Libraries unavailable</div>";
    if (library_view.systems.empty())
        return library_view.partial ? "<div class=\"line\">Libraries unavailable</div>"
                                     : "<div class=\"line\">No systems</div>";
    auto row_text = [](int index, const std::string& text) {
        if (index < model.window || index >= model.window + kListWindow)
            return std::string();
        std::string body = "<div class=\"row";
        if (index == model.row)
            body += " selected";
        body += "\">";
        body += rml_text(text);
        body += "</div>";
        return body;
    };
    if (screen == Screen::Library) {
        std::string body;
        int index = 0;
        if (model.collections_first)
            body += row_text(index++, "Collections");
        for (int i = 0; i < static_cast<int>(library_view.systems.size()); ++i)
            body += row_text(index++, library_view.systems[static_cast<size_t>(i)].title);
        return body.empty() ? "<div class=\"line\">No systems</div>" : body;
    }
    if (screen == Screen::Collections || screen == Screen::Collection) {
        std::string body;
        std::string wanted_owner;
        std::string wanted;
        if (screen == Screen::Collection)
            collection_identity(model.collection_index, &wanted_owner, &wanted);
        int index = 0;
        std::string previous_owner;
        std::string previous;
        bool any = false;
        for (const CollectionEntry& entry : library_view.collections) {
            if (screen == Screen::Collections) {
                if (!collection_changed(entry, previous_owner, previous, any))
                    continue;
                std::string label = entry.collection;
                int same = 0;
                for (const CollectionEntry& other : library_view.collections) {
                    if (other.collection == entry.collection && other.owner != entry.owner)
                        same += 1;
                }
                if (same > 0) {
                    const auto slash = entry.owner.find_last_of('/');
                    label += "  " + (slash == std::string::npos ? entry.owner : entry.owner.substr(slash + 1));
                }
                body += row_text(index, label);
                previous_owner = entry.owner;
                previous = entry.collection;
                any = true;
                index += 1;
                continue;
            }
            if (entry.owner != wanted_owner || entry.collection != wanted)
                continue;
            std::string label = entry.name;
            if (entry.missing)
                label += "  missing";
            else if (entry.ambiguous)
                label += "  ambiguous";
            body += row_text(index, label);
            index += 1;
        }
        return body.empty() ? "<div class=\"line\">No games</div>" : body;
    }
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return "<div class=\"line\">No games</div>";
    const std::string tag = library_view.systems[static_cast<size_t>(model.system_index)].tag;
    std::string body;
    int shown = 0;
    for (const GameRow& game : library_view.games) {
        if (game.tag != tag)
            continue;
        std::string label = game.name;
        if (!game.distinction.empty())
            label += "  " + game.distinction;
        body += row_text(shown, label);
        shown += 1;
    }
    if (shown == 0)
        return "<div class=\"line\">No games</div>";
    return body.empty() ? "<div class=\"line\">No games</div>" : body;
}

std::string artbook_dir() {
    if (const char* env = std::getenv("ZLYME_ARTBOOK_DIR"))
        return env;
    return "/usr/share/nextui/artbook/system";
}

std::string pak_root() {
    if (const char* env = std::getenv("ZLYME_EMU_PAK_ROOT"))
        return env;
    return "/usr/share/nextui/paks/Emus";
}

bool regular_under(const std::string& path, std::uint64_t max_bytes) {
    struct stat st;
    if (lstat(path.c_str(), &st) != 0 || S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))
        return false;
    return st.st_size > 0 && static_cast<std::uint64_t>(st.st_size) <= max_bytes;
}

std::string system_art_unlocked() {
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return {};
    const std::string path = artbook_dir() + "/(" + library_view.systems[static_cast<size_t>(model.system_index)].tag + ").png";
    return regular_under(path, 2 * 1024 * 1024) ? path : std::string();
}

std::string system_art_path() {
    std::lock_guard<std::mutex> lock(library_mu);
    return system_art_unlocked();
}

const GameRow* selected_game() {
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return nullptr;
    const std::string tag = library_view.systems[static_cast<size_t>(model.system_index)].tag;
    return game_at(tag, model.row);
}

std::string game_art_path() {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return {};
    const auto slash = game->path.find_last_of('/');
    if (slash == std::string::npos)
        return {};
    const std::string dir = game->path.substr(0, slash);
    std::string stem = game->path.substr(slash + 1);
    const auto dot = stem.find_last_of('.');
    if (dot != std::string::npos)
        stem = stem.substr(0, dot);
    const std::string media = dir + "/.media/" + stem + ".png";
    if (regular_under(media, 2 * 1024 * 1024))
        return media;
    return system_art_unlocked();
}

std::string detail_rml() {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (selection_held || game == nullptr)
        return "<div class=\"line\">Unavailable</div>";
    std::string body;
    auto line = [&](const std::string& text) {
        body += "<div class=\"line\">";
        body += rml_text(text);
        body += "</div>";
    };
    line(game->name);
    line(game->tag + "  " + game->library);
    if (!game->volume_id.empty())
        line("volume " + game->volume_id);
    line(game->relative);
    {
        const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
        const std::vector<std::string> choices = emulator_choices(game->tag);
        std::string selected = choices.empty() ? std::string() : choices[0];
        if (chosen_key == key && !chosen_emulator.empty())
            selected = chosen_emulator;
        if (selected.empty())
            line("no installed emulator");
        else
            line("emulator " + selected);
    }
    const std::string pak = pak_root() + "/" + game->tag + ".pak/launch.sh";
    struct stat st;
    const bool installed = lstat(pak.c_str(), &st) == 0 && S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode);
    line(installed ? "Launch" : "Launcher not installed");
    return body;
}

bool directory_game(const GameRow& game) {
    if (game.tag != "EASYRPG")
        return false;
    const std::string lower = [&] {
        std::string text = game.path;
        for (char& ch : text)
            ch = static_cast<char>(std::tolower(static_cast<unsigned char>(ch)));
        return text;
    }();
    if (lower.size() >= 8 && lower.compare(lower.size() - 8, 8, ".easyrpg") == 0)
        return true;
    struct stat st;
    const std::string ldb = game.path + "/RPG_RT.ldb";
    const std::string Ldb = game.path + "/RPG_RT.LDB";
    return (lstat(ldb.c_str(), &st) == 0 && S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode)) ||
           (lstat(Ldb.c_str(), &st) == 0 && S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode));
}

bool launch_still_valid(const GameRow& game) {
    if (selection_held || library_scanning.load())
        return false;
    if (scan_state != nullptr && scan_state->done.load())
        return false;
    const Publication now = read_publication(registry_path(), generation_path());
    if (now.kind == GenerationKind::Busy || now.sidecar != SidecarKind::Present)
        return false;
    if (!same_publication(library_view.seen, now))
        return false;
    struct stat st;
    if (lstat(game.path.c_str(), &st) != 0 || S_ISLNK(st.st_mode))
        return false;
    if (S_ISDIR(st.st_mode)) {
        if (!directory_game(game))
            return false;
    } else if (!S_ISREG(st.st_mode)) {
        return false;
    }
    const std::string id = volume_id_from(now, game.library);
    if (id.empty() || id == "-" || id == "ambiguous" || id != game.volume_id)
        return false;
    return true;
}

bool open_collection_entry() {
    std::string library;
    std::string relative;
    bool blocked = false;
    {
        std::lock_guard<std::mutex> lock(library_mu);
        std::string wanted;
        std::string owner;
        if (!collection_identity(model.collection_index, &owner, &wanted))
            blocked = true;
        int which = model.row;
        if (!selected_entry_key.empty()) {
            const int found = find_collection_entry(library_view, owner, wanted, selected_entry_key,
                                                    selected_entry_seen);
            if (found < 0)
                blocked = true;
            else
                which = found;
        }
        int index = 0;
        const CollectionEntry* chosen = nullptr;
        for (const CollectionEntry& entry : library_view.collections) {
            if (entry.owner != owner || entry.collection != wanted)
                continue;
            if (index == which)
                chosen = &entry;
            index += 1;
        }
        if (chosen == nullptr || chosen->missing || chosen->ambiguous)
            blocked = true;
        else {
            library = chosen->library;
            relative = chosen->relative;
        }
    }
    if (blocked)
        return false;
    std::lock_guard<std::mutex> lock(library_mu);
    for (int system = 0; system < static_cast<int>(library_view.systems.size()); ++system) {
        const std::string tag = library_view.systems[static_cast<size_t>(system)].tag;
        const int row = find_game_row(library_view, tag, library, relative, "", false);
        if (row < 0)
            continue;
        model.collection_row = model.row;
        model.system_index = system;
        model.row = row;
        model.back_screen = Screen::Collection;
        model.screen = Screen::Details;
        return true;
    }
    return false;
}

void stop_quick() {
    quick_cancel.store(true);
    if (quick_thread.joinable())
        quick_thread.join();
}

bool flag_known(const std::string& text, bool* enabled) {
    if (text == "on" || text == "1" || text == "yes") {
        *enabled = true;
        return true;
    }
    if (text == "off" || text == "0" || text == "no") {
        *enabled = false;
        return true;
    }
    return false;
}

const char* flag_label(const std::string& text) {
    bool enabled = false;
    if (!flag_known(text, &enabled))
        return "saved unread";
    return enabled ? "saved on" : "saved off";
}

bool command_ok(const CommandResult& result) {
    return result.started && result.finished && result.status == 0 && !result.killed && !result.truncated &&
           !result.io_error && !result.wait_failed && !result.kill_failed;
}

std::string command_text(const CommandResult& result) {
    std::string text = result.output;
    while (!text.empty() && (text.back() == '\n' || text.back() == '\r' || text.back() == ' '))
        text.pop_back();
    return text;
}

void store_quick(int row, const std::string& text, std::uint32_t event_type) {
    {
        std::lock_guard<std::mutex> lock(quick_mu);
        if (row >= 0 && row < 7)
            quick_lines[row] = text;
    }
    quick_running.store(false);
    quick_dirty.store(true);
    if (!wake_live.load() || event_type == 0)
        return;
    std::lock_guard<std::mutex> wake(sdl_wake_mu);
    if (!wake_live.load())
        return;
    SDL_Event event{};
    event.type = event_type;
    SDL_PushEvent(&event);
}

CommandResult run_tool(const std::string& bin, const std::string& verb, const std::string& value, int cap,
                       int timeout_ms) {
    if (value.empty()) {
        const char* args[] = {bin.c_str(), verb.c_str(), nullptr};
        return run_bounded(args, timeout_ms, cap, &quick_cancel);
    }
    const char* args[] = {bin.c_str(), verb.c_str(), value.c_str(), nullptr};
    return run_bounded(args, timeout_ms, cap, &quick_cancel);
}

void start_quick(int row, int direction) {
    if (quick_running.load() || row < 0 || row > 6)
        return;
    if (row <= 1 && direction == 0)
        return;
    if (row >= 2 && direction < 0)
        return;
    if (quick_thread.joinable())
        quick_thread.join();
    quick_cancel.store(false);
    quick_running.store(true);
    quick_expect.store(true);
    {
        std::lock_guard<std::mutex> lock(quick_mu);
        if (row >= 0 && row < 7)
            quick_lines[row] = "pending";
    }
    const std::uint32_t event_type = active_worker != nullptr ? active_worker->event_type() : 0;
    quick_thread = std::thread([row, direction, event_type] {
        if (quick_cancel.load()) {
            store_quick(row, "cancelled", event_type);
            return;
        }
        std::string text = "unavailable";
        if (row == 0 || row == 1) {
            const std::string bin = status_tool(row == 0 ? "zlyme-audio" : "zlyme-brightness");
            const std::string verb = row == 0 ? "setSystemVolume" : "adjust";
            const std::string value = row == 0 ? (direction < 0 ? "-5" : "+5") : (direction < 0 ? "-1" : "+1");
            const CommandResult set = run_tool(bin, verb, value, 64, 1500);
            if (quick_cancel.load()) {
                store_quick(row, "cancelled", event_type);
                return;
            }
            const CommandResult got = run_tool(bin, row == 0 ? "getSystemVolume" : "get", "", 32, 1500);
            int number = -1;
            const int limit = row == 0 ? 100 : 10;
            const bool read = parse_tool_number(got, limit, &number);
            const char* name = row == 0 ? "volume" : "brightness";
            if (!set.started && !got.started)
                text = "unavailable";
            else if (!command_ok(set))
                text = read ? std::string("command failed; readback ") + std::to_string(number)
                            : "command failed";
            else if (!read)
                text = "readback failed";
            else
                text = std::string(name) + " " + std::to_string(number) + " readback";
        } else if (row == 2 || row == 3) {
            const bool wifi = row == 2;
            const std::string ctl = status_tool("zlyme-ctl");
            const std::string name = wifi ? "wifi" : "bluetooth";
            const CommandResult saved = run_tool(ctl, "get", name, 32, 1500);
            bool enabled = false;
            if (!command_ok(saved) || !flag_known(command_text(saved), &enabled)) {
                store_quick(row, "readback failed", event_type);
                return;
            }
            const bool turn_on = !enabled;
            const std::string apply = status_tool(wifi ? "zlyme-wifi" : "zlyme-bluetooth");
            const std::string verb = wifi ? (turn_on ? "enable" : "disable") : (turn_on ? "adapter-on" : "adapter-off");
            if (!wifi) {
                const char* set_args[] = {ctl.c_str(), "set", name.c_str(), turn_on ? "on" : "off", nullptr};
                const CommandResult set = run_bounded(set_args, 1500, 32, &quick_cancel);
                if (!command_ok(set)) {
                    store_quick(row, "command failed", event_type);
                    return;
                }
            }
            // zlyme-wifi enable waits up to 5s for the interface. adapter-on
            // waits up to 5s for hci0 and then up to 4s for BlueZ. A 1.5s
            // kill stops those loops and can leave the saved flag ahead of
            // the adapter. The init script itself has no fixed bound.
            const int radio_ms = wifi ? 20000 : 12000;
            const CommandResult ran =
                wifi ? run_tool(apply, verb, "", 256, radio_ms) : run_tool(apply, verb, "", 64, radio_ms);
            const CommandResult again = run_tool(ctl, "get", name, 32, 1500);
            const std::string now = command_ok(again) ? command_text(again) : std::string();
            const char* saved_text = flag_label(now);
            if (wifi) {
                if (!command_ok(ran)) {
                    text = std::string(saved_text) + "; command failed";
                } else {
                    const CommandResult status = run_tool(apply, "status", "", 512, 1500);
                    const bool associated =
                        command_ok(status) && status.output.find("wpa_state=COMPLETED") != std::string::npos;
                    const char* link = !command_ok(status) ? "association unread"
                                       : associated        ? "associated"
                                                           : "not associated";
                    text = std::string(saved_text) + "; " + link;
                }
            } else {
                text = std::string(saved_text) + (command_ok(ran) ? "; adapter command finished" : "; adapter command failed");
            }
        } else {
            const char* names[] = {"ssh", "samba", "syncthing"};
            const char* name = names[row - 4];
            const std::string ctl = status_tool("zlyme-ctl");
            const CommandResult saved = run_tool(ctl, "get", name, 32, 1500);
            bool enabled = false;
            if (!command_ok(saved) || !flag_known(command_text(saved), &enabled)) {
                store_quick(row, "readback failed", event_type);
                return;
            }
            const bool turn_on = !enabled;
            const char* set_args[] = {ctl.c_str(), "set", name, turn_on ? "on" : "off", nullptr};
            const CommandResult set = run_bounded(set_args, 1500, 32, &quick_cancel);
            const std::string services = status_tool("zlyme-net-services");
            const CommandResult applied = command_ok(set) ? run_tool(services, "apply", name, 64, 1500) : CommandResult{};
            const CommandResult again = run_tool(ctl, "get", name, 32, 1500);
            const std::string now = command_ok(again) ? command_text(again) : std::string();
            const char* saved_text = flag_label(now);
            const char* apply_text = command_ok(applied) ? "apply finished" : "apply failed";
            text = std::string(saved_text) + "; " + apply_text;
        }
        store_quick(row, text, event_type);
    });
}

std::string cores_dir() {
    if (const char* env = std::getenv("ZLYME_UI_CORES"))
        if (env[0] != '\0')
            return env;
    return "/usr/lib/libretro";
}

bool so_present(const std::string& dir, const std::string& id) {
    if (dir.empty() || id.empty())
        return false;
    auto present = [](const std::string& path) {
        struct stat st;
        return lstat(path.c_str(), &st) == 0 && S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode);
    };
    if (present(dir + "/" + id + "_libretro.so"))
        return true;
    std::string swapped = id;
    for (char& ch : swapped)
        if (ch == '_')
            ch = '-';
    return swapped != id && present(dir + "/" + swapped + "_libretro.so");
}

bool pico_runtime_present(bool fresh) {
    static bool ok = false;
    static bool have = false;
    if (!fresh && have)
        return ok;
    const char* args[] = {"/bin/sh", "-c",
                          ". \"${ZLYME_PICO_RUNTIME:-/usr/share/zlyme/pico-runtime.sh}\"; zlyme_pico_any",
                          nullptr};
    const CommandResult result = run_bounded(args, 1500, 64, nullptr);
    ok = result.started && result.finished && result.status == 0 && !result.killed && !result.truncated;
    have = true;
    return ok;
}

bool standalone_pak(const std::string& tag) {
    const std::string pak = pak_root() + "/" + tag + ".pak/launch.sh";
    std::ifstream in(pak);
    if (!in)
        return false;
    const std::string body((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    return body.find("ra-run") == std::string::npos;
}

bool launcher_available(const std::string& tag, const std::string& id, bool fresh = false) {
    if (id == "native")
        return pico_runtime_present(fresh);
    if (const char* user = std::getenv("ZLYME_RA_USER_CORES")) {
        if (user[0] != '\0' && so_present(user, id))
            return true;
    }
    if (so_present(cores_dir(), id))
        return true;
    return standalone_pak(tag);
}

std::vector<std::string> emulator_choices(const std::string& tag, bool fresh) {
    std::vector<std::string> choices;
    auto take = [&](const std::string& path, bool first_only) {
        std::ifstream in(path);
        std::string row;
        while (std::getline(in, row)) {
            if (row.empty() || row[0] == '#')
                continue;
            if (row.compare(0, tag.size() + 1, tag + " ") != 0)
                continue;
            std::string rest = row.substr(tag.size() + 1);
            std::string word;
            for (char ch : rest) {
                if (ch == ' ' || ch == '\t') {
                    if (!word.empty()) {
                        if (launcher_available(tag, word, fresh))
                            choices.push_back(word);
                        word.clear();
                        if (first_only)
                            return;
                    }
                } else {
                    word.push_back(ch);
                }
            }
            if (!word.empty() && launcher_available(tag, word, fresh))
                choices.push_back(word);
            return;
        }
    };
    take(systems_dir() + "/emu-defaults.txt", true);
    const std::size_t defaults = choices.size();
    take(systems_dir() + "/emu-alts.txt", false);
    if (defaults == 1 && choices.size() > 1 && choices[0] == choices[1])
        choices.erase(choices.begin() + 1);
    return choices;
}

void cycle_emulator(int direction) {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr || selection_held)
        return;
    const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
    const std::vector<std::string> choices = emulator_choices(game->tag);
    if (choices.size() < 2)
        return;
    int index = 0;
    if (chosen_key == key) {
        for (int i = 0; i < static_cast<int>(choices.size()); ++i) {
            if (choices[static_cast<size_t>(i)] == chosen_emulator)
                index = i;
        }
    }
    index = (index + direction + static_cast<int>(choices.size())) % static_cast<int>(choices.size());
    chosen_key = key;
    chosen_emulator = choices[static_cast<size_t>(index)];
}

bool try_launch() {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return false;
    if (!launch_still_valid(*game))
        return false;
    const std::string pak = pak_root() + "/" + game->tag + ".pak/launch.sh";
    struct stat st;
    if (lstat(pak.c_str(), &st) != 0 || !S_ISREG(st.st_mode) || S_ISLNK(st.st_mode))
        return false;
    const char* token = std::getenv("ZLYME_UI_LAUNCH_TOKEN");
    const char* token_file = std::getenv("ZLYME_UI_LAUNCH_TOKEN_FILE");
    if (token == nullptr || token[0] == '\0' || token_file == nullptr || token_file[0] == '\0')
        return false;
    std::ifstream token_in(token_file);
    std::string token_line;
    if (!std::getline(token_in, token_line) || token_line != token)
        return false;
    const char* dest_env = std::getenv("ZLYME_LAUNCH_FILE");
    const std::string dest = (dest_env != nullptr && dest_env[0] != '\0') ? dest_env : "/tmp/next";
    std::string error;
    if (!write_launch_record(dest, pak, game->path, &error))
        return false;
    const std::string meta_path = dest + ".meta";
    std::string meta_tmp = meta_path + ".XXXXXX";
    const int meta_fd = mkstemp(meta_tmp.data());
    if (meta_fd < 0) {
        unlink(dest.c_str());
        return false;
    }
    const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
    std::string emulator = "-";
    const std::vector<std::string> choices = emulator_choices(game->tag, true);
    std::string shown;
    if (!choices.empty())
        shown = choices[0];
    if (chosen_key == key && !chosen_emulator.empty())
        shown = chosen_emulator;
    if (!shown.empty() && !launcher_available(game->tag, shown, true)) {
        close(meta_fd);
        unlink(meta_tmp.c_str());
        unlink(dest.c_str());
        return false;
    }
    std::string table_default;
    {
        std::ifstream defaults(systems_dir() + "/emu-defaults.txt");
        std::string row;
        while (std::getline(defaults, row)) {
            if (row.empty() || row[0] == '#')
                continue;
            if (row.compare(0, game->tag.size() + 1, game->tag + " ") != 0)
                continue;
            const auto end = row.find_first_of(" \t", game->tag.size() + 1);
            table_default = row.substr(game->tag.size() + 1,
                                       end == std::string::npos ? std::string::npos : end - (game->tag.size() + 1));
            break;
        }
    }
    if (chosen_key == key && !chosen_emulator.empty())
        emulator = shown;
    else if (!shown.empty() && shown != table_default)
        emulator = shown;
    const std::string meta = std::string("token=") + token + "\nexe=" + pak + "\nrom=" + game->path +
                             "\nvolume=" + game->volume_id + "\ngeneration=" +
                             std::to_string(library_view.generation) + "\nlibrary=" + game->library +
                             "\nrelative=" + game->relative + "\nemulator=" + emulator + "\n";
    if (write(meta_fd, meta.data(), meta.size()) != static_cast<ssize_t>(meta.size())) {
        close(meta_fd);
        unlink(meta_tmp.c_str());
        unlink(dest.c_str());
        return false;
    }
    close(meta_fd);
    if (rename(meta_tmp.c_str(), meta_path.c_str()) != 0) {
        unlink(meta_tmp.c_str());
        unlink(dest.c_str());
        return false;
    }
    return true;
}

void show_screen(Rml::ElementDocument* document) {
    auto page = [&](const char* id, bool on) {
        if (Rml::Element* element = document->GetElementById(id))
            element->SetClass("hidden", !on);
    };
    page("home", model.screen == Screen::Home);
    page("library", model.screen == Screen::Library);
    page("games", model.screen == Screen::Games);
    page("collections", model.screen == Screen::Collections);
    page("collection", model.screen == Screen::Collection);
    page("details", model.screen == Screen::Details);
    page("status", model.screen == Screen::Status);
    page("quick", model.screen == Screen::Quick);
    if (Rml::Element* row = document->GetElementById("row-library"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 0);
    if (Rml::Element* row = document->GetElementById("row-status"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 1);
    if (Rml::Element* row = document->GetElementById("row-quick"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 2);
    if (Rml::Element* body = document->GetElementById("quick-body")) {
        static const char* labels[] = {"Volume", "Brightness", "Wi-Fi", "Bluetooth", "SSH", "Samba", "Syncthing"};
        const std::string text = (model.row >= 0 && model.row < 7) ? labels[model.row] : "Quick";
        std::string state;
        {
            std::lock_guard<std::mutex> lock(quick_mu);
            if (model.row >= 0 && model.row < 7)
                state = quick_lines[model.row];
        }
        body->SetInnerRML("<div class=\"line\">" + rml_text(text) + "</div><div class=\"line\">" +
                          rml_text(state) + "</div>");
    }
    if (Rml::Element* list = document->GetElementById("system-list"))
        list->SetInnerRML(list_rml(Screen::Library));
    if (Rml::Element* list = document->GetElementById("game-list"))
        list->SetInnerRML(list_rml(Screen::Games));
    if (Rml::Element* list = document->GetElementById("collection-list"))
        list->SetInnerRML(list_rml(Screen::Collections));
    if (Rml::Element* list = document->GetElementById("collection-games"))
        list->SetInnerRML(list_rml(Screen::Collection));
    if (Rml::Element* body = document->GetElementById("detail-body"))
        body->SetInnerRML(detail_rml());
    if (Rml::Element* art = document->GetElementById("system-art")) {
        const std::string path = system_art_path();
        art->SetAttribute("src", path);
        art->SetClass("hidden", path.empty());
    }
    if (Rml::Element* art = document->GetElementById("game-art")) {
        const std::string path = game_art_path();
        art->SetAttribute("src", path);
        art->SetClass("hidden", path.empty());
    }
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
    if (model.screen == Screen::Collections)
        return "collections";
    if (model.screen == Screen::Collection)
        return "collection";
    if (model.screen == Screen::Details)
        return "details";
    if (model.screen == Screen::Status)
        return "status";
    if (model.screen == Screen::Quick)
        return "quick";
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
    start_watch(&worker);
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
            const bool scroll_input = input_mode != nullptr && std::strcmp(input_mode, "scroll") == 0;
            const bool browse_input = library_input || scroll_input;
            int scroll_sent = 0;
    if (const char* session = std::getenv("ZLYME_UI_SESSION")) {
        if (std::strcmp(session, "1") == 0) {
            const char* env = std::getenv("ZLYME_UI_RETURN");
            const std::string path = (env != nullptr && env[0] != '\0') ? env : "/run/zlyme/ui-return";
            std::ifstream pending(path);
            if (pending)
                return_pending = true;
        }
    }
    if (status == 0) {
        while (!model.quit) {
            frame_painted = false;
            take_library();
            if (quick_dirty.exchange(false)) {
                dirty = true;
                if (!quick_running.load())
                    quick_expect.store(false);
            }
            if (library_refresh.exchange(false))
                library_retry = true;
            sync_lists();
            drain_pads(&pads, &worker);
            if (!Backend::ProcessEvents(context, on_key, false))
                break;
            drain_pads(&pads, &worker);
            remember_selection();
            const bool in_lists = model.screen == Screen::Library || model.screen == Screen::Games ||
                                  model.screen == Screen::Details || model.screen == Screen::Collections ||
                                  model.screen == Screen::Collection;
            if (return_pending)
                request_library(&worker, true);
            else if (in_lists)
                request_library(&worker, !library_visit || library_retry);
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
                library_input && !scroll_input && library_done && library_painted &&
                (model.screen == Screen::Games ||
                 (model.screen == Screen::Library && model.list_count == 0));
            const bool list_shot = demo && browse_input && library_painted &&
                                   model.screen == Screen::Games && !screenshot.empty() && !shot;
            const bool want_shot = ((demo && settled) || list_shot) && !screenshot.empty() && !shot;
            if (!present(want_shot, screenshot, &shot, &err)) {
                std::cerr << "zlyme-ui: " << err << '\n';
                status = 1;
                break;
            }
            if (demo && (settled || library_finished) && (screenshot.empty() || shot))
                model.quit = true;
            std::cerr << "zlyme-ui: screen " << screen_name();
            if (model.screen == Screen::Library || model.screen == Screen::Games) {
                std::cerr << " rows=" << model.list_count << " row=" << model.row << " window=" << model.window;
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
                } else if (browse_input) {
                    push_key(SDLK_RETURN);
                } else {
                    push_key(SDLK_DOWN);
                    push_key(SDLK_RETURN);
                }
                continue;
            }
            if (demo && browse_input && library_painted && model.screen == Screen::Library &&
                model.list_count > 0 && !games_sent) {
                games_sent = true;
                push_key(SDLK_RETURN);
                continue;
            }
            if (demo && scroll_input && library_painted && model.screen == Screen::Games && scroll_sent < 30 &&
                model.list_count > 30) {
                scroll_sent += 1;
                push_key(SDLK_DOWN);
                continue;
            }
            if (demo && scroll_input && library_painted && model.screen == Screen::Games && scroll_sent >= 30)
                model.quit = true;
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
            const bool scan_ready = scan_state != nullptr && scan_state->done.load();
            if (wait < 0 && (worker.event_type() == 0 || worker.busy() || library_scanning.load() ||
                             library_refresh.load() || scan_ready || quick_expect.load()))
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
    stop_watch();
    stop_library();
    stop_quick();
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
