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
void start_quick(int row);
void stop_quick();
std::string quick_state = "command result is not a hardware reading";
std::mutex quick_mu;
std::thread quick_thread;
std::atomic<bool> quick_running{false};
std::atomic<bool> quick_dirty{false};
std::atomic<bool> quick_cancel{false};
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
    if (model.screen == Screen::Details && action == Action::Confirm) {
        if (try_launch())
            model.quit = true;
        dirty = true;
        return false;
    }
    if (model.screen == Screen::Collection && action == Action::Confirm) {
        open_collection_entry();
        dirty = true;
        return false;
    }
    if (model.screen == Screen::Quick && action == Action::Confirm) {
        start_quick(model.row);
        dirty = true;
        return false;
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
    if (model.screen == Screen::Details && action == Action::Confirm) {
        if (try_launch())
            model.quit = true;
        dirty = true;
        return;
    }
    if (model.screen == Screen::Collection && action == Action::Confirm) {
        open_collection_entry();
        dirty = true;
        return;
    }
    if (model.screen == Screen::Quick && action == Action::Confirm) {
        start_quick(model.row);
        dirty = true;
        return;
    }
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
    if (model.screen != Screen::Games)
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
                         model.screen == Screen::Collections || model.screen == Screen::Collection;
    if (!listing)
        return current;
    int count = 0;
    if (current && library_view.registry_ok && library_view.catalog_ok) {
        model.collections_first = !library_view.collections.empty();
        if (library_serial != applied_serial) {
            if (!selected_tag.empty()) {
                const bool generation_changed = library_view.generation_kind != selected_kind ||
                                                library_view.generation != selected_generation;
                const int system = find_system(library_view, selected_tag);
            if (model.screen == Screen::Library)
                model.row = system >= 0 ? system + (model.collections_first ? 1 : 0) : 0;
            if (model.screen == Screen::Games) {
                if (system < 0) {
                    model.system_index = -1;
                    model.row = 0;
                } else {
                    model.system_index = system;
                    const int restored =
                        find_game_row(library_view, selected_tag, selected_library, selected_relative,
                                      selected_volume, generation_changed);
                    model.row = restored >= 0 ? restored : 0;
                }
            }
            }
            applied_serial = library_serial;
        }
        if (model.screen == Screen::Library)
            count = static_cast<int>(library_view.systems.size()) + (model.collections_first ? 1 : 0);
        else if (model.screen == Screen::Collections) {
            std::string previous;
            for (const CollectionEntry& entry : library_view.collections) {
                if (entry.collection != previous) {
                    count += 1;
                    previous = entry.collection;
                }
            }
        } else if (model.screen == Screen::Collection) {
            std::string name;
            int index = 0;
            std::string previous;
            for (const CollectionEntry& entry : library_view.collections) {
                if (entry.collection != previous) {
                    if (index == model.collection_index)
                        name = entry.collection;
                    index += 1;
                    previous = entry.collection;
                }
            }
            for (const CollectionEntry& entry : library_view.collections) {
                if (entry.collection == name)
                    count += 1;
            }
        } else if (model.system_index >= 0 &&
                   model.system_index < static_cast<int>(library_view.systems.size()))
            count = games_for(library_view.systems[static_cast<size_t>(model.system_index)].tag);
    }
    model.list_count = count;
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
        std::string wanted;
        if (screen == Screen::Collection) {
            int index = 0;
            std::string previous;
            for (const CollectionEntry& entry : library_view.collections) {
                if (entry.collection == previous)
                    continue;
                if (index == model.collection_index)
                    wanted = entry.collection;
                index += 1;
                previous = entry.collection;
            }
        }
        int index = 0;
        std::string previous;
        for (const CollectionEntry& entry : library_view.collections) {
            if (screen == Screen::Collections) {
                if (entry.collection == previous)
                    continue;
                body += row_text(index, entry.collection);
                previous = entry.collection;
                index += 1;
                continue;
            }
            if (entry.collection != wanted)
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
    if (game == nullptr)
        return "<div class=\"line\">No game</div>";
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
        std::ifstream defaults(systems_dir() + "/emu-defaults.txt");
        std::ifstream alts(systems_dir() + "/emu-alts.txt");
        std::string row;
        while (std::getline(defaults, row)) {
            if (row.compare(0, game->tag.size() + 1, game->tag + " ") == 0)
                line("default " + row.substr(game->tag.size() + 1));
        }
        while (std::getline(alts, row)) {
            if (row.compare(0, game->tag.size() + 1, game->tag + " ") == 0)
                line("alternatives " + row.substr(game->tag.size() + 1));
        }
    }
    const std::string pak = pak_root() + "/" + game->tag + ".pak/launch.sh";
    struct stat st;
    const bool installed = lstat(pak.c_str(), &st) == 0 && S_ISREG(st.st_mode) && !S_ISLNK(st.st_mode);
    line(installed ? "Launch" : "Launcher not installed");
    return body;
}

bool launch_still_valid(const GameRow& game) {
    const Publication now = read_publication(registry_path(), generation_path());
    if (!same_publication(library_view.seen, now))
        return false;
    struct stat st;
    if (lstat(game.path.c_str(), &st) != 0 || S_ISLNK(st.st_mode))
        return false;
    if (!S_ISREG(st.st_mode) && !S_ISDIR(st.st_mode))
        return false;
    const std::string id = volume_id_of(library_volumes_path(registry_path()), game.library);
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
        int which = 0;
        std::string previous;
        for (const CollectionEntry& entry : library_view.collections) {
            if (entry.collection == previous)
                continue;
            if (which == model.collection_index)
                wanted = entry.collection;
            which += 1;
            previous = entry.collection;
        }
        int index = 0;
        const CollectionEntry* chosen = nullptr;
        for (const CollectionEntry& entry : library_view.collections) {
            if (entry.collection != wanted)
                continue;
            if (index == model.row)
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

void start_quick(int row) {
    if (quick_running.load())
        return;
    if (quick_thread.joinable())
        quick_thread.join();
    quick_cancel.store(false);
    quick_running.store(true);
    const std::string bin = row == 0 ? status_tool("zlyme-audio") : status_tool("zlyme-brightness");
    const std::string verb = row == 0 ? "setSystemVolume" : "adjust";
    const std::string value = row == 0 ? "+5" : "+1";
    {
        std::lock_guard<std::mutex> lock(quick_mu);
        quick_state = "pending";
    }
    const Uint32 event_type = active_worker != nullptr ? active_worker->event_type() : 0;
    quick_thread = std::thread([bin, verb, value, event_type] {
        const char* args[] = {bin.c_str(), verb.c_str(), value.c_str(), nullptr};
        const CommandResult result = run_bounded(args, 1500, 64, &quick_cancel);
        std::string text = "unavailable";
        if (result.started)
            text = (result.finished && result.status == 0 && !result.killed && !result.truncated) ? "command accepted"
                                                                                                  : "command failed";
        {
            std::lock_guard<std::mutex> lock(quick_mu);
            quick_state = text;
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
    });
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
    const std::string meta = std::string("token=") + token + "\nexe=" + pak + "\nrom=" + game->path +
                             "\nvolume=" + game->volume_id + "\ngeneration=" +
                             std::to_string(library_view.generation) + "\n";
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
        const std::string text = model.row == 0 ? "Volume up" : "Brightness up";
        std::string state;
        {
            std::lock_guard<std::mutex> lock(quick_mu);
            state = quick_state;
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
    if (status == 0) {
        while (!model.quit) {
            frame_painted = false;
            take_library();
            if (quick_dirty.exchange(false))
                dirty = true;
            if (library_refresh.exchange(false))
                library_retry = true;
            sync_lists();
            drain_pads(&pads, &worker);
            if (!Backend::ProcessEvents(context, on_key, false))
                break;
            drain_pads(&pads, &worker);
            remember_selection();
            const bool in_lists = model.screen == Screen::Library || model.screen == Screen::Games;
            if (in_lists)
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
                             library_refresh.load() || scan_ready))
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
