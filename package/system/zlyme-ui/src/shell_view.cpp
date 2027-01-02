// Opt-in native shell. Original work, MIT.
// Native presentation follows the approved prototype; visual acceptance remains open.
// No private prototype source or PolyForm palette is included.
// The default face is Atkinson Hyperlegible. DejaVu Sans loads only if that
// face is missing. ZLYME_UI_FONT overrides both.

#include "shell_view.h"

#include "launch_record.h"
#include "library.h"
#include "prefs.h"
#include "recents.h"
#include "shell_model.h"
#include "shell_prefs.h"
#include "idle_blank.h"
#include "shell_games.h"
#include "shell_art.h"
#include "collection_store.h"
#include "appearance_panel.h"
#include "theme_loader.h"
#include "settings_panel.h"
#include "controller_panel.h"
#include "tool_menu.h"
#include "overlays_panel.h"
#include "present.h"
#include "usb_panel.h"
#include "stick_nav.h"

#include "deadline.h"
#include "frontend_ready.h"
#include "os_status.h"
#include "probe_result.h"
#include "screenshot_path.h"
#include "session_error.h"

#include "RmlUi_Backend.h"

#include <RmlUi/Core/Context.h>
#include <RmlUi/Core/Core.h>
#include <RmlUi/Core/Element.h>
#include <RmlUi/Core/ElementDocument.h>
#include <RmlUi/Core/Property.h>

#include <SDL3/SDL.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <deque>
#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <fstream>
#include <filesystem>
#include <initializer_list>
#include <iostream>
#include <map>
#include <sstream>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/inotify.h>
#include <sys/prctl.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

namespace zlyme {
namespace {

Model model;
bool dirty = true;
void wake_shell(std::uint32_t event_type);

IdleBlank idle_blank;
bool idle_prefs_loaded = false;
std::atomic<bool> idle_busy{false};
std::thread idle_thread;
std::atomic<int> idle_blank_result{0};
std::atomic<int> idle_unblank_result{0};
std::uint32_t idle_event_type = 0;
int idle_suspend_timeout_s = 0;
bool idle_suspend_requested = false;

void refresh_idle_prefs() {
    const ShellPrefsFile prefs = load_shell_prefs_file();
    if (prefs.status == ShellPrefsStatus::Ready || prefs.status == ShellPrefsStatus::Absent) {
        idle_blank.timeout_s = prefs.value.screen_timeout;
        idle_suspend_timeout_s = prefs.value.suspend_timeout;
    } else {
        idle_blank.timeout_s = 0;
        idle_suspend_timeout_s = 0;
    }
#ifdef ZLYME_UI_HOST_TEST
    if (const char* seconds = std::getenv("ZLYME_UI_IDLE_SECONDS"))
        idle_blank.timeout_s = idle_suspend_timeout_s = std::atoi(seconds);
#endif
    idle_prefs_loaded = true;
}

const char* idle_suspend_path() {
#ifdef ZLYME_UI_HOST_TEST
    const char* env = std::getenv("ZLYME_UI_IDLE_SUSPEND");
    if (env != nullptr && env[0] != '\0')
        return env;
#endif
    return "/run/zlyme/idle-suspend";
}

void clear_idle_suspend_request() {
    unlink(idle_suspend_path());
    idle_suspend_requested = false;
}

// A scrape queue runs without the shell. The lock its daemon holds is the
// only sign of it here.
bool scrape_queue_running() {
    const char* path = "/storage/.config/ZcrapeGoat/daemon/daemon.lock";
#ifdef ZLYME_UI_HOST_TEST
    if (const char* env = std::getenv("ZLYME_UI_SCRAPE_LOCK"))
        path = env;
#endif
    const int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0)
        return false;
    const bool held = flock(fd, LOCK_SH | LOCK_NB) != 0 && errno == EWOULDBLOCK;
    close(fd);
    return held;
}

// The screen may go dark over running work, but sleep would cut it off.
void request_idle_suspend(bool working) {
    if (idle_suspend_timeout_s <= 0 || idle_blank.phase != IdlePhase::Blanked || idle_blank.blanked_at == 0)
        return;
    if (SDL_GetTicks() - idle_blank.blanked_at < static_cast<std::uint32_t>(idle_suspend_timeout_s) * 1000u)
        return;
    if (idle_suspend_requested || working || scrape_queue_running())
        return;
    const char* path = idle_suspend_path();
    if (std::strcmp(path, "/run/zlyme/idle-suspend") == 0)
        mkdir("/run/zlyme", 0755);
    const int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC | O_NOFOLLOW, 0600);
    if (fd < 0)
        return;
    const char body[] = "suspend\n";
    if (write(fd, body, sizeof body - 1) == static_cast<ssize_t>(sizeof body - 1))
        idle_suspend_requested = true;
    close(fd);
}

void note_activity() {
    idle_note_input(&idle_blank, SDL_GetTicks());
    clear_idle_suspend_request();
}

void finish_idle_thread() {
    if (idle_thread.joinable() && !idle_busy.load())
        idle_thread.join();
}

void shutdown_idle_thread() {
    if (idle_thread.joinable())
        idle_thread.join();
}

void start_idle_command(const char* verb, std::atomic<int>* result_slot) {
    finish_idle_thread();
    if (idle_busy.load())
        return;
    idle_busy.store(true);
    result_slot->store(0);
    const std::uint32_t wake_type = idle_event_type;
    idle_thread = std::thread([verb, result_slot, wake_type] {
        const std::string tool = status_tool("zlyme-brightness");
        const char* args[] = {tool.c_str(), verb, nullptr};
        const CommandResult result = run_bounded(args, 1500, 64);
        result_slot->store(result.finished && result.status == 0 ? 1 : -1);
        idle_busy.store(false);
        wake_shell(wake_type);
    });
}

void apply_idle_unblank() {
    finish_idle_thread();
    if (idle_unblank_result.load() != 0 && !idle_busy.load()) {
        idle_complete(&idle_blank, idle_unblank_result.load() > 0, SDL_GetTicks());
        idle_unblank_result.store(0);
    }
    if (!idle_should_unblank(idle_blank))
        return;
    idle_begin_unblank(&idle_blank);
    start_idle_command("unblank", &idle_unblank_result);
}

void apply_idle_blank() {
    finish_idle_thread();
    if (idle_blank_result.load() != 0 && !idle_busy.load()) {
        idle_complete(&idle_blank, idle_blank_result.load() > 0, SDL_GetTicks());
        idle_blank_result.store(0);
    }
    if (!idle_prefs_loaded)
        refresh_idle_prefs();
    if (idle_blank.last_input == 0)
        idle_note_input(&idle_blank, SDL_GetTicks());
    if (!idle_should_blank(idle_blank, SDL_GetTicks()))
        return;
    idle_begin_blank(&idle_blank);
    start_idle_command("blank", &idle_blank_result);
}

bool consume_wake_input() {
    if (idle_blank.suppress_until_release && idle_blank.phase == IdlePhase::Active) {
        clear_idle_suspend_request();
        return true;
    }
    if (!idle_consume_wake(&idle_blank, SDL_GetTicks()))
        return false;
    clear_idle_suspend_request();
    return true;
}

struct RailView {
    LinkState wifi = LinkState::Unknown;
    LinkState bluetooth = LinkState::Unknown;
    bool battery_known = false;
    int battery = -1;
    int charging = -1;
    bool seen = false;
};
RailView rail_view;
std::string clock_shown;
bool rail_dirty = false;
#ifdef ZLYME_UI_HOST_TEST
int list_builds = 0;
int rail_applies = 0;
int rail_builds_prev = -1;
int rail_builds_now = -1;
#endif
bool try_launch();
std::string settings_rml();
bool settings_action(Action action, StatusWorker* worker);
bool controller_tool_action(Action action, StatusWorker* worker);
bool open_controller_tool(int row);
bool open_collection_entry();
bool open_recent_entry();
void start_quick(int row, int direction);
void start_quick_read();
void stop_quick();
void stop_prefs();
void note_prefs_choice(const GameRow& game, const Publication& seen, const std::string& emulator, bool available,
                       const std::string& governor = {}, bool touch_governor = false);
void open_options_draft();
void cycle_governor(int direction);
void cycle_disc(int direction);
bool confirm_options();
int options_row_count();
void options_adjust(int direction);
void clear_options_draft();
int options_selected_row();
void stop_pico();
void abandon_launch();
std::string about_rml();
void cycle_emulator(int direction);
std::vector<std::string> emulator_choices(const std::string& tag, bool fresh = false, bool* blocked = nullptr,
                                          const std::string& identity = {}, std::uint64_t serial = 0,
                                          PicoAnswer* native_state = nullptr, bool* native_seen = nullptr,
                                          const std::string& launch_backend = {});
void apply_return_record();
void reapply_saved_game();
bool sync_lists();
std::string storage_rml();
bool storage_action(Action action);
std::string controllers_rml();
std::string controller_menu_rml();
void paint_hud(Rml::ElementDocument* document);
void seed_osd();
void apply_nav_action(Action action, StatusWorker* worker);
void request_controller_action(int row, StatusWorker* worker);
void take_controller_action();
void take_storage_action();
void request_storage_populate(const std::string& root, StatusWorker* worker);
void wake_shell(std::uint32_t event_type);
bool games_action(Action action);
bool question_action(Action action, StatusWorker* worker);
const Question* open_question();
#ifdef ZLYME_UI_HOST_TEST
std::string script_trace();
#endif
void paint_game_picker(Rml::ElementDocument* document);
void restore_search_context();
int saved_number(const std::string& text);
int osd_percent(const std::string& text);
const GameRow* selected_game();
bool open_system_options();
bool pref_target_ok(const GameRow& game);
std::string parent_relative(const std::string& relative);
std::uint64_t osd_seq_seen = 0;
zlyme::StickNav stick_nav;
zlyme::DpadNav dpad_nav;
bool dpad_held = false;
bool nav_hold_suppress = false;
Screen nav_hold_screen = Screen::Library;
#ifdef ZLYME_UI_HOST_TEST
bool host_stick_present = false;
int host_stick_x = 0;
int host_stick_y = 0;
bool host_dpad_present = false;
zlyme::StickAction host_dpad = zlyme::StickAction::None;
#endif
std::string pending_tool_return;
std::string quick_lines[7] = {"unread", "unread", "unread", "unread", "unread", "unread", "unread"};
std::string quick_saved[7] = {"unread", "unread", "unread", "unread", "unread", "unread", "unread"};
std::string quick_effective[7] = {"unread", "unread", "unread", "unread", "unread", "unread", "unread"};
std::mutex quick_mu;
std::thread quick_thread;
std::thread quick_read_thread;
std::thread radio_thread;
std::atomic<bool> quick_running{false};
std::atomic<bool> radio_running{false};
std::mutex radio_mu;
CommandResult radio_result;
std::atomic<bool> quick_reading{false};
std::atomic<bool> quick_press_pending{false};
#ifdef ZLYME_UI_HOST_TEST
std::atomic<int> quick_deferred{0};
std::atomic<int> host_overlap{0};
std::string host_shot_path;
std::uint64_t usb_painted_at = 0;
std::string host_box_path;
std::string host_markup_path;
Rml::ElementDocument* host_document = nullptr;
#endif
std::atomic<int> quick_press_row{-1};
std::atomic<int> quick_press_direction{0};
std::atomic<bool> quick_dirty{false};
std::atomic<bool> prefs_dirty{false};
std::atomic<bool> quick_cancel{false};
std::atomic<bool> quick_expect{false};
bool selection_held = false;
bool frame_painted = false;
int frame_nodes = 0;
std::atomic<bool> accept_pad{false};
StatusWorker* active_worker = nullptr;
struct ControllerActionState {
    std::mutex mu;
    std::atomic<bool> done{false};
    std::uint64_t visit = 0;
    bool writing = false;
    std::string message;
};
std::thread controller_action_thread;
std::shared_ptr<ControllerActionState> controller_action_state;
std::atomic<bool> controller_action_cancel{false};
std::uint64_t controller_action_visit = 1;
// A removable medium. The id names the card itself, not its device path.
struct FormatDevice {
    std::string dev;
    std::string label;
    std::string id;
    bool ext4 = false;
};

struct StorageActionState {
    std::mutex mu;
    std::atomic<bool> done{false};
    std::string message;
    std::string working;
    bool listing = false;
    std::vector<FormatDevice> devices;
};
std::thread storage_action_thread;
std::shared_ptr<StorageActionState> storage_action_state;

// Deletes one ROM with its saves, artwork, choices and Recents row. The owner
// checks the card and the file again before it removes anything.
struct GameDelete {
    std::atomic<bool> done{false};
    bool ok = false;
    bool other_card = false;
};
std::thread game_delete_thread;
std::shared_ptr<GameDelete> game_delete;

enum class PadNote { Up, Down, Left, Right, Confirm, Back, Menu, Search, Aux, Added, Removed };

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

std::string ttf_family(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in)
        return {};
    auto u16 = [&](uint16_t* out) {
        unsigned char b[2];
        if (!in.read(reinterpret_cast<char*>(b), 2))
            return false;
        *out = static_cast<uint16_t>((b[0] << 8) | b[1]);
        return true;
    };
    auto u32 = [&](uint32_t* out) {
        unsigned char b[4];
        if (!in.read(reinterpret_cast<char*>(b), 4))
            return false;
        *out = (uint32_t(b[0]) << 24) | (uint32_t(b[1]) << 16) | (uint32_t(b[2]) << 8) | b[3];
        return true;
    };
    uint32_t scaler = 0;
    uint16_t tables = 0;
    if (!u32(&scaler) || !u16(&tables))
        return {};
    in.seekg(6, std::ios::cur);
    uint32_t name_at = 0;
    for (uint16_t i = 0; i < tables; ++i) {
        char tag[4];
        uint32_t offset = 0;
        if (!in.read(tag, 4))
            return {};
        in.seekg(4, std::ios::cur);
        if (!u32(&offset))
            return {};
        in.seekg(4, std::ios::cur);
        if (std::string(tag, 4) == "name")
            name_at = offset;
    }
    if (name_at == 0 || !in.seekg(name_at))
        return {};
    uint16_t count = 0;
    uint16_t string_offset = 0;
    if (!u16(&count) || !u16(&count) || !u16(&string_offset))
        return {};
    for (uint16_t i = 0; i < count; ++i) {
        uint16_t platform = 0;
        uint16_t encoding = 0;
        uint16_t language = 0;
        uint16_t name_id = 0;
        uint16_t length = 0;
        uint16_t offset = 0;
        if (!u16(&platform) || !u16(&encoding) || !u16(&language) || !u16(&name_id) || !u16(&length) ||
            !u16(&offset))
            return {};
        if (name_id != 1 || platform != 3 || encoding != 1 || (length % 2) != 0)
            continue;
        const auto mark = in.tellg();
        in.seekg(name_at + string_offset + offset);
        std::string family;
        for (uint16_t n = 0; n < length; n += 2) {
            uint16_t unit = 0;
            if (!u16(&unit))
                return {};
            if (unit < 128)
                family.push_back(static_cast<char>(unit));
        }
        in.seekg(mark);
        if (!family.empty())
            return family;
    }
    return {};
}

std::string theme_dir() {
#ifdef ZLYME_UI_HOST_TEST
    if (const char* env = std::getenv("ZLYME_UI_THEME"))
        if (env[0] != '\0')
            return env;
#endif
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
    case SDL_GAMEPAD_BUTTON_NORTH:
        kind = PadNote::Search;
        break;
    case SDL_GAMEPAD_BUTTON_WEST:
        kind = PadNote::Aux;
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

std::string session_error_text;
enum class PowerAsk { None, Shutdown, Reboot };
PowerAsk power_ask = PowerAsk::None;
bool settings_restart_ask = false;
bool settings_boot_captured = false;
Action settings_leave_action = Action::Back;
std::string storage_help;

enum class StorageKind { Status, Portmaster, Folders, Populate, Eject, Format, FormatDevice };
struct StorageRow {
    PresentItem item;
    StorageKind kind = StorageKind::Status;
    std::string path;
};
std::vector<StorageRow> storage_rows;
std::vector<std::string> storage_pm_roots;
std::string storage_pm_current;
bool storage_pm_ready = false;
bool storage_pm_listed = false;
// Create game folders lists one row per library on its own page.
bool storage_folders_open = false;
// Format lists one row per removable medium. The list is read again after a
// card comes or goes.
bool storage_format_open = false;
bool storage_format_ready = false;
std::vector<FormatDevice> storage_format;
// The question of Games and Storage, and what it was asked about. The target is
// kept here, so the answer cannot reach another one.
enum class Asked { Notice, DeleteGame, Collection, Eject, Format, Populate };
Question question;
Asked asked = Asked::Notice;
Screen asked_screen = Screen::Library;
FormatDevice asked_device;
std::string asked_root;
struct stat asked_file;

void ask(Asked about, std::string title, std::string text, std::string accept) {
    asked = about;
    question.open(std::move(title), std::move(text), std::move(accept));
}

void notice(const std::string& text) {
    ask(Asked::Notice, {}, text, {});
}
// Cards come and go while the page is open. The selection follows the row that
// was chosen, not its position. storage_shown is the row last drawn as selected.
std::string storage_anchor;
std::string storage_shown;
bool storage_live = false;

std::string storage_key(const StorageRow& row) {
    const bool by_path = !row.path.empty() && row.kind != StorageKind::Portmaster;
    return std::to_string(static_cast<int>(row.kind)) + '\t' + (by_path ? row.path : row.item.title);
}

std::string storage_format_key() {
    return std::to_string(static_cast<int>(StorageKind::Format)) + "\tFormat removable storage";
}

std::string storage_folders_key() {
    return std::to_string(static_cast<int>(StorageKind::Folders)) + "\tCreate game folders";
}

// The next paint selects this row. An empty key keeps the row number.
void storage_select(const std::string& key) {
    storage_rows.clear();
    storage_anchor = key;
    storage_shown.clear();
    storage_live = false;
}
void refresh_portmaster_location();

bool in_settings_session() {
    if (model.screen == Screen::Settings || model.screen == Screen::Appearance ||
        model.screen == Screen::About || model.screen == Screen::Storage ||
        model.screen == Screen::Controllers || model.screen == Screen::ControllerValues ||
        model.screen == Screen::ControllerTool || model.screen == Screen::SettingsPage)
        return true;
    return model.screen == Screen::Quick &&
           (model.quick_from == Screen::Settings || model.quick_from == Screen::Appearance ||
            model.quick_from == Screen::About || model.quick_from == Screen::Storage ||
            model.quick_from == Screen::Controllers || model.quick_from == Screen::ControllerValues ||
            model.quick_from == Screen::ControllerTool || model.quick_from == Screen::SettingsPage);
}

bool settings_leave_action_now(Action action) {
    if (!in_settings_session())
        return false;
    if (model.screen == Screen::Quick)
        return model.focus == Focus::Rail && (action == Action::Up || action == Action::Down);
    if (model.focus != Focus::Rail)
        return false;
    return action == Action::Up || action == Action::Down || action == Action::Back;
}

std::string bootcfg_path() {
    const char* env = std::getenv("ZLYME_BOOTCFG_FILE");
    return env && env[0] ? env : "/tmp/zlyme-bootcfg";
}

bool bootcfg_command(const char* verb) {
    const std::string bin = status_tool("zlyme-bootcfg");
    const std::string file = bootcfg_path();
    const char* args[] = {bin.c_str(), verb, file.c_str(), nullptr};
    const CommandResult ran = run_bounded(args, 1500, 256);
    return ran.started && ran.finished && !ran.killed && !ran.truncated && !ran.io_error &&
           !ran.kill_failed && !ran.wait_failed && ran.status == 0;
}

void capture_settings_boot() {
    if (settings_boot_captured)
        return;
    if (!bootcfg_command("capture"))
        return;
    settings_boot_captured = true;
}

bool settings_boot_dirty() {
    return settings_boot_captured && bootcfg_command("dirty");
}

bool arm_power_flag(const char* name) {
    if (std::strcmp(name, "poweroff") != 0 && std::strcmp(name, "reboot") != 0)
        return false;
    const char* dir = "/tmp";
#ifdef ZLYME_UI_HOST_TEST
    // Host tests never create the real session flags.
    const char* env = std::getenv("ZLYME_UI_POWER_DIR");
    if (env == nullptr || env[0] == '\0')
        return false;
    dir = env;
#endif
    struct stat st {};
    if (lstat(dir, &st) != 0 || S_ISLNK(st.st_mode) || !S_ISDIR(st.st_mode))
        return false;
    const std::string path = std::string(dir) + "/" + name;
    if (lstat(path.c_str(), &st) == 0 && (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode)))
        return false;
    std::string tmp = std::string(dir) + "/.zlyme-power-XXXXXX";
    const int fd = mkstemp(tmp.data());
    if (fd < 0)
        return false;
    const char mark = '\n';
    const bool wrote = write(fd, &mark, 1) == 1 && fsync(fd) == 0;
    const bool closed = close(fd) == 0;
    if (!wrote || !closed) {
        unlink(tmp.c_str());
        return false;
    }
    if (lstat(path.c_str(), &st) == 0 && (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))) {
        unlink(tmp.c_str());
        return false;
    }
    if (rename(tmp.c_str(), path.c_str()) != 0) {
        unlink(tmp.c_str());
        return false;
    }
    return true;
}

// The pad helper owns the motor and the saved gain. A missing helper or a
// failed pulse never changes a power action or the start.
void haptic_pulse() {
    const ShellPrefsFile prefs = load_shell_prefs_file();
    if ((prefs.status != ShellPrefsStatus::Ready && prefs.status != ShellPrefsStatus::Absent) || !prefs.value.haptics)
        return;
    const std::string bin = status_tool("zlyme-gamepad-ff");
    const char* args[] = {bin.c_str(), "pulse", nullptr};
    run_bounded(args, 600, 128);
}

// The start pulse runs beside the first frame, never before it.
std::thread haptic_thread;

bool request_power(const char* name) {
    if (!arm_power_flag(name))
        return false;
    haptic_pulse();
    return true;
}

UsbPanel* usb_panel = nullptr;
AppearancePanel* appearance_panel = nullptr;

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
    case Rml::Input::KI_F2:
        action = Action::Aux;
        break;
    case Rml::Input::KI_F3:
        action = Action::Search;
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
    if ((action == Action::Up || action == Action::Down || action == Action::Left ||
         action == Action::Right) &&
        nav_hold_suppress)
        return false;
    apply_nav_action(action, active_worker);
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
            zlyme::stick_reset(&stick_nav);
            zlyme::dpad_reset(&dpad_nav);
            nav_hold_suppress = true;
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
    else if (note.kind == PadNote::Search)
        action = Action::Search;
    else if (note.kind == PadNote::Aux)
        action = Action::Aux;
    if (note.kind == PadNote::Up || note.kind == PadNote::Down || note.kind == PadNote::Left ||
        note.kind == PadNote::Right) {
        // Held directional input stays suppressed across a screen change
        // until release. Confirm, Back and the other buttons still apply.
        if (nav_hold_suppress)
            return;
        zlyme::StickAction direction = zlyme::StickAction::Up;
        if (note.kind == PadNote::Down)
            direction = zlyme::StickAction::Down;
        else if (note.kind == PadNote::Left)
            direction = zlyme::StickAction::Left;
        else if (note.kind == PadNote::Right)
            direction = zlyme::StickAction::Right;
        zlyme::dpad_press(&dpad_nav, direction, static_cast<std::uint64_t>(SDL_GetTicks()));
    }
    apply_nav_action(action, worker);
}

OverlaysPanel* overlays_panel = nullptr;

void reset_nav_holds() {
    zlyme::stick_reset(&stick_nav);
    zlyme::dpad_reset(&dpad_nav);
    nav_hold_suppress = true;
}

bool nav_holds_released(std::vector<OpenPad>* pads) {
    if (pads != nullptr) {
        for (const OpenPad& pad : *pads) {
            if (pad.pad == nullptr)
                continue;
            if (SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_UP) ||
                SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_DOWN) ||
                SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_LEFT) ||
                SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_RIGHT))
                return false;
            const int ax = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTX);
            const int ay = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTY);
            if (zlyme::stick_abs(ax) >= zlyme::kStickRelease || zlyme::stick_abs(ay) >= zlyme::kStickRelease)
                return false;
        }
    }
#ifdef ZLYME_UI_HOST_TEST
    if (host_dpad_present && host_dpad != zlyme::StickAction::None)
        return false;
    if (host_stick_present && (zlyme::stick_abs(host_stick_x) >= zlyme::kStickRelease ||
                               zlyme::stick_abs(host_stick_y) >= zlyme::kStickRelease))
        return false;
#endif
    const bool* keys = SDL_GetKeyboardState(nullptr);
    if (keys != nullptr &&
        (keys[SDL_SCANCODE_UP] || keys[SDL_SCANCODE_DOWN] || keys[SDL_SCANCODE_LEFT] ||
         keys[SDL_SCANCODE_RIGHT]))
        return false;
    return true;
}

void apply_nav_action(Action action, StatusWorker* worker) {
    if (consume_wake_input()) {
        reset_nav_holds();
        return;
    }
    note_activity();
    if (overlays_panel) {
        if (overlays_panel->done()) {
            overlays_panel = nullptr;
            model.screen = Screen::Tools;
            model.focus = Focus::Content;
            dirty = true;
        } else {
            const auto type = worker ? worker->event_type() : 0;
            overlays_panel->input(action, [type] { wake_shell(type); });
            if (overlays_panel->done()) {
                overlays_panel = nullptr;
                model.screen = Screen::Tools;
                model.focus = Focus::Content;
            }
            dirty = true;
            return;
        }
    }
    if (usb_panel) {
        const auto type = worker ? worker->event_type() : 0;
        usb_panel->input(action, [type] { wake_shell(type); });
        dirty = true;
        return;
    }
    const bool content = model.focus == Focus::Content;
    if (game_delete != nullptr)
        return;
    if (!session_error_text.empty()) {
        if (action == Action::Confirm || action == Action::Back)
            session_error_text.clear();
        dirty = true;
        return;
    }
    if (settings_restart_ask) {
        if (action == Action::Confirm) {
            if (request_power("reboot"))
                model.quit = true;
            else
                session_error_text = "Reboot was not armed";
            settings_restart_ask = false;
        } else if (action == Action::Back) {
            settings_restart_ask = false;
            apply_action(&model, settings_leave_action, begin_pending, worker);
        }
        dirty = true;
        return;
    }
    if (question_action(action, worker)) {
        dirty = true;
        return;
    }
    if (games_action(action)) {
        dirty = true;
        return;
    }
    if (model.screen == Screen::Appearance && content && appearance_panel) {
        const auto type = worker ? worker->event_type() : 0;
        if (appearance_panel->input(action, [type] { wake_shell(type); })) {
            dirty = true;
            return;
        }
    }
    if (content && model.screen == Screen::Details && action == Action::Confirm) {
        if (!selection_held && confirm_options())
            model.quit = true;
        dirty = true;
        return;
    }
    if (content && action == Action::Confirm && !selection_held &&
        (model.screen == Screen::Games || model.screen == Screen::Search || model.screen == Screen::Collection ||
         model.screen == Screen::Recents)) {
        const Screen from = model.screen;
        const int keep = from == Screen::Search ? model.search_row : model.row;
        if (from == Screen::Collection) {
            if (!open_collection_entry()) {
                dirty = true;
                return;
            }
            model.screen = Screen::Collection;
        } else if (from == Screen::Recents) {
            if (!open_recent_entry()) {
                dirty = true;
                return;
            }
            model.screen = Screen::Recents;
        }
        if (try_launch())
            model.quit = true;
        else if (from == Screen::Search || from == Screen::Collection || from == Screen::Recents) {
            model.screen = from;
            model.row = keep;
        }
        dirty = true;
        return;
    }
    if (content && model.screen == Screen::Controllers && action == Action::Confirm &&
        model.row != static_cast<int>(ControllerRow::Values)) {
        if (open_controller_tool(model.row)) {
            dirty = true;
            return;
        }
        if (controller_action_state != nullptr) {
            session_error_text = "Controller action pending";
        } else {
            request_controller_action(model.row, worker);
        }
        dirty = true;
        return;
    }
    if (content && controller_tool_action(action, worker)) {
        dirty = true;
        return;
    }
    if (content && model.screen == Screen::Tools && action == Action::Confirm) {
        if (tool_is_overlays(model.row)) {
            if (tool_available(model.row)) {
                model.screen = Screen::Overlays;
                model.focus = Focus::Content;
            }
        } else if (launch_tool(model.row)) {
            model.quit = true;
        } else if (tool_available(model.row)) {
            session_error_text = tool_title(model.row) + " could not start";
        }
        dirty = true;
        return;
    }
    if (content && model.screen == Screen::Collection && action == Action::Confirm) {
        if (!selection_held)
            open_collection_entry();
        dirty = true;
        return;
    }
    if (content && model.screen == Screen::Recents && action == Action::Confirm) {
        if (!selection_held)
            open_recent_entry();
        dirty = true;
        return;
    }
    if (content && model.screen == Screen::Quick && power_ask != PowerAsk::None) {
        if (action == Action::Confirm) {
            selection_held = false;
            const bool shutdown = power_ask == PowerAsk::Shutdown;
            if (request_power(shutdown ? "poweroff" : "reboot"))
                model.quit = true;
            else
                session_error_text = shutdown ? "Shutdown was not armed" : "Reboot was not armed";
            power_ask = PowerAsk::None;
            dirty = true;
            return;
        }
        power_ask = PowerAsk::None;
        if (action == Action::Back) {
            dirty = true;
            return;
        }
    }
    if (content && model.screen == Screen::Quick) {
        const bool slider = model.row == 0 || model.row == 1;
        const bool tile = model.row >= 2 && model.row <= 6;
        if (model.row == 7 && action == Action::Confirm) {
            session_error_text = "Sleep stays with the power button and the lid";
            dirty = true;
            return;
        }
        if ((model.row == 8 || model.row == 9) && action == Action::Confirm) {
            selection_held = false;
            power_ask = model.row == 8 ? PowerAsk::Shutdown : PowerAsk::Reboot;
            dirty = true;
            return;
        }
        if (slider && (action == Action::Left || action == Action::Right)) {
            start_quick(model.row, action == Action::Left ? -1 : 1);
            dirty = true;
            return;
        }
        if (tile && action == Action::Confirm) {
            start_quick(model.row, 1);
            dirty = true;
            return;
        }
    }
    if (content && model.screen == Screen::Details && (action == Action::Left || action == Action::Right)) {
        options_adjust(action == Action::Right ? 1 : -1);
        dirty = true;
        return;
    }
    if (content && settings_action(action, worker)) {
        dirty = true;
        return;
    }
    if (content && model.screen == Screen::Storage && storage_action(action)) {
        dirty = true;
        return;
    }
    if (settings_boot_dirty() && settings_leave_action_now(action)) {
        settings_restart_ask = true;
        settings_leave_action = action;
        dirty = true;
        return;
    }
    if (!(model.focus == Focus::Rail && (action == Action::Up || action == Action::Down)))
        note_navigation(&selection_held, model.screen, action);
    const Screen was = model.screen;
    const Focus was_focus = model.focus;
    apply_action(&model, action, begin_pending, worker);
    if (was != Screen::Appearance && was != Screen::Quick && model.screen == Screen::Appearance && appearance_panel)
        appearance_panel->start_visit();
    if (was_focus == Focus::Rail && model.focus == Focus::Content && model.screen == Screen::Games)
        reapply_saved_game();
    if (was == Screen::Quick && model.screen != Screen::Quick) {
        power_ask = PowerAsk::None;
        sync_lists();
    }
    if (was == Screen::Controllers && model.screen != Screen::Controllers) {
        ++controller_action_visit;
        if (controller_action_state != nullptr && !controller_action_state->writing)
            controller_action_cancel.store(true);
    }
    if (was == Screen::Details && model.screen != Screen::Details && model.screen != Screen::Quick) {
        clear_options_draft();
        abandon_launch();
    }
    if (was != Screen::Quick && model.screen == Screen::Quick)
        start_quick_read();
    dirty = true;
}

zlyme::StickAction read_dpad(std::vector<OpenPad>* pads) {
#ifdef ZLYME_UI_HOST_TEST
    if (host_dpad_present)
        return host_dpad;
#endif
    if (pads == nullptr)
        return zlyme::StickAction::None;
    for (const OpenPad& pad : *pads) {
        if (pad.pad == nullptr)
            continue;
        if (SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_UP))
            return zlyme::StickAction::Up;
        if (SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_DOWN))
            return zlyme::StickAction::Down;
        if (SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_LEFT))
            return zlyme::StickAction::Left;
        if (SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_RIGHT))
            return zlyme::StickAction::Right;
    }
    return zlyme::StickAction::None;
}

void apply_dir_action(zlyme::StickAction move, StatusWorker* worker) {
    if (move == zlyme::StickAction::None)
        return;
    Action action = Action::Up;
    if (move == zlyme::StickAction::Down)
        action = Action::Down;
    else if (move == zlyme::StickAction::Left)
        action = Action::Left;
    else if (move == zlyme::StickAction::Right)
        action = Action::Right;
    apply_nav_action(action, worker);
}

void sample_stick(std::vector<OpenPad>* pads, StatusWorker* worker) {
    if (model.screen != nav_hold_screen) {
        nav_hold_screen = model.screen;
        reset_nav_holds();
    }
    if (nav_hold_suppress) {
        if (!nav_holds_released(pads))
            return;
        nav_hold_suppress = false;
    }
    const zlyme::StickAction dpad = read_dpad(pads);
    dpad_held = dpad != zlyme::StickAction::None;
    if (dpad_held) {
        apply_dir_action(zlyme::dpad_tick(&dpad_nav, dpad, static_cast<std::uint64_t>(SDL_GetTicks())), worker);
    } else {
        zlyme::dpad_tick(&dpad_nav, zlyme::StickAction::None, static_cast<std::uint64_t>(SDL_GetTicks()));
    }
    int x = 0;
    int y = 0;
#ifdef ZLYME_UI_HOST_TEST
    if (host_stick_present) {
        x = host_stick_x;
        y = host_stick_y;
    }
#endif
    if (pads != nullptr) {
        int best = -1;
        for (const OpenPad& pad : *pads) {
            if (pad.pad == nullptr)
                continue;
            const int ax = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTX);
            const int ay = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTY);
            const int mag = zlyme::stick_abs(ax) > zlyme::stick_abs(ay) ? zlyme::stick_abs(ax)
                                                                       : zlyme::stick_abs(ay);
            if (mag > best) {
                best = mag;
                x = ax;
                y = ay;
            }
        }
    }
    const zlyme::StickAction move =
        zlyme::stick_tick(&stick_nav, x, y, static_cast<std::uint64_t>(SDL_GetTicks()), dpad_held);
    apply_dir_action(move, worker);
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

void wake_shell(std::uint32_t event_type) {
    if (!wake_live.load() || event_type == 0)
        return;
    std::lock_guard<std::mutex> wake(sdl_wake_mu);
    if (!wake_live.load())
        return;
    SDL_Event event{};
    event.type = event_type;
    SDL_PushEvent(&event);
}
std::thread library_thread;
std::shared_ptr<ScanState> scan_state;
std::atomic<bool> library_scanning{false};

struct PlaylistState {
    std::mutex mu;
    std::condition_variable cv;
    std::atomic<bool> done{false};
    std::string key;
    PlaylistView view;
};
std::thread playlist_thread;
std::shared_ptr<PlaylistState> playlist_state;
std::thread playlist_obsolete_thread;
std::shared_ptr<PlaylistState> playlist_obsolete_state;
PlaylistView playlist_cache;
std::string playlist_cache_key;
bool playlist_ready = false;

struct ControllersView {
    bool pending = true;
    bool input_ok = false;
    bool input_unavailable = false;
    int manage = -1;
    std::string builtin;
    std::string devices;
    bool cal_ok = false;
    std::string deadzone_left;
    std::string deadzone_right;
    std::string left_file = "absent";
    std::string right_file = "absent";
    std::string left_active;
    std::string right_active;
    std::string left_body;
    std::string right_body;
    std::string raw;
};
struct ControllersState {
    std::mutex mu;
    std::condition_variable cv;
    std::atomic<bool> done{false};
    ControllersView view;
};
std::thread controllers_thread;
std::shared_ptr<ControllersState> controllers_state;
struct AboutHelpers {
    std::string ip = "Unavailable";
    std::string busybox = "Unavailable";
    std::string ssh_password = "Unavailable";
    std::string samba_password = "Unavailable";
    std::string sync_user = "Unavailable";
    std::string sync_password = "Unavailable";
};
struct AboutState {
    std::mutex mu;
    std::atomic<bool> done{false};
    AboutHelpers helpers;
};
std::thread about_thread;
std::shared_ptr<AboutState> about_state;
AboutHelpers about_helpers;
bool about_helpers_ready = false;
ControllersView controllers_cache;
std::string controllers_final;
int controllers_lx = 0;
int controllers_ly = 0;
int controllers_rx = 0;
int controllers_ry = 0;
bool controllers_ready = false;
bool controllers_visit = false;
SettingsPanel settings_panel;
ControllerPanel controller_panel;
std::string hud_kind;
std::string hud_value;
int hud_percent = -1;
std::uint64_t hud_until = 0;
std::atomic<bool> controllers_cancel{false};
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
std::string selected_collection_volume;
std::string selected_entry_key;
int selected_entry_seen = -1;
bool return_pending = false;
GenerationKind selected_kind = GenerationKind::Absent;
int selected_generation = 0;
int selected_disc = -1;
std::thread watch_thread;
int watch_wake = -1;
std::thread osd_watch_thread;
int osd_watch_wake = -1;
bool osd_watch_live = false;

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
        LibraryView view = scan_libraries(registry_path(), generation_path(), systems_dir(), &state->cancel,
                                          [] {
                                              const ShellPrefsFile loaded = load_shell_prefs_file();
                                              return loaded.status == ShellPrefsStatus::Ready && loaded.value.show_empty;
                                          }());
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
        wake_shell(event_type);
    });
}

void reapply_saved_game() {
    if (selection_held || selected_tag.empty() || model.screen != Screen::Games)
        return;
    std::lock_guard<std::mutex> lock(library_mu);
    const bool generation_changed = library_view.generation_kind != selected_kind ||
                                    library_view.generation != selected_generation;
    const int restored = find_game_row(library_view, selected_tag, selected_library, selected_relative,
                                       selected_volume, generation_changed);
    if (restored < 0)
        return;
    const int system = find_system(library_view, selected_tag);
    if (system >= 0)
        model.system_index = system;
    model.row = restored;
    model.games_row = restored;
    model.games_place = Screen::Games;
    if (system >= 0 && system < static_cast<int>(library_view.systems.size()))
        model.list_count = games_for(library_view.systems[static_cast<size_t>(system)].tag);
    model.games_count = model.list_count;
    reveal_selection(&model);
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
    std::string kind;
    std::string exe;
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
        take("kind", &kind);
        take("exe", &exe);
    }
    in.close();
    unlink(path.c_str());
    return_pending = false;
    if (kind == "tool") {
        pending_tool_return = exe;
        model.screen = Screen::Tools;
        model.focus = Focus::Content;
        dirty = true;
        return;
    }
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
        selected_disc = -1;
        model.screen = Screen::Games;
        model.back_screen = Screen::Library;
        return;
    }
    model.system_index = system;
    model.row = row;
    model.games_row = row;
    model.games_place = Screen::Games;
    model.screen = Screen::Games;
    model.back_screen = Screen::Library;
    model.focus = Focus::Content;
    model.list_count = games_for(tag);
    model.games_count = model.list_count;
    selection_held = false;
}

std::string playlist_key(const GameRow& game, std::uint64_t serial, GenerationKind kind, int generation) {
    return game.path + "\n" + game.volume_id + "\n" + std::to_string(serial) + "\n" +
           std::to_string(static_cast<int>(kind)) + "\n" + std::to_string(generation);
}

std::string current_playlist_key_locked(const GameRow& game) {
    return playlist_key(game, library_serial, library_view.generation_kind, library_view.generation);
}

void reap_obsolete_playlist() {
    if (playlist_obsolete_state == nullptr || !playlist_obsolete_state->done.load())
        return;
    if (playlist_obsolete_thread.joinable())
        playlist_obsolete_thread.join();
    playlist_obsolete_state.reset();
}

void take_playlist() {
    reap_obsolete_playlist();
    if (playlist_state == nullptr || !playlist_state->done.load())
        return;
    std::string finished_key;
    PlaylistView finished;
    {
        std::lock_guard<std::mutex> lock(playlist_state->mu);
        finished_key = playlist_state->key;
        finished = playlist_state->view;
    }
    if (playlist_thread.joinable())
        playlist_thread.join();
    playlist_state.reset();
    std::string want;
    {
        std::lock_guard<std::mutex> lock(library_mu);
        if (model.screen == Screen::Details) {
            if (const GameRow* game = selected_game())
                want = current_playlist_key_locked(*game);
        }
    }
    if (!want.empty() && finished_key == want) {
        playlist_cache = std::move(finished);
        playlist_cache_key = finished_key;
        playlist_ready = true;
    } else {
        playlist_ready = false;
        playlist_cache_key.clear();
    }
    dirty = true;
}

void request_playlist(StatusWorker* worker, const GameRow& game, const std::string& key) {
    reap_obsolete_playlist();
    if (playlist_ready && playlist_cache_key == key)
        return;
    if (playlist_state != nullptr && playlist_state->key == key)
        return;
    if (playlist_state != nullptr && !playlist_state->done.load()) {
        if (playlist_obsolete_state != nullptr && !playlist_obsolete_state->done.load())
            return;
        if (playlist_obsolete_thread.joinable())
            playlist_obsolete_thread.join();
        playlist_obsolete_thread = std::move(playlist_thread);
        playlist_obsolete_state = playlist_state;
        playlist_state.reset();
    } else if (playlist_thread.joinable()) {
        playlist_thread.join();
    }
    auto state = std::make_shared<PlaylistState>();
    state->key = key;
    playlist_state = state;
    playlist_ready = false;
    const Uint32 event_type = worker != nullptr ? worker->event_type() : 0;
    GameRow copy = game;
    playlist_thread = std::thread([state, copy, event_type] {
        PlaylistView view = playlist_view(copy);
        {
            std::lock_guard<std::mutex> lock(state->mu);
            state->view = std::move(view);
        }
        state->done.store(true);
        state->cv.notify_all();
        wake_shell(event_type);
    });
}

PlaylistView current_playlist(const GameRow& game) {
    if (playlist_ready && playlist_cache_key == current_playlist_key_locked(game))
        return playlist_cache;
    return {};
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
    {
        std::lock_guard<std::mutex> lock(library_mu);
        restore_search_context();
    }
    playlist_ready = false;
    playlist_cache_key.clear();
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
    auto stop_playlist_worker = [](std::thread& thread, std::shared_ptr<PlaylistState>& state) {
        if (state != nullptr) {
            std::unique_lock<std::mutex> lock(state->mu);
            state->cv.wait_for(lock, std::chrono::milliseconds(400), [&] { return state->done.load(); });
        }
        if (thread.joinable()) {
            if (state != nullptr && state->done.load())
                thread.join();
            else
                thread.detach();
        }
        state.reset();
    };
    stop_playlist_worker(playlist_thread, playlist_state);
    stop_playlist_worker(playlist_obsolete_thread, playlist_obsolete_state);
    playlist_ready = false;
    controllers_cancel.store(true);
    if (controllers_thread.joinable())
        controllers_thread.join();
    controllers_state.reset();
    controllers_ready = false;
    if (about_thread.joinable())
        about_thread.join();
    about_state.reset();
    about_helpers_ready = false;
    if (controller_action_state != nullptr && !controller_action_state->writing)
        controller_action_cancel.store(true);
    if (controller_action_thread.joinable())
        controller_action_thread.join();
    controller_action_state.reset();
    if (game_delete_thread.joinable())
        game_delete_thread.join();
    if (storage_action_thread.joinable())
        storage_action_thread.join();
    storage_action_state.reset();
    if (haptic_thread.joinable())
        haptic_thread.join();
    settings_panel.stop();
    controller_panel.stop();
}

bool command_complete(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated && !result.io_error &&
           !result.wait_failed && !result.kill_failed;
}

bool parse_u8(const std::string& text, int* value) {
    if (text.empty() || text.size() > 3)
        return false;
    int parsed = 0;
    for (char ch : text) {
        if (ch < '0' || ch > '9')
            return false;
        parsed = parsed * 10 + (ch - '0');
    }
    if (parsed > 255)
        return false;
    *value = parsed;
    return true;
}

bool calibration_file_valid(const std::string& body) {
    int seen[6] = {};
    int values[6] = {};
    const char* keys[] = {"x_min", "x_max", "y_min", "y_max", "x_zero", "y_zero"};
    std::string line;
    auto take_line = [&](const std::string& row) {
        if (row.empty() || row[0] == '#')
            return true;
        const auto eq = row.find('=');
        if (eq == std::string::npos || eq == 0)
            return false;
        const std::string key = row.substr(0, eq);
        int slot = -1;
        for (int i = 0; i < 6; ++i) {
            if (key == keys[i])
                slot = i;
        }
        int number = 0;
        if (slot < 0 || seen[slot] || !parse_u8(row.substr(eq + 1), &number))
            return false;
        seen[slot] = 1;
        values[slot] = number;
        return true;
    };
    for (char ch : body) {
        if (ch == '\n') {
            if (!take_line(line))
                return false;
            line.clear();
        } else {
            line.push_back(ch);
        }
    }
    if (!line.empty() && !take_line(line))
        return false;
    for (int flag : seen) {
        if (!flag)
            return false;
    }
    return values[0] < values[4] && values[4] < values[1] && values[2] < values[5] && values[5] < values[3] &&
           values[4] - values[0] > 2 && values[1] - values[4] > 2 && values[5] - values[2] > 2 &&
           values[3] - values[5] > 2;
}

std::string active_calibration_text(const std::string& body) {
    const char* keys[] = {"x_min", "x_saved_zero", "x_runtime_zero", "x_max", "x_source",
                          "y_min", "y_saved_zero", "y_runtime_zero", "y_max", "y_source"};
    int seen[10] = {};
    int values[8] = {};
    std::string line;
    auto take_line = [&](const std::string& row) {
        if (row.empty())
            return true;
        const auto eq = row.find('=');
        if (eq == std::string::npos || eq == 0)
            return false;
        const std::string key = row.substr(0, eq);
        int slot = -1;
        for (int i = 0; i < 10; ++i) {
            if (key == keys[i])
                slot = i;
        }
        if (slot < 0 || seen[slot])
            return false;
        seen[slot] = 1;
        if (slot == 4 || slot == 9)
            return !row.substr(eq + 1).empty();
        int number = 0;
        const int value_slot = slot < 4 ? slot : slot - 1;
        if (!parse_u8(row.substr(eq + 1), &number))
            return false;
        values[value_slot] = number;
        return true;
    };
    for (char ch : body) {
        if (ch == '\n') {
            if (!take_line(line))
                return {};
            line.clear();
        } else if (ch != '\r') {
            line.push_back(ch);
        }
    }
    if (!line.empty() && !take_line(line))
        return {};
    for (int flag : seen) {
        if (!flag)
            return {};
    }
    return "X " + std::to_string(values[0]) + "/" + std::to_string(values[1]) + "/" +
           std::to_string(values[2]) + "/" + std::to_string(values[3]) + "  Y " +
           std::to_string(values[4]) + "/" + std::to_string(values[5]) + "/" +
           std::to_string(values[6]) + "/" + std::to_string(values[7]);
}

bool parse_deadzone_value(const std::string& text, std::string* out) {
    if (text.empty() || text.size() > 2)
        return false;
    int value = 0;
    for (char ch : text) {
        if (ch < '0' || ch > '9')
            return false;
        value = value * 10 + (ch - '0');
    }
    if (value > 30)
        return false;
    *out = std::to_string(value);
    return true;
}

ControllersView read_controllers() {
    ControllersView view;
    view.pending = false;
    const std::string input_bin = status_tool("zlyme-input");
    const char* input_args[] = {input_bin.c_str(), "status", nullptr};
    const CommandResult input = run_bounded(input_args, 1500, 256, &controllers_cancel);
    if (command_complete(input) && input.status == 0) {
        std::string text = input.output;
        if (!text.empty() && text.back() == '\n')
            text.pop_back();
        bool clean = !text.empty();
        for (unsigned char ch : text) {
            if (ch < 0x20 || ch == 0x7f)
                clean = false;
        }
        if (clean && text == "unavailable") {
            view.input_unavailable = true;
        } else if (clean && text.compare(0, 7, "manage=") == 0) {
            const auto builtin_at = text.find(" builtin=");
            if (builtin_at != std::string::npos && builtin_at == 8 && (text[7] == '0' || text[7] == '1') &&
                text.find("manage=", 1) == std::string::npos) {
                view.manage = text[7] - '0';
                std::string rest = text.substr(builtin_at + 9);
                const auto devices_at = rest.find(" devices=");
                const std::string builtin = devices_at == std::string::npos ? rest : rest.substr(0, devices_at);
                if ((builtin == "virtual" || builtin == "released") &&
                    rest.find(" builtin=") == std::string::npos) {
                    bool devices_ok = true;
                    std::string devices;
                    if (devices_at != std::string::npos) {
                        devices = rest.substr(devices_at + 9);
                        if (devices.empty() || devices.find(" devices=") != std::string::npos)
                            devices_ok = false;
                        size_t start = 0;
                        while (devices_ok && start <= devices.size()) {
                            const auto comma = devices.find(',', start);
                            const size_t end = comma == std::string::npos ? devices.size() : comma;
                            if (end == start)
                                devices_ok = false;
                            start = comma == std::string::npos ? devices.size() + 1 : comma + 1;
                        }
                    }
                    if (devices_ok) {
                        view.builtin = builtin;
                        view.input_ok = true;
                        if (!devices.empty())
                            view.devices = devices.size() <= 128 ? devices : "composite devices";
                    }
                }
            }
        }
    }
    const std::string cal_bin = status_tool("zlyme-gamepad-cal");
    const char* raw_args[] = {cal_bin.c_str(), "sticks", nullptr};
    const CommandResult raw = run_bounded(raw_args, 1500, 128, &controllers_cancel);
    if (command_complete(raw) && raw.status == 0) {
        std::string text = raw.output;
        while (!text.empty() && (text.back() == '\n' || text.back() == '\r'))
            text.pop_back();
        view.raw = text;
    }
    const char* cal_args[] = {cal_bin.c_str(), "show", nullptr};
    const CommandResult cal = run_bounded(cal_args, 1500, 1024, &controllers_cancel);
    if (command_complete(cal) && cal.status == 0) {
        std::string line;
        std::string pending_key;
        bool left_ok = false;
        bool right_ok = false;
        std::string file_body;
        auto file_header = [](const std::string& row) {
            return row == "active-left" || row == "active-right" || row == "active-deadzone-left" ||
                   row == "active-deadzone-right" || row.compare(0, 7, "driver ") == 0 ||
                   row.compare(0, 15, "persistent-left") == 0 || row.compare(0, 16, "persistent-right") == 0 ||
                   row.compare(0, 19, "persistent-deadzone") == 0;
        };
        auto finish_file = [&] {
            if (pending_key == "active-left" || pending_key == "active-right") {
                std::string* slot = pending_key == "active-left" ? &view.left_active : &view.right_active;
                std::string* body = pending_key == "active-left" ? &view.left_body : &view.right_body;
                *slot = active_calibration_text(file_body);
                *body = file_body;
                file_body.clear();
                return;
            }
            if (pending_key != "persistent-left" && pending_key != "persistent-right")
                return;
            std::string* slot = pending_key == "persistent-left" ? &view.left_file : &view.right_file;
            if (file_body == "(none)")
                *slot = "absent";
            else if (calibration_file_valid(file_body))
                *slot = "present, valid";
            else
                *slot = "present, invalid";
            file_body.clear();
        };
        auto take = [&](const std::string& row) {
            if (file_header(row))
                finish_file();
            if (pending_key == "active-deadzone-left")
                left_ok = parse_deadzone_value(row, &view.deadzone_left);
            else if (pending_key == "active-deadzone-right")
                right_ok = parse_deadzone_value(row, &view.deadzone_right);
            else if ((pending_key == "persistent-left" || pending_key == "persistent-right" ||
                      pending_key == "active-left" || pending_key == "active-right") &&
                     !file_header(row)) {
                if (!file_body.empty())
                    file_body += "\n";
                file_body += row;
                return;
            }
            pending_key.clear();
            if (row == "active-deadzone-left" || row == "active-deadzone-right" || row == "active-left" ||
                row == "active-right" || row.compare(0, 15, "persistent-left") == 0 ||
                row.compare(0, 16, "persistent-right") == 0)
                pending_key = row.compare(0, 15, "persistent-left") == 0   ? "persistent-left"
                              : row.compare(0, 16, "persistent-right") == 0 ? "persistent-right"
                              : row;
        };
        for (char ch : cal.output) {
            if (ch == '\n') {
                take(line);
                line.clear();
            } else if (line.size() < 160) {
                line.push_back(ch);
            } else {
                left_ok = false;
                right_ok = false;
                break;
            }
        }
        if (!line.empty())
            take(line);
        finish_file();
        view.cal_ok = left_ok && right_ok;
    }
    return view;
}

void take_controllers() {
    if (controllers_state == nullptr || !controllers_state->done.load())
        return;
    {
        std::lock_guard<std::mutex> lock(controllers_state->mu);
        controllers_cache = controllers_state->view;
        controllers_ready = true;
        if (model.screen == Screen::ControllerValues) {
            int count = controllers_cache.input_ok ? 3 : 1;
            count += 6;
            count += controllers_cache.cal_ok ? 24 : 1;
            model.list_count = count;
            reveal_selection(&model);
        }
    }
    if (controllers_thread.joinable())
        controllers_thread.join();
    controllers_state.reset();
    dirty = true;
}

AboutHelpers read_about_helpers() {
    AboutHelpers helpers;
    auto tool_line = [](const char* tool, std::initializer_list<const char*> tokens) {
        const std::string bin = status_tool(tool);
        std::vector<const char*> args{bin.c_str()};
        for (const char* token : tokens)
            args.push_back(token);
        args.push_back(nullptr);
        const CommandResult result = run_bounded(args.data(), 1500, 512);
        if (!result.started || !result.finished || result.status != 0)
            return std::string();
        std::string text = result.output;
        while (!text.empty() && (text.back() == '\n' || text.back() == '\r'))
            text.pop_back();
        return text;
    };
    const std::string wifi = tool_line("zlyme-wifi", {"status"});
    if (!wifi.empty()) {
        helpers.ip = "not connected";
        const auto ip_at = wifi.find("ip_address=");
        if (ip_at != std::string::npos) {
            const auto end = wifi.find('\n', ip_at);
            helpers.ip = wifi.substr(ip_at + 11, end == std::string::npos ? std::string::npos : end - (ip_at + 11));
            if (helpers.ip.empty())
                helpers.ip = "not connected";
        }
    }
    const char* bb_args[] = {"busybox", nullptr};
    const CommandResult bb = run_bounded(bb_args, 1500, 256);
    if (bb.started && bb.finished && !bb.output.empty()) {
        const auto nl = bb.output.find('\n');
        helpers.busybox = bb.output.substr(0, nl);
    }
    const std::string ssh = tool_line("zlyme-ssh-auth", {"status"});
    if (ssh.find("set") == 0)
        helpers.ssh_password = "Set";
    else if (ssh.find("empty") == 0)
        helpers.ssh_password = "Empty";
    const std::string samba = tool_line("zlyme-samba-auth", {"status"});
    if (samba.find("set") == 0)
        helpers.samba_password = "Set";
    else if (samba.find("default") == 0)
        helpers.samba_password = "Default";
    const char* sync_env = std::getenv("ZLYME_SYNCTHING_CONFIG");
    const std::string sync_path = (sync_env != nullptr && sync_env[0] != '\0') ? sync_env
                                                                              : "/storage/.config/syncthing/config.xml";
    const std::string sync_bin = status_tool("zlyme-syncthing-gui");
    const char* sync_args[] = {sync_bin.c_str(), "about", sync_path.c_str(), nullptr};
    const CommandResult about = run_bounded(sync_args, 1500, 256);
    if (about.started && about.finished && about.status == 0) {
        const auto nl = about.output.find('\n');
        if (nl != std::string::npos) {
            helpers.sync_user = about.output.substr(0, nl);
            helpers.sync_password = about.output.substr(nl + 1);
            while (!helpers.sync_password.empty() &&
                   (helpers.sync_password.back() == '\n' || helpers.sync_password.back() == '\r'))
                helpers.sync_password.pop_back();
        }
    }
    return helpers;
}

void leave_about() {
    about_helpers_ready = false;
    if (about_state != nullptr && about_state->done.load()) {
        if (about_thread.joinable())
            about_thread.join();
        about_state.reset();
    }
}

void take_about() {
    if (about_state == nullptr || !about_state->done.load())
        return;
    if (model.screen != Screen::About) {
        leave_about();
        return;
    }
    {
        std::lock_guard<std::mutex> lock(about_state->mu);
        about_helpers = about_state->helpers;
        about_helpers_ready = true;
    }
    if (about_thread.joinable())
        about_thread.join();
    about_state.reset();
    dirty = true;
}

void request_about(StatusWorker* worker) {
    if (about_helpers_ready)
        return;
    if (about_state != nullptr)
        return;
    if (about_thread.joinable())
        about_thread.join();
    auto state = std::make_shared<AboutState>();
    about_state = state;
    const Uint32 event_type = worker != nullptr ? worker->event_type() : 0;
    about_thread = std::thread([state, event_type] {
        AboutHelpers helpers = read_about_helpers();
        {
            std::lock_guard<std::mutex> lock(state->mu);
            state->helpers = std::move(helpers);
        }
        state->done.store(true);
        wake_shell(event_type);
    });
}

void request_controllers(StatusWorker* worker) {
    if (controllers_ready)
        return;
    if (controllers_state != nullptr)
        return;
    if (controllers_thread.joinable())
        controllers_thread.join();
    controllers_cancel.store(false);
    auto state = std::make_shared<ControllersState>();
    controllers_state = state;
    const Uint32 event_type = worker != nullptr ? worker->event_type() : 0;
    controllers_thread = std::thread([state, event_type] {
        ControllersView view = read_controllers();
        {
            std::lock_guard<std::mutex> lock(state->mu);
            state->view = std::move(view);
        }
        state->done.store(true);
        state->cv.notify_all();
        wake_shell(event_type);
    });
}

std::string run_controller_action(int row, std::atomic<bool>* cancel) {
    const std::string input = status_tool("zlyme-input");
    const std::string rumble = status_tool("zlyme-gamepad-ff");
    const auto action = static_cast<ControllerRow>(row);
    if (action == ControllerRow::RumbleStrength) {
        const char* read[] = {rumble.c_str(), "show", nullptr};
        const CommandResult current = run_bounded(read, 1500, 64, cancel);
        int gain = -1;
        const bool parsed = command_complete(current) && current.status == 0 &&
                            std::sscanf(current.output.c_str(), "gain=%d", &gain) == 1 && gain >= 0 &&
                            gain <= 100;
        if (!parsed)
            return "Rumble is unreadable";
        gain = gain + 10 > 100 ? 0 : gain + 10;
        const std::string gain_text = std::to_string(gain);
        const char* save[] = {rumble.c_str(), "save", gain_text.c_str(), nullptr};
        const CommandResult written = run_bounded(save, 1500, 128, cancel);
        const CommandResult after = run_bounded(read, 1500, 64, cancel);
        const bool saved = command_complete(after) && after.status == 0 &&
                           after.output.find("gain=" + gain_text) != std::string::npos;
        if (saved && command_complete(written) && written.status == 0)
            return "Rumble saved and applied: " + gain_text + "%";
        // InputPlumber holds the pad and drops a gain change.
        if (saved && command_complete(written) && written.status == 3)
            return "Rumble " + gain_text + "% saved. Takes effect on next boot.";
        if (saved)
            return "Rumble " + gain_text + "% saved; hardware apply was not confirmed";
        return "Rumble was not verified";
    }
    if (action == ControllerRow::TestRumble) {
        const char* args[] = {rumble.c_str(), "test", nullptr};
        const CommandResult pulsed = run_bounded(args, 1500, 128, cancel);
        if (command_complete(pulsed) && pulsed.status == 0)
            return "Rumble test finished";
        return "Rumble test was not confirmed";
    }
    return "Controller action was not accepted";
}

void take_controller_action() {
    if (controller_action_state == nullptr || !controller_action_state->done.load())
        return;
    std::string message;
    std::uint64_t visit = 0;
    {
        std::lock_guard<std::mutex> lock(controller_action_state->mu);
        message = controller_action_state->message;
        visit = controller_action_state->visit;
    }
    if (controller_action_thread.joinable())
        controller_action_thread.join();
    controller_action_state.reset();
    controller_action_cancel.store(false);
    if (visit == controller_action_visit && model.screen == Screen::Controllers)
        session_error_text = message;
    dirty = true;
}

void request_controller_action(int row, StatusWorker* worker) {
    if (controller_action_state != nullptr)
        return;
    if (controller_action_thread.joinable())
        controller_action_thread.join();
    controller_action_cancel.store(false);
    auto state = std::make_shared<ControllerActionState>();
    state->visit = controller_action_visit;
    const auto action = static_cast<ControllerRow>(row);
    state->writing = action == ControllerRow::RumbleStrength || action == ControllerRow::TestRumble;
    controller_action_state = state;
    const Uint32 event_type = worker != nullptr ? worker->event_type() : 0;
    controller_action_thread = std::thread([state, row, event_type] {
        const std::string message = run_controller_action(row, &controller_action_cancel);
        {
            std::lock_guard<std::mutex> lock(state->mu);
            state->message = message;
        }
        state->done.store(true);
        wake_shell(event_type);
    });
}

void take_storage_action() {
    if (storage_action_state == nullptr || !storage_action_state->done.load())
        return;
    std::string message;
    {
        std::lock_guard<std::mutex> lock(storage_action_state->mu);
        message = storage_action_state->message;
        if (storage_action_state->listing) {
            storage_format = std::move(storage_action_state->devices);
            storage_format_ready = true;
        }
    }
    if (storage_action_thread.joinable())
        storage_action_thread.join();
    storage_action_state.reset();
    // Quick Menu may cover the page. Leaving Storage clears this line.
    if (!message.empty())
        storage_help = message;
    dirty = true;
}

std::string library_label(const std::string& path);

constexpr char kReadingMedia[] = "Reading";

template <typename Work>
void start_storage_action(const std::string& working, StatusWorker* worker, Work work) {
    if (storage_action_state != nullptr)
        return;
    if (storage_action_thread.joinable())
        storage_action_thread.join();
    auto state = std::make_shared<StorageActionState>();
    state->working = working;
    storage_action_state = state;
    if (working != kReadingMedia)
        storage_help = working;
    const Uint32 event_type = worker != nullptr ? worker->event_type() : 0;
    storage_action_thread = std::thread([state, work, event_type] {
        work(*state);
        state->done.store(true);
        wake_shell(event_type);
    });
}

void finish_storage_action(StorageActionState& state, const std::string& message) {
    std::lock_guard<std::mutex> lock(state.mu);
    state.message = message;
}

void request_storage_populate(const std::string& root, StatusWorker* worker) {
    start_storage_action("Creating game folders", worker, [root](StorageActionState& state) {
        const std::string bin = status_tool("zlyme-library-populate");
        const char* args[] = {bin.c_str(), root.c_str(), nullptr};
        const CommandResult ran = run_bounded(args, 60000, 512);
        finish_storage_action(state, (command_complete(ran) && ran.status == 0
                                          ? "Game folders created on " : "Game folders were not created on ") +
                                         library_label(root));
    });
}

// The owner decides when an unmount or a format is over. Nothing cuts it off.
void request_storage_eject(StatusWorker* worker) {
    start_storage_action("Ejecting", worker, [](StorageActionState& state) {
        const std::string bin = status_tool("zlyme-storage");
        const char* args[] = {bin.c_str(), "eject", nullptr};
        const CommandResult ran = run_to_completion(args, 4096);
        finish_storage_action(state, command_complete(ran) && ran.status == 0
                                         ? "Ejected. The card can be removed."
                                         : "A card is in use and was not ejected. Do not remove it.");
    });
}

void request_format_list(StatusWorker* worker) {
    start_storage_action(kReadingMedia, worker, [](StorageActionState& state) {
        const std::string bin = status_tool("zlyme-storage-format");
        const char* args[] = {bin.c_str(), "list", nullptr};
        const CommandResult ran = run_bounded(args, 10000, 4096);
        std::vector<FormatDevice> devices;
        std::istringstream in(command_complete(ran) && ran.status == 0 ? ran.output : std::string());
        std::string line;
        while (std::getline(in, line)) {
            const auto first = line.find('\t');
            const auto second = first == line.npos ? line.npos : line.find('\t', first + 1);
            // Without an id the answer could reach another card.
            if (second == line.npos || second + 1 >= line.size() || line.compare(0, 5, "/dev/") != 0)
                continue;
            devices.push_back({line.substr(0, first), line.substr(first + 1, second - first - 1),
                               line.substr(second + 1), false});
        }
        std::lock_guard<std::mutex> lock(state.mu);
        state.listing = true;
        state.devices = std::move(devices);
        if (!command_complete(ran) || ran.status != 0)
            state.message = "Removable storage could not be read";
    });
}

void request_format(const FormatDevice& target, StatusWorker* worker) {
    start_storage_action("Formatting. Do not remove the card.", worker, [target](StorageActionState& state) {
        const std::string bin = status_tool("zlyme-storage-format");
        const char* args[] = {bin.c_str(), "format", target.dev.c_str(), target.ext4 ? "ext4" : "exfat",
                              "ZLYME-LIB", target.id.c_str(), nullptr};
        const CommandResult ran = run_to_completion(args, 65536, true);
        const bool ok = command_complete(ran) && ran.status == 0;
        finish_storage_action(state, ok ? "Format finished" :
                              ran.output.find("another card") != ran.output.npos
                                  ? "Another card is in the slot. Nothing was erased." :
                              ran.output.find("media busy") != ran.output.npos
                                  ? "The card is in use. Nothing was erased." : "Format failed");
    });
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

std::string osd_file_path() {
    const char* env = std::getenv("ZLYME_OSD_FILE");
    if (env != nullptr && env[0] != '\0')
        return env;
    return "/run/zlyme/osd";
}

void start_osd_watch(StatusWorker* worker) {
    int pipe_fd[2];
    if (pipe(pipe_fd) != 0)
        return;
    const int inotify_fd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (inotify_fd < 0) {
        close(pipe_fd[0]);
        close(pipe_fd[1]);
        return;
    }
    const std::string path = osd_file_path();
    const auto slash = path.find_last_of('/');
    const std::string dir = slash == std::string::npos ? std::string(".") : path.substr(0, slash);
    const std::string leaf = slash == std::string::npos ? path : path.substr(slash + 1);
    if (inotify_add_watch(inotify_fd, dir.c_str(), IN_CLOSE_WRITE | IN_MOVED_TO | IN_CREATE | IN_ATTRIB) < 0) {
        close(inotify_fd);
        close(pipe_fd[0]);
        close(pipe_fd[1]);
        return;
    }
    osd_watch_wake = pipe_fd[1];
    const int read_fd = pipe_fd[0];
    osd_watch_live = true;
    osd_watch_thread = std::thread([inotify_fd, read_fd, worker, leaf] {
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
                    if (event->len > 0 && leaf == event->name)
                        relevant = true;
                    offset += static_cast<ssize_t>(sizeof(inotify_event) + event->len);
                }
            }
            if (!relevant)
                continue;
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

void stop_osd_watch() {
    osd_watch_live = false;
    if (osd_watch_wake >= 0) {
        const char wake = 1;
        if (write(osd_watch_wake, &wake, 1) < 0) {
        }
        close(osd_watch_wake);
        osd_watch_wake = -1;
    }
    if (osd_watch_thread.joinable())
        osd_watch_thread.join();
}

bool collection_changed(const CollectionEntry& entry, const std::string& owner, const std::string& name, bool any) {
    return !any || entry.owner != owner || entry.collection != name;
}

int find_collection_index(const std::string& owner, const std::string& name, const std::string& volume,
                          bool generation_changed) {
    if (generation_changed && !durable_volume(volume))
        return -1;
    int index = 0;
    std::string prev_owner;
    std::string prev_name;
    bool any = false;
    for (const CollectionEntry& entry : library_view.collections) {
        if (!collection_changed(entry, prev_owner, prev_name, any))
            continue;
        const bool same_volume = entry.owner_volume == volume;
        const bool browse = !generation_changed && !durable_volume(volume);
        if (entry.owner == owner && entry.collection == name && (browse || same_volume))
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
    // A scan that arrived while Quick Menu was open is not applied yet.
    // Saving the row now would adopt whatever the new card put there.
    if (library_serial != applied_serial)
        return;
    if (model.screen == Screen::Library) {
        const int index = model.row - static_cast<int>(model.collections_first) - static_cast<int>(model.recents_first);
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
            selected_collection_volume.clear();
            for (const CollectionEntry& entry : library_view.collections) {
                if (entry.owner == owner && entry.collection == name) {
                    selected_collection_volume = entry.owner_volume;
                    break;
                }
            }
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
                         model.screen == Screen::Collection || model.screen == Screen::Recents;
    if (!listing) {
        // Settings and Quick do not own the game row. A catalog published
        // while they are open still moves the saved game, so the number
        // restored on the way back has to follow that identity.
        if (current && library_view.registry_ok && library_view.catalog_ok && library_serial != applied_serial &&
            !selection_held && !selected_tag.empty() && model.games_place == Screen::Games) {
            const bool generation_changed = library_view.generation_kind != selected_kind ||
                                            library_view.generation != selected_generation;
            const int restored = find_game_row(library_view, selected_tag, selected_library, selected_relative,
                                               selected_volume, generation_changed);
            if (restored >= 0) {
                model.games_row = restored;
                model.games_count = games_for(selected_tag);
            }
        }
        return current;
    }
    int count = 0;
    if (current && library_view.registry_ok && library_view.catalog_ok) {
        model.collections_first = !library_view.collections.empty();
        const bool had_recents = model.recents_first;
        model.recents_first = (!appearance_panel || appearance_panel->active().show_recents) && recents_count() > 0;
        if (library_serial != applied_serial) {
            selection_held = false;
            const bool generation_changed = library_view.generation_kind != selected_kind ||
                                            library_view.generation != selected_generation;
            if (!selected_tag.empty()) {
                const int system = find_system(library_view, selected_tag);
            if (model.screen == Screen::Library)
                model.row = system >= 0 ? system + ((model.recents_first ? 1 : 0) + (model.collections_first ? 1 : 0)) : 0;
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
                    else {
                        model.row = restored;
                        model.games_row = restored;
                    }
                }
            } else if (model.games_place == Screen::Games && system >= 0) {
                const int restored =
                    find_game_row(library_view, selected_tag, selected_library, selected_relative,
                                  selected_volume, generation_changed);
                if (restored >= 0)
                    model.games_row = restored;
            }
            }
            if ((model.screen == Screen::Collections || model.screen == Screen::Collection) &&
                !selected_collection_name.empty()) {
                const int restored = find_collection_index(selected_collection_owner, selected_collection_name,
                                                           selected_collection_volume, generation_changed);
                if (restored < 0) {
                    selection_held = true;
                    model.collection_index = -1;
                } else {
                    model.collection_index = restored;
                    if (model.screen == Screen::Collections)
                        model.row = restored;
                    if (model.screen == Screen::Collection) {
                        if (selected_entry_key.empty()) {
                            selection_held = true;
                        } else {
                            const int entry_row = find_collection_entry(
                                library_view, selected_collection_owner, selected_collection_name, selected_entry_key,
                                selected_entry_seen, selected_collection_volume, generation_changed);
                            if (entry_row < 0)
                                selection_held = true;
                            else
                                model.row = entry_row;
                        }
                    }
                }
            }
            applied_serial = library_serial;
        } else if (had_recents != model.recents_first && model.screen == Screen::Library && model.row >= 0) {
            model.row = std::max(0, model.row + (model.recents_first ? 1 : -1));
        }
        if (model.screen == Screen::Library)
            count = static_cast<int>(library_view.systems.size()) +
                    ((model.recents_first ? 1 : 0) + (model.collections_first ? 1 : 0));
        else if (model.screen == Screen::Recents)
            count = recents_count();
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

std::string list_row(const std::string& label, bool selected) {
    PresentItem item;
    item.title = label;
    item.role = PresentRole::Nav;
    item.selected = selected;
    return present_value_list({item}, "");
}

struct GamesNavigation {
    TextKeyboard keyboard;
    AlphabetJump alphabet;
    GameSearch search;
    int options_row = 0;
    int options_window = 0;
    bool draft_active = false;
    bool draft_dirty = false;
    bool draft_emulator_dirty = false;
    bool draft_governor_dirty = false;
    std::string draft_emulator;
    std::string draft_governor;
    std::string confirm_owner;
    std::string confirm_name;
    int confirm_index = -1;
    std::string confirm_line;
    std::string confirm_owner_volume;
    std::string confirm_volume;
    GameRow confirm_game;
    Model origin;
    std::uint64_t origin_serial = 0;
    std::uint64_t alphabet_serial = 0;
    bool origin_held = false;
    std::string tag, library, relative, volume;
    GenerationKind generation_kind = GenerationKind::Absent;
    int generation = 0;
    bool system_scope = false;
    bool folder_scope = false;
    bool picking_library = false;
    bool naming_collection = false;
    GameRow system_game;
    GameRow folder_game;
    GameRow folder_rom;
    std::vector<std::string> library_choices;
    std::vector<std::string> library_volumes;
};
GamesNavigation games_nav;

void write_search_restore() {
    if (model.back_screen != Screen::Search || games_nav.search.query.empty())
        return;
    const char* env = std::getenv("ZLYME_UI_SEARCH");
    const std::string path = (env != nullptr && env[0] != '\0') ? env : "/run/zlyme/ui-search";
    std::ofstream out(path);
    if (!out)
        return;
    out << "query=" << games_nav.search.query << "\nrow=" << games_nav.search.row << "\nlibrary="
        << selected_library << "\nrelative=" << selected_relative << "\nvolume=" << selected_volume
        << "\norigin_screen=" << static_cast<int>(games_nav.origin.screen)
        << "\norigin_row=" << games_nav.origin.row << "\norigin_focus="
        << static_cast<int>(games_nav.origin.focus)
        << "\norigin_system=" << games_nav.origin.system_index
        << "\norigin_collection=" << games_nav.origin.collection_index
        << "\norigin_place=" << static_cast<int>(games_nav.origin.games_place)
        << "\norigin_tag=" << games_nav.tag << "\norigin_library=" << games_nav.library
        << "\norigin_relative=" << games_nav.relative << "\norigin_volume=" << games_nav.volume
        << "\norigin_held=" << (games_nav.origin_held ? 1 : 0) << "\n";
}

void restore_search_context() {
    static bool consumed = false;
    if (consumed)
        return;
    consumed = true;
    const char* env = std::getenv("ZLYME_UI_SEARCH");
    const std::string path = (env != nullptr && env[0] != '\0') ? env : "/run/zlyme/ui-search";
    std::ifstream in(path);
    if (!in)
        return;
    std::string query, library, relative, volume, line;
    std::string origin_tag, origin_library, origin_relative, origin_volume;
    int row = 0;
    int origin_screen = static_cast<int>(Screen::Library);
    int origin_row = 0;
    int origin_focus = static_cast<int>(Focus::Content);
    int origin_system = 0;
    int origin_collection = 0;
    int origin_place = static_cast<int>(Screen::Library);
    int origin_held = 0;
    auto parse_int = [](const std::string& text, int* out) {
        if (text.empty())
            return false;
        const bool negative = text.front() == '-';
        const auto digits = negative ? text.substr(1) : text;
        if (digits.empty())
            return false;
        int value = 0;
        for (char ch : digits) {
            if (ch < '0' || ch > '9')
                return false;
            value = value * 10 + (ch - '0');
            if (value > 1000)
                return false;
        }
        *out = negative ? -value : value;
        return true;
    };
    while (std::getline(in, line)) {
        auto take = [&](const char* key, std::string* out) {
            const std::string prefix = std::string(key) + "=";
            if (line.compare(0, prefix.size(), prefix) == 0)
                *out = line.substr(prefix.size());
        };
        take("query", &query);
        take("library", &library);
        take("relative", &relative);
        take("volume", &volume);
        take("origin_tag", &origin_tag);
        take("origin_library", &origin_library);
        take("origin_relative", &origin_relative);
        take("origin_volume", &origin_volume);
        if (line.compare(0, 4, "row=") == 0)
            parse_int(line.substr(4), &row);
        else if (line.compare(0, 14, "origin_screen=") == 0)
            parse_int(line.substr(14), &origin_screen);
        else if (line.compare(0, 11, "origin_row=") == 0)
            parse_int(line.substr(11), &origin_row);
        else if (line.compare(0, 13, "origin_focus=") == 0)
            parse_int(line.substr(13), &origin_focus);
        else if (line.compare(0, 14, "origin_system=") == 0)
            parse_int(line.substr(14), &origin_system);
        else if (line.compare(0, 18, "origin_collection=") == 0)
            parse_int(line.substr(18), &origin_collection);
        else if (line.compare(0, 13, "origin_place=") == 0)
            parse_int(line.substr(13), &origin_place);
        else if (line.compare(0, 12, "origin_held=") == 0)
            parse_int(line.substr(12), &origin_held);
    }
    unlink(path.c_str());
    if (query.empty() || library != selected_library || relative != selected_relative ||
        volume != selected_volume)
        return;
    games_nav.search.query = query;
    games_nav.search.build(library_view, library_serial);
    if (row < 0 || static_cast<std::size_t>(row) >= games_nav.search.matches.size())
        row = 0;
    games_nav.search.row = row;
    games_nav.origin = Model{};
    if (origin_screen >= 0 && origin_screen <= static_cast<int>(Screen::Usb))
        games_nav.origin.screen = static_cast<Screen>(origin_screen);
    games_nav.origin.row = origin_row;
    games_nav.origin.focus = origin_focus == static_cast<int>(Focus::Rail) ? Focus::Rail : Focus::Content;
    games_nav.origin.system_index = origin_system;
    games_nav.origin.collection_index = origin_collection;
    if (origin_place >= 0 && origin_place <= static_cast<int>(Screen::Usb))
        games_nav.origin.games_place = static_cast<Screen>(origin_place);
    games_nav.origin_serial = library_serial;
    games_nav.tag = origin_tag;
    games_nav.library = origin_library;
    games_nav.relative = origin_relative;
    games_nav.volume = origin_volume;
    games_nav.origin_held = origin_held == 1;
    model.screen = Screen::Search;
    model.back_screen = Screen::Search;
    model.row = row;
    model.focus = Focus::Content;
}

bool game_deletable(const GameRow& game) {
    struct stat st;
    return durable_volume(game.volume_id) && lstat(game.path.c_str(), &st) == 0 && S_ISREG(st.st_mode);
}

void start_game_delete(const GameRow& game) {
    if (game_delete != nullptr)
        return;
    auto state = std::make_shared<GameDelete>();
    game_delete = state;
    const Uint32 event_type = idle_event_type;
    game_delete_thread = std::thread([state, game, event_type] {
        const std::string bin = status_tool("zlyme-game-cleanup");
        const char* args[] = {bin.c_str(), "rom", game.path.c_str(), "--volume", game.volume_id.c_str(), nullptr};
        const CommandResult ran = run_to_completion(args, 65536, true);
        struct stat st;
        state->ok = command_complete(ran) && ran.status == 0 && lstat(game.path.c_str(), &st) != 0;
        state->other_card = ran.output.find("another card") != ran.output.npos;
        state->done.store(true);
        wake_shell(event_type);
    });
}

// Removes the collection entry that the question named, if nothing moved since.
void remove_from_collection() {
    auto& nav = games_nav;
    std::string error;
    const std::string live_owner =
        volume_id_of(library_volumes_path(registry_path()), nav.confirm_owner);
    std::string live_line;
    if (!durable_volume(live_owner) || live_owner != nav.confirm_owner_volume ||
        !collection_line_at(nav.confirm_owner, nav.confirm_name, nav.confirm_index, &live_line) ||
        live_line != nav.confirm_line) {
        notice("Collection changed. The ROM and saves stay.");
        return;
    }
    if (!nav.confirm_volume.empty()) {
        const std::string live_game =
            volume_id_of(library_volumes_path(registry_path()), nav.confirm_game.library);
        if (!durable_volume(live_game) || live_game != nav.confirm_volume) {
            notice("Collection changed. The ROM and saves stay.");
            return;
        }
    }
    const std::string volumes = library_volumes_path(registry_path());
    const TextResult published =
        collection_remove_at(nav.confirm_owner, nav.confirm_name, nav.confirm_index, nav.confirm_line, &error, volumes,
                             nav.confirm_owner_volume, nav.confirm_volume, nav.confirm_game.library);
    if (published == TextResult::Published) {
        library_retry = true;
        return;
    }
    if (published == TextResult::Uncertain) {
        notice("Collection write is uncertain. The ROM and saves stay.");
        library_retry = true;
        return;
    }
    notice(error.empty() ? "Collection was not saved. The ROM and saves stay." : error + ". The ROM and saves stay.");
}

bool games_action(Action action) {
    auto& nav = games_nav;
    if (model.screen == Screen::Details && action == Action::Back) {
        if (nav.picking_library) {
            nav.picking_library = false;
            nav.library_choices.clear();
            nav.library_volumes.clear();
            model.screen = Screen::Library;
            model.focus = Focus::Content;
            return true;
        }
        if (nav.folder_scope) {
            nav.folder_scope = false;
            nav.folder_game = GameRow{};
            selected_relative = nav.folder_rom.relative;
            selected_library = nav.folder_rom.library;
            selected_volume = nav.folder_rom.volume_id;
            nav.options_row = 0;
            nav.options_window = 0;
            open_options_draft();
            return true;
        }
    }
    if (model.screen == Screen::Details && (action == Action::Up || action == Action::Down)) {
        const int count = options_row_count();
        if (action == Action::Up && nav.options_row > 0)
            nav.options_row -= 1;
        else if (action == Action::Down && nav.options_row + 1 < count)
            nav.options_row += 1;
        if (nav.options_row < nav.options_window)
            nav.options_window = nav.options_row;
        if (nav.options_row >= nav.options_window + visible_rows(Screen::Details))
            nav.options_window = nav.options_row - visible_rows(Screen::Details) + 1;
        return true;
    }
    if (nav.keyboard.active()) {
        const auto result = nav.keyboard.input(action);
        if (result != TextKeyboard::Result::Submit)
            return true;
        const auto query = nav.keyboard.finish();
        if (query.find_first_not_of(' ') == std::string::npos)
            return true;
        if (nav.naming_collection) {
            nav.naming_collection = false;
            GameRow game;
            bool have = false;
            {
                std::lock_guard<std::mutex> lock(library_mu);
                if (const GameRow* selected = selected_game()) {
                    game = *selected;
                    have = true;
                }
            }
            if (!have || games_nav.system_scope || !collection_name_ok(query)) {
                notice("Collection was not saved. The ROM and saves stay.");
                return true;
            }
            const std::string owner_volume =
                volume_id_of(library_volumes_path(registry_path()), game.library);
            const auto published =
                collection_add_checked(game.library, query, game, owner_volume, game.volume_id, nullptr,
                                       library_volumes_path(registry_path()));
            if (published == TextResult::Published)
                library_retry = true;
            else {
                notice(published == TextResult::Uncertain ? "Collection write is uncertain. The ROM and saves stay."
                                                       : "Collection was not saved. The ROM and saves stay.");
            }
            return true;
        }
        std::lock_guard<std::mutex> lock(library_mu);
        if (model.screen != Screen::Search) {
            nav.origin = model;
            nav.origin_serial = library_serial;
            nav.origin_held = selection_held;
            nav.tag = selected_tag;
            nav.library = selected_library;
            nav.relative = selected_relative;
            nav.volume = selected_volume;
            nav.generation_kind = selected_kind;
            nav.generation = selected_generation;
        }
        nav.search.query = query;
        if (library_ready && !library_scanning.load() && library_view.registry_ok && library_view.catalog_ok)
            nav.search.build(library_view, library_serial);
        else
            nav.search.serial = 0;
        model.screen = Screen::Search;
        model.focus = Focus::Content;
        model.row = model.window = 0;
        return true;
    }
    if (nav.alphabet.active()) {
        int row = nav.alphabet.input(action);
        std::lock_guard<std::mutex> lock(library_mu);
        if (row >= 0 && nav.alphabet_serial == library_serial && !library_scanning.load()) {
            selection_held = false;
            selected_entry_key.clear();
            model.row = row;
            reveal_selection(&model);
        }
        return true;
    }
    const auto screen = model.screen;
    if (action == Action::Aux && (screen == Screen::Library || screen == Screen::Games ||
                                 screen == Screen::Collections || screen == Screen::Collection ||
                                 screen == Screen::Recents)) {
        nav.keyboard.open("Search games", std::string());
        return true;
    }
    if (action == Action::Aux && screen == Screen::Search && !nav.keyboard.active()) {
        std::lock_guard<std::mutex> lock(library_mu);
        nav.alphabet = AlphabetJump{};
        if (!library_ready || library_scanning.load() || !library_view.catalog_ok)
            return true;
        nav.alphabet_serial = library_serial;
        if (nav.search.serial == library_serial) {
            for (int i = 0; i < static_cast<int>(nav.search.matches.size()); ++i) {
                const auto* game = nav.search.at(library_view, library_serial, i);
                if (game)
                    nav.alphabet.add(display_game_name(game->name, game->relative), i);
            }
        }
        nav.alphabet.open();
        return true;
    }
    if (action == Action::Search && model.focus == Focus::Content && screen == Screen::Library) {
        if (open_system_options()) {
            open_options_draft();
            return true;
        }
        if (games_nav.picking_library) {
            model.screen = Screen::Details;
            games_nav.options_row = 0;
            games_nav.options_window = 0;
        }
        return true;
    }
    if (action == Action::Search && model.focus == Focus::Content &&
        (screen == Screen::Games || screen == Screen::Search || screen == Screen::Collection ||
         screen == Screen::Recents)) {
        games_nav.system_scope = false;
        if (screen == Screen::Collection) {
            if (!open_collection_entry())
                return true;
            games_nav.options_row = 0;
            games_nav.options_window = 0;
            open_options_draft();
            return true;
        }
        if (screen == Screen::Recents) {
            if (!open_recent_entry())
                return true;
            games_nav.options_row = 0;
            games_nav.options_window = 0;
            open_options_draft();
            return true;
        }
        {
            std::lock_guard<std::mutex> lock(library_mu);
            const GameRow* game = selected_game();
            if (screen == Screen::Search)
                game = nav.search.at(library_view, library_serial, model.row);
            if (!game)
                return true;
            if (screen == Screen::Search) {
                const int system = find_system(library_view, game->tag);
                const int row = find_game_row(library_view, game->tag, game->library, game->relative, game->volume_id, false);
                if (system < 0 || row < 0)
                    return true;
                model.search_row = model.row;
                model.system_index = system;
                model.row = row;
                selected_tag = game->tag;
                selected_library = game->library;
                selected_relative = game->relative;
                selected_volume = game->volume_id;
            }
            model.back_screen = screen;
            model.screen = Screen::Details;
            nav.options_row = 0;
            nav.options_window = 0;
            selected_disc = -1;
        }
        open_options_draft();
        return true;
    }
    if (action == Action::Aux && model.focus == Focus::Content && screen == Screen::Details) {
        std::lock_guard<std::mutex> lock(library_mu);
        const GameRow* game = selected_game();
        if (!game || !durable_volume(game->volume_id))
            return true;
        nav.confirm_game = *game;
        nav.confirm_owner = game->library;
        if (model.back_screen == Screen::Collection) {
            std::string owner, name;
            if (!collection_identity(model.collection_index, &owner, &name))
                return true;
            nav.confirm_owner = owner;
            nav.confirm_name = name;
            nav.confirm_index = model.collection_row;
            nav.confirm_line.clear();
            nav.confirm_owner_volume.clear();
            nav.confirm_volume.clear();
            nav.confirm_game = GameRow{};
            int seen = 0;
            for (const auto& entry : library_view.collections) {
                if (entry.owner != owner || entry.collection != name)
                    continue;
                if (seen == model.collection_row) {
                    nav.confirm_line = entry.line;
                    nav.confirm_owner_volume = entry.owner_volume;
                    nav.confirm_volume = entry.volume_id;
                    nav.confirm_game.library = entry.library;
                    nav.confirm_game.relative = entry.relative;
                    nav.confirm_game.volume_id = entry.volume_id;
                    break;
                }
                ++seen;
            }
            if (nav.confirm_line.empty() &&
                !collection_line_at(owner, name, model.collection_row, &nav.confirm_line))
                return true;
            if (nav.confirm_owner_volume.empty())
                nav.confirm_owner_volume =
                    volume_id_of(library_volumes_path(registry_path()), owner);
        } else if (collection_contains(library_view, game->library, kFavoritesName, *game)) {
            nav.confirm_name = kFavoritesName;
            nav.confirm_index = 0;
            nav.confirm_line.clear();
            nav.confirm_owner_volume.clear();
            nav.confirm_volume = game->volume_id;
            nav.confirm_game = *game;
            // Find the matching Favorites row so removal keeps other lines.
            int index = 0;
            for (const auto& entry : library_view.collections) {
                if (entry.owner != game->library || entry.collection != kFavoritesName)
                    continue;
                if (!entry.missing && !entry.ambiguous && entry.library == game->library &&
                    entry.relative == game->relative && entry.volume_id == game->volume_id) {
                    nav.confirm_index = index;
                    nav.confirm_line = entry.line;
                    nav.confirm_owner_volume = entry.owner_volume;
                    break;
                }
                ++index;
            }
            if (nav.confirm_line.empty() &&
                !collection_line_at(game->library, kFavoritesName, nav.confirm_index, &nav.confirm_line))
                return true;
            if (nav.confirm_owner_volume.empty())
                nav.confirm_owner_volume =
                    volume_id_of(library_volumes_path(registry_path()), game->library);
        } else {
            nav.confirm_name = kFavoritesName;
            nav.confirm_index = -1;
            nav.confirm_game = *game;
            nav.confirm_owner = game->library;
            nav.confirm_volume = game->volume_id;
            nav.confirm_owner_volume =
                volume_id_of(library_volumes_path(registry_path()), game->library);
            const std::string live_game =
                volume_id_of(library_volumes_path(registry_path()), game->library);
            if (!durable_volume(nav.confirm_owner_volume) || live_game != game->volume_id) {
                notice("Collection changed. The ROM and saves stay.");
                return true;
            }
            const auto published =
                collection_add_checked(game->library, kFavoritesName, *game, nav.confirm_owner_volume,
                                       game->volume_id, nullptr, library_volumes_path(registry_path()));
            if (published == TextResult::Published)
                library_retry = true;
            else {
                notice(published == TextResult::Uncertain ? "Collection write is uncertain. The ROM and saves stay."
                                                       : "Collection was not saved. The ROM and saves stay.");
            }
            return true;
        }
        ask(Asked::Collection, "Remove from " + nav.confirm_name + "?", "The ROM and saves stay.", "Remove");
        return true;
    }
    if (screen != Screen::Search || action == Action::Menu)
        return false;
    std::lock_guard<std::mutex> lock(library_mu);
    if (action == Action::Back) {
        const auto status = model.status;
        model = nav.origin;
        model.status = status;
        if (nav.origin_serial != library_serial || library_scanning.load()) {
            model.screen = model.games_place = Screen::Library;
            model.focus = Focus::Content;
            const int system = find_system(library_view, nav.tag);
            model.row = system < 0 ? 0 : system + static_cast<int>(model.collections_first) +
                                                static_cast<int>(model.recents_first);
            model.window = 0;
        }
        selection_held = nav.origin_serial == library_serial && nav.origin_held;
        selected_tag = nav.tag;
        selected_library = nav.library;
        selected_relative = nav.relative;
        selected_volume = nav.volume;
        selected_kind = nav.generation_kind;
        selected_generation = nav.generation;
        return true;
    }
    if (library_scanning.load() || library_serial != nav.search.serial)
        return true;
    const int count = static_cast<int>(nav.search.matches.size());
    model.list_count = count;
    if (action == Action::Up && model.row > 0)
        --model.row;
    else if (action == Action::Down && model.row + 1 < count)
        ++model.row;
    else if (action == Action::Confirm) {
        const GameRow* game = nav.search.at(library_view, library_serial, model.row);
        if (!game)
            return true;
        const int system = find_system(library_view, game->tag);
        const int row = find_game_row(library_view, game->tag, game->library, game->relative, game->volume_id, false);
        if (system < 0 || row < 0)
            return true;
        model.search_row = model.row;
        nav.search.row = model.row;
        selected_disc = -1;
        model.back_screen = Screen::Search;
        model.system_index = system;
        model.row = row;
        selected_tag = game->tag;
        selected_library = game->library;
        selected_relative = game->relative;
        selected_volume = game->volume_id;
        selected_kind = library_view.generation_kind;
        selected_generation = library_view.generation;
        selection_held = false;
        return false;
    }
    reveal_selection(&model);
    return true;
}

const Question* open_question() {
    if (question.active())
        return &question;
    if (settings_panel.question().active())
        return &settings_panel.question();
    return appearance_panel && appearance_panel->question().active() ? &appearance_panel->question() : nullptr;
}

void paint_game_picker(Rml::ElementDocument* document) {
    const auto& nav = games_nav;
    const bool settings_keys = settings_panel.keyboard_active();
    const Question* asking = open_question();
    const bool shown = nav.keyboard.active() || nav.alphabet.active() || asking != nullptr || settings_keys;
    if (auto* picker = document->GetElementById("game-picker"))
        picker->SetClass("hidden", !shown);
    if (shown) {
        if (auto* body = document->GetElementById("game-picker-body")) {
            if (asking != nullptr)
                body->SetInnerRML(asking->markup());
            else if (settings_keys)
                body->SetInnerRML(settings_panel.keyboard_markup());
            else
                body->SetInnerRML(nav.keyboard.active() ? nav.keyboard.markup() : nav.alphabet.markup());
        }
    }
}

const GameRow* catalog_game(const std::string& volume, const std::string& relative) {
    for (const GameRow& game : library_view.games) {
        if (game.volume_id == volume && game.relative == relative)
            return &game;
    }
    return nullptr;
}

std::string list_rml(Screen screen) {
    std::lock_guard<std::mutex> lock(library_mu);
    if (screen == Screen::Search) {
        if (!library_ready || library_scanning.load() || games_nav.search.serial != library_serial)
            return "<div class=\"line\">Library changed. Press Y to search again.</div>";
        if (games_nav.search.matches.empty())
            return "<div class=\"line\">No matching games</div>";
        model.list_count = static_cast<int>(games_nav.search.matches.size());
        reveal_selection(&model);
        std::string rows;
        for (int i = model.window; i < model.window + visible_rows(screen); ++i) {
            const auto* game = games_nav.search.at(library_view, library_serial, i);
            if (!game)
                break;
            const auto slash = game->library.find_last_of('/');
            const auto source = game->library == "/storage" ? "SD1" : game->library.substr(slash + 1);
            rows += std::string("<div class=\"row search-row") + (i == model.row ? " selected" : "") +
                    "\"><div class=\"search-name\">" + rml_text(display_game_name(game->name, game->relative)) +
                    "</div><div class=\"search-source\">" + rml_text(game->tag + " / " + source) + "</div></div>";
        }
        return rows;
    }
    if (!library_ready || library_scanning.load())
        return "<div class=\"line\">Library pending</div>";
    if (!library_view.registry_ok || !library_view.catalog_ok)
        return "<div class=\"line\">Libraries unavailable</div>";
    if (library_view.systems.empty())
        return library_view.partial ? "<div class=\"line\">Libraries unavailable</div>"
                                     : "<div class=\"line\">No systems</div>";
    auto row_text = [screen](int index, const std::string& text) {
        if (index < model.window || index >= model.window + visible_rows(screen))
            return std::string();
        return list_row(text, index == model.row);
    };
    if (screen == Screen::Library) {
        std::string body;
        int index = 0;
        if (model.recents_first)
            body += row_text(index++, "Recently Played");
        if (model.collections_first)
            body += row_text(index++, "Collections");
        for (const SystemRow& system : library_view.systems)
            body += row_text(index++, display_system_name(system.title, system.tag));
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
            std::string label = entry.missing || entry.ambiguous ? entry.name :
                                display_game_name(entry.name, entry.relative);
            if (entry.missing)
                label += "  missing";
            else if (entry.ambiguous)
                label += "  ambiguous";
            body += row_text(index, label);
            index += 1;
        }
        return body.empty() ? "<div class=\"line\">No games</div>" : body;
    }
    if (screen == Screen::Recents) {
        const RecentsFile file = recents_snapshot();
        std::string body;
        int index = 0;
        for (const RecentRow& recent : file.rows) {
            const GameRow* game = catalog_game(recent.volume, recent.relative);
            std::string label;
            if (game != nullptr)
                label = display_game_name(game->name, game->relative);
            else {
                const auto slash = recent.relative.find_last_of('/');
                label = slash == std::string::npos ? recent.relative : recent.relative.substr(slash + 1);
                label += "  unavailable";
            }
            body += row_text(index, label);
            index += 1;
        }
        return body.empty() ? "<div class=\"line\">No games</div>" : body;
    }
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return "<div class=\"line\">No games</div>";
    const std::string tag = library_view.systems[static_cast<size_t>(model.system_index)].tag;
    // Do not collapse distinct filename suffixes into the same visible label.
    // The existing per-library distinction still applies to identical names.
    std::map<std::string, std::string> raw_names;
    for (const GameRow& game : library_view.games) {
        if (game.tag != tag)
            continue;
        const std::string title = display_game_name(game.name, game.relative);
        const auto inserted = raw_names.emplace(title, game.name);
        if (!inserted.second && inserted.first->second != game.name)
            inserted.first->second.clear();
    }
    std::string body;
    int shown = 0;
    for (const GameRow& game : library_view.games) {
        if (game.tag != tag)
            continue;
        std::string label = display_game_name(game.name, game.relative);
        if (raw_names.at(label).empty())
            label = game.name;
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
    return "/usr/share/zlyme/artbook/system";
}

std::string pak_root() {
    if (const char* env = std::getenv("ZLYME_EMU_PAK_ROOT"))
        return env;
    return "/usr/share/zlyme/paks/Emus";
}

bool regular_under(const std::string& path, std::uint64_t max_bytes) {
    struct stat st;
    if (lstat(path.c_str(), &st) != 0 || S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode))
        return false;
    return st.st_size > 0 && static_cast<std::uint64_t>(st.st_size) <= max_bytes;
}

std::string system_art_unlocked() {
    if (selection_held)
        return {};
    const int index = model.screen == Screen::Library
                          ? model.row - ((model.recents_first ? 1 : 0) + (model.collections_first ? 1 : 0))
                          : model.system_index;
    if (index < 0 || index >= static_cast<int>(library_view.systems.size()))
        return {};
    const std::string path = artbook_dir() + "/(" + library_view.systems[static_cast<size_t>(index)].tag + ").png";
    return regular_under(path, 2 * 1024 * 1024) ? path : std::string();
}

std::string system_art_path() {
    std::lock_guard<std::mutex> lock(library_mu);
    return system_art_unlocked();
}

std::string parent_relative(const std::string& relative) {
    const auto slash = relative.find_last_of('/');
    if (slash == std::string::npos)
        return {};
    return relative.substr(0, slash);
}

const GameRow* selected_game() {
    if (games_nav.system_scope && model.screen == Screen::Details)
        return games_nav.system_game.relative.empty() ? nullptr : &games_nav.system_game;
    if (games_nav.folder_scope && model.screen == Screen::Details)
        return games_nav.folder_game.relative.empty() ? nullptr : &games_nav.folder_game;
    if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
        return nullptr;
    const std::string tag = library_view.systems[static_cast<size_t>(model.system_index)].tag;
    return game_at(tag, model.row);
}

std::string system_relative_of(const std::string& relative) {
    const auto first = relative.find('/');
    if (first == std::string::npos)
        return relative;
    const auto second = relative.find('/', first + 1);
    if (second == std::string::npos)
        return relative;
    return relative.substr(0, second);
}

bool open_system_options() {
    std::lock_guard<std::mutex> lock(library_mu);
    games_nav.picking_library = false;
    games_nav.library_choices.clear();
    games_nav.library_volumes.clear();
    const int index = model.row - static_cast<int>(model.collections_first) - static_cast<int>(model.recents_first);
    if (index < 0 || index >= static_cast<int>(library_view.systems.size()))
        return false;
    const SystemRow& system = library_view.systems[static_cast<size_t>(index)];
    const GameRow* first = nullptr;
    bool merged = false;
    for (const GameRow& game : library_view.games) {
        if (game.tag != system.tag)
            continue;
        if (first == nullptr)
            first = &game;
        else if (game.library != first->library || game.volume_id != first->volume_id)
            merged = true;
        bool seen = false;
        for (const std::string& have : games_nav.library_choices) {
            if (have == game.library)
                seen = true;
        }
        if (!seen && durable_volume(game.volume_id)) {
            games_nav.library_choices.push_back(game.library);
            games_nav.library_volumes.push_back(game.volume_id);
        }
    }
    if (merged) {
        games_nav.picking_library = !games_nav.library_choices.empty();
        model.system_index = index;
        model.back_screen = Screen::Library;
        return false;
    }
    if (first == nullptr || !durable_volume(first->volume_id))
        return false;
    games_nav.system_scope = true;
    games_nav.system_game = *first;
    games_nav.system_game.relative = system_relative_of(first->relative);
    games_nav.system_game.name = system.title;
    games_nav.system_game.path = first->library + "/" + games_nav.system_game.relative;
    games_nav.system_game.bytes = 0;
    model.system_index = index;
    selected_tag = system.tag;
    selected_library = first->library;
    selected_relative = games_nav.system_game.relative;
    selected_volume = first->volume_id;
    selected_kind = library_view.generation_kind;
    selected_generation = library_view.generation;
    model.back_screen = Screen::Library;
    model.screen = Screen::Details;
    games_nav.options_row = 0;
    games_nav.options_window = 0;
    selected_disc = -1;
    return true;
}

std::string game_art_path(std::string* background, std::string* ambient) {
    std::lock_guard<std::mutex> lock(library_mu);
    if (!library_ready || library_scanning.load() || library_serial != applied_serial ||
        (selection_held && model.screen != Screen::Search) ||
        (model.screen != Screen::Search && model.screen != Screen::Games &&
         model.screen != Screen::Collection && model.screen != Screen::Recents))
        return {};
    const GameRow* game = nullptr;
    if (model.screen == Screen::Search) {
        if (!library_scanning.load())
            game = games_nav.search.at(library_view, library_serial, model.row);
    } else if (model.screen == Screen::Recents) {
        const RecentsFile file = recents_snapshot();
        if (model.row >= 0 && static_cast<std::size_t>(model.row) < file.rows.size())
            game = catalog_game(file.rows[static_cast<std::size_t>(model.row)].volume,
                                file.rows[static_cast<std::size_t>(model.row)].relative);
    } else if (model.screen == Screen::Collection) {
        std::string owner, name;
        if (collection_identity(model.collection_index, &owner, &name)) {
            int index = 0;
            for (const auto& entry : library_view.collections) {
                if (entry.owner != owner || entry.collection != name)
                    continue;
                if (index++ != model.row)
                    continue;
                if (!entry.missing && !entry.ambiguous) {
                    const auto found = std::find_if(library_view.games.begin(), library_view.games.end(),
                        [&](const GameRow& candidate) {
                            return candidate.library == entry.library && candidate.relative == entry.relative &&
                                   candidate.volume_id == entry.volume_id;
                        });
                    if (found != library_view.games.end())
                        game = &*found;
                }
                break;
            }
        }
    } else {
        game = selected_game();
    }
    if (game == nullptr)
        return {};
    const auto slash = game->path.find_last_of('/');
    if (slash == std::string::npos)
        return {};
    const std::string dir = game->path.substr(0, slash);
    if (background && appearance_panel && appearance_panel->active().folder_backgrounds) {
        for (const char* name : {"bglist.png", "bg.png", ".media/bglist.png", ".media/bg.png"}) {
            const auto candidate = dir + "/" + name;
            if (regular_under(candidate, 2 * 1024 * 1024)) {
                *background = candidate;
                break;
            }
        }
    }
    std::string stem = game->path.substr(slash + 1);
    const auto dot = stem.find_last_of('.');
    if (dot != std::string::npos)
        stem = stem.substr(0, dot);
    if (ambient && find_system(library_view, game->tag) >= 0) {
        const auto candidate = (std::filesystem::path(artbook_dir()).parent_path() /
                                "ambient" / ("(" + game->tag + ").png")).string();
        if (regular_under(candidate, 2 * 1024 * 1024))
            *ambient = candidate;
    }
    for (const char* ext : {".png", ".jpg", ".jpeg"}) {
        const std::string media = dir + "/.media/" + stem + ext;
        if (regular_under(media, 2 * 1024 * 1024))
            return media;
    }
    // Only a finished native BBS cartridge can act as its own label.
    // The .media cover above takes precedence.
    const std::string name = game->path.substr(slash + 1);
    if ((game->tag == "PICO" || game->tag == "P8") &&
        game->path.find("/Pico-8-native/bbs/") != std::string::npos &&
        name.compare(0, 5, "temp-") != 0 && name.size() > 7 &&
        name.compare(name.size() - 7, 7, ".p8.png") == 0 &&
        regular_under(game->path, 2 * 1024 * 1024))
        return game->path;
    return {};
}

// The same decoded texture that is drawn must provide the dimensions.
// Header-only dimensions must not reserve a Showcase for corrupt artwork.
bool paint_art(Rml::Element* art, const std::string& path, bool full_canvas = false) {
    if (!art)
        return false;
    if (art->GetAttribute<Rml::String>("src", "") != path)
        art->SetAttribute("src", path);
    art->SetClass("hidden", path.empty());
    if (path.empty())
        return false;
    Rml::Vector2f size;
    float ratio = 0.f;
    if (!art->GetIntrinsicDimensions(size, ratio) ||
        !(size.x >= 1.f && size.y >= 1.f && size.x <= 4096.f && size.y <= 4096.f) ||
        (full_canvas && (size.x != 640.f || size.y != 480.f))) {
        art->SetAttribute("src", "");
        art->SetClass("hidden", true);
        return false;
    }
    fit_game_art(art, path);
    return !art->IsClassSet("hidden");
}

enum class BackendState { Ready, Missing, Unchecked, Failed };
BackendState backend_state(const std::string& tag, const std::string& id, const std::string& identity,
                           std::uint64_t serial, bool fresh, const std::string& backend);
std::mutex prefs_mu;
PrefsFile prefs_cache;
bool prefs_loaded = false;
struct PrefView {
    bool loaded = false;
    std::string selected;
    std::string disk;
    std::string suffix;
    bool explicit_choice = false;
};
PrefView preference_view(const GameRow& game, const Publication& current, const std::vector<std::string>& choices,
                         bool use_draft = true);

bool scoped_pref_page() {
    return games_nav.system_scope || games_nav.folder_scope;
}

std::string folder_pref_relative(const GameRow& game) {
    const std::string parent = parent_relative(game.relative);
    if (parent.empty() || parent == system_relative_of(game.relative))
        return {};
    return parent;
}

std::string library_choice_label(const std::vector<std::string>& choices, size_t index) {
    const std::string& path = choices[index];
    const auto slash = path.find_last_of('/');
    const std::string base = slash == std::string::npos ? path : path.substr(slash + 1);
    if (base.empty())
        return path;
    int same = 0;
    for (const std::string& other : choices) {
        const auto other_slash = other.find_last_of('/');
        const std::string other_base =
            other_slash == std::string::npos ? other : other.substr(other_slash + 1);
        if (other_base == base)
            ++same;
    }
    return same > 1 ? path : base;
}

#ifdef ZLYME_UI_HOST_TEST
std::string library_choice_list() {
    std::string joined;
    for (size_t i = 0; i < games_nav.library_choices.size(); ++i) {
        if (i != 0)
            joined += '|';
        joined += library_choice_label(games_nav.library_choices, i);
    }
    return joined;
}
#endif

std::string detail_rml() {
    std::lock_guard<std::mutex> lock(library_mu);
    if (games_nav.picking_library) {
        std::vector<PresentItem> rows;
        for (int i = 0; i < static_cast<int>(games_nav.library_choices.size()); ++i) {
            PresentItem item;
            item.title = library_choice_label(games_nav.library_choices, static_cast<size_t>(i));
            item.role = PresentRole::Nav;
            item.selected = i == games_nav.options_row;
            rows.push_back(item);
        }
        return present_value_list(rows, "Choose the library whose system preferences you want to edit.");
    }
    const GameRow* game = selected_game();
    std::vector<PresentItem> rows;
    if (selection_held || game == nullptr) {
        PresentItem item;
        item.title = "Game";
        item.detail = "Unavailable";
        item.role = PresentRole::Status;
        item.unavailable = true;
        rows.push_back(item);
        return present_value_list(rows, "Return to the list to select a game.");
    }
    auto add = [&](const char* title, const std::string& detail, PresentRole role, bool selected) {
        PresentItem item;
        item.title = title;
        item.detail = detail;
        item.role = role;
        item.selected = selected;
        rows.push_back(item);
    };
    const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
    bool blocked = false;
    bool native_seen = false;
    PicoAnswer native_state = PicoAnswer::Unchecked;
    const std::vector<std::string> choices =
        emulator_choices(game->tag, false, &blocked, key, library_serial, &native_state, &native_seen);
    const PrefView view = preference_view(*game, library_view.seen, choices);
    std::string emulator = view.selected.empty() ? "default" : view.selected;
    if (!view.suffix.empty() && view.suffix != "default")
        emulator += " · " + view.suffix;
    else if (view.selected.empty())
        emulator = view.suffix.empty() ? "default" : view.suffix;
    add("Emulator", emulator, PresentRole::Choice, games_nav.options_row == 0);
    std::string governor = "inherit";
    if (games_nav.draft_dirty) {
        governor = games_nav.draft_governor.empty() ? "inherit · draft" : games_nav.draft_governor + " · draft";
    } else {
        std::lock_guard<std::mutex> prefs(prefs_mu);
        const std::string saved =
            resolve_governor(prefs_cache, game->volume_id, game->relative, parent_relative(game->relative));
        if (!saved.empty()) {
            const PrefsRow* own = find_pref(prefs_cache, game->volume_id, game->relative);
            governor = saved + (own && pref_governor(*own) == saved ? " · saved" : " · inherited");
        }
    }
    add("Governor", governor, PresentRole::Choice, games_nav.options_row == 1);
    if (!scoped_pref_page()) {
        if (model.back_screen == Screen::Collection)
            add("Remove", "Take this row out of the collection", PresentRole::Nav, games_nav.options_row == 2);
        else
            add("Favorite", "Add or remove", PresentRole::Nav, games_nav.options_row == 2);
    }
    add("Inherit", scoped_pref_page() ? "Use the default policy" : "Use folder or system values",
        PresentRole::Nav, games_nav.options_row == (scoped_pref_page() ? 2 : 3));
    add("Save", "Keep this draft", PresentRole::Nav, games_nav.options_row == (scoped_pref_page() ? 3 : 4));
    if (!scoped_pref_page()) {
        add("Launch", "Start this game", PresentRole::Nav, games_nav.options_row == 5);
        const PlaylistView listed = current_playlist(*game);
        if (selected_disc >= static_cast<int>(listed.discs.size()))
            selected_disc = -1;
        if (!listed.discs.empty()) {
            const std::string disc = selected_disc < 0 ? "playlist" : listed.discs[static_cast<std::size_t>(selected_disc)];
            add("Disc", disc, PresentRole::Choice, games_nav.options_row == 6);
        }
        add("Collection", "Add to a named list", PresentRole::Nav,
            games_nav.options_row == (listed.discs.empty() ? 6 : 7));
        if (!folder_pref_relative(*game).empty()) {
            const int folder_row = listed.discs.empty() ? 7 : 8;
            add("Folder", "Edit this folder", PresentRole::Nav, games_nav.options_row == folder_row);
        }
        if (game_deletable(*game))
            add("Delete game", {}, PresentRole::Nav, games_nav.options_row == static_cast<int>(rows.size()));
    }
    std::vector<PresentItem> visible;
    const int last = games_nav.options_window + visible_rows(Screen::Details);
    for (int i = games_nav.options_window; i < static_cast<int>(rows.size()) && i < last; ++i)
        visible.push_back(rows[static_cast<size_t>(i)]);
    if (games_nav.options_row == static_cast<int>(rows.size()) - 1 && !scoped_pref_page() && rows.back().title == "Delete game")
        return present_value_list(visible, "Delete the ROM with its saves, artwork and options.");
    if (games_nav.system_scope)
        return present_value_list(visible, "Left and Right change a draft. Save keeps the system override. Inherit clears it.");
    if (games_nav.folder_scope)
        return present_value_list(visible, "Left and Right change a draft. Save keeps the folder override. Inherit clears it.");
    return present_value_list(visible, "Left and Right change a draft. Save keeps it. Inherit clears the ROM override.");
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

// Main thread only. The preference worker does not read the live selection.
bool preference_selection_current() {
    if (selection_held || library_scanning.load() || library_serial != applied_serial)
        return false;
    if (scan_state != nullptr && scan_state->done.load())
        return false;
    return true;
}

bool rom_file_ok(const GameRow& game) {
    struct stat st;
    if (lstat(game.path.c_str(), &st) != 0 || S_ISLNK(st.st_mode))
        return false;
    if (S_ISDIR(st.st_mode))
        return directory_game(game);
    return S_ISREG(st.st_mode);
}

bool pref_target_ok(const GameRow& game) {
    if (rom_file_ok(game))
        return true;
    struct stat st;
    // A system or folder preference names a directory, not a launchable ROM.
    return lstat(game.path.c_str(), &st) == 0 && S_ISDIR(st.st_mode) && !S_ISLNK(st.st_mode);
}

bool publication_live(const Publication& seen, const Publication& now) {
    if (now.kind == GenerationKind::Busy || now.sidecar != SidecarKind::Present)
        return false;
    return same_publication(seen, now);
}

bool durable_volume_matches(const GameRow& game, const Publication& now) {
    const std::string id = volume_id_from(now, game.library);
    return !id.empty() && id != "-" && id != "ambiguous" && id == game.volume_id;
}

bool publication_snapshot_ok(const GameRow& game, const Publication& seen, const Publication& now) {
    return publication_live(seen, now) && rom_file_ok(game) && durable_volume_matches(game, now);
}

bool launch_still_valid(const GameRow& game) {
    if (!preference_selection_current())
        return false;
    const Publication now = read_publication(registry_path(), generation_path());
    return publication_snapshot_ok(game, library_view.seen, now);
}

std::string prefs_live_path() {
#ifdef ZLYME_UI_HOST_TEST
    if (const char* env = std::getenv("ZLYME_UI_PREFS")) {
        if (env[0] != '\0')
            return env;
    }
#endif
    return "/storage/.config/zlyme-ui/prefs.tsv";
}

enum class PrefsPaint { Loading, Default, Saved, Unavailable, Saving, NotSaved, Unreadable, ReadOnly, Uncertain };

struct PrefsChoice {
    GameRow game;
    Publication seen;
    std::string emulator;
    std::string governor;
    bool touch_governor = false;
    std::uint64_t id = 0;
    std::string key() const { return game.volume_id + "\n" + game.relative; }
};

struct KeyState {
    std::string emulator;
    std::uint64_t id = 0;
    PrefsPaint paint = PrefsPaint::Saving;
};

constexpr std::size_t kPrefsQueueMax = 8;

std::mutex prefs_req_mu;
std::condition_variable prefs_cv;
bool prefs_stop = false;
std::deque<PrefsChoice> prefs_queue;
bool prefs_inflight = false;
PrefsChoice prefs_inflight_choice;
std::map<std::string, KeyState> prefs_keys;
struct SessionPick {
    std::string library;
    std::string relative;
    Publication seen;
    std::string emulator;
    bool active = false;
};
SessionPick prefs_session;
std::uint64_t prefs_generation = 0;
std::thread prefs_thread;
bool prefs_started = false;

std::string pref_key(const GameRow& game) { return game.volume_id + "\n" + game.relative; }

void remember_key(const std::string& key, const std::string& emulator, std::uint64_t id, PrefsPaint paint) {
    prefs_keys[key] = KeyState{emulator, id, paint};
    if (prefs_keys.size() <= 16)
        return;
    for (auto it = prefs_keys.begin(); it != prefs_keys.end() && prefs_keys.size() > 16;) {
        if (it->second.paint == PrefsPaint::Saving)
            ++it;
        else
            it = prefs_keys.erase(it);
    }
}

std::size_t prefs_accepted_locked() { return prefs_queue.size() + (prefs_inflight ? 1 : 0); }

#ifdef ZLYME_UI_HOST_TEST
bool prefs_stopping() {
    std::lock_guard<std::mutex> lock(prefs_req_mu);
    return prefs_stop;
}
#endif

void prefs_notify() {
    prefs_dirty.store(true);
    const std::uint32_t event_type = active_worker != nullptr ? active_worker->event_type() : 0;
    wake_shell(event_type);
}

void prefs_gate() {
#ifdef ZLYME_UI_HOST_TEST
    const char* path = std::getenv("ZLYME_UI_PREFS_GATE");
    if (path == nullptr || path[0] == '\0')
        return;
    static std::atomic<int> used{0};
    if (used.fetch_add(1) != 0)
        return;
    const char* held = std::getenv("ZLYME_UI_PREFS_HELD");
    if (held != nullptr && held[0] != '\0') {
        const int mark = open(held, O_CREAT | O_WRONLY | O_TRUNC | O_CLOEXEC, 0644);
        if (mark >= 0)
            close(mark);
    }
    const int fd = open(path, O_RDWR | O_CLOEXEC);
    if (fd < 0)
        return;
    while (!prefs_stopping()) {
        pollfd slot{};
        slot.fd = fd;
        slot.events = POLLIN;
        const int got = poll(&slot, 1, 50);
        if (got > 0) {
            char byte = 0;
            if (read(fd, &byte, 1) > 0)
                break;
        }
    }
    close(fd);
#else
    return;
#endif
}

void prefs_host_wait(const char* stage) {
#ifdef ZLYME_UI_HOST_TEST
    const char* root = std::getenv("ZLYME_UI_PREFS_SYNC");
    if (root == nullptr || root[0] == '\0' || stage == nullptr || stage[0] == '\0')
        return;
    const std::string at = std::string(root) + "/at";
    const std::string tmp = at + ".tmp";
    const int fd = open(tmp.c_str(), O_CREAT | O_WRONLY | O_TRUNC | O_CLOEXEC, 0644);
    if (fd >= 0) {
        const std::string body = std::string(stage) + "\n";
        const ssize_t wrote = write(fd, body.data(), body.size());
        close(fd);
        if (wrote == static_cast<ssize_t>(body.size()))
            rename(tmp.c_str(), at.c_str());
        else
            unlink(tmp.c_str());
    }
    const std::string go = std::string(root) + "/go-" + stage;
    while (!prefs_stopping()) {
        if (access(go.c_str(), F_OK) == 0) {
            unlink(go.c_str());
            unlink(at.c_str());
            return;
        }
        const timespec delay{0, 20000000};
        nanosleep(&delay, nullptr);
    }
#else
    (void)stage;
#endif
}

bool publication_matches(const GameRow& game, const Publication& seen) {
    const Publication now = read_publication(registry_path(), generation_path());
    return publication_live(seen, now) && pref_target_ok(game) && durable_volume_matches(game, now);
}

void prefs_worker() {
    if (!prefs_loaded) {
        const PrefsFile loaded = load_prefs(prefs_live_path());
        std::lock_guard<std::mutex> lock(prefs_mu);
        if (!prefs_loaded) {
            prefs_cache = loaded;
            prefs_loaded = true;
        }
        prefs_notify();
    }
#ifdef ZLYME_UI_HOST_TEST
    {
        const char* path = std::getenv("ZLYME_UI_RECENTS_GATE");
        const char* held = std::getenv("ZLYME_UI_RECENTS_HELD");
        if (path != nullptr && path[0] != '\0') {
            if (held != nullptr && held[0] != '\0') {
                const int mark = open(held, O_CREAT | O_WRONLY | O_TRUNC | O_CLOEXEC, 0644);
                if (mark >= 0)
                    close(mark);
            }
            const int gate = open(path, O_RDWR | O_CLOEXEC);
            if (gate >= 0) {
                while (!prefs_stopping()) {
                    pollfd slot{};
                    slot.fd = gate;
                    slot.events = POLLIN;
                    if (poll(&slot, 1, 50) > 0) {
                        char byte = 0;
                        if (read(gate, &byte, 1) > 0)
                            break;
                    }
                }
                close(gate);
            }
        }
    }
#endif
    load_recents_cache();
    prefs_notify();
    while (true) {
        PrefsChoice request;
        {
            std::unique_lock<std::mutex> lock(prefs_req_mu);
            prefs_cv.wait(lock, [] { return prefs_stop || !prefs_queue.empty(); });
            if (prefs_queue.empty())
                break;
            request = prefs_queue.front();
            prefs_queue.pop_front();
            prefs_inflight = true;
            prefs_inflight_choice = request;
        }
        prefs_host_wait("captured");
        prefs_gate();
        auto fresh = [&] { return publication_matches(request.game, request.seen); };
        PublishResult published = PublishResult::Rejected;
        std::string error;
        PrefsFile written;
        if (fresh() && preference_key_ok(request.game.volume_id, request.game.relative)) {
            int prefs_lock = -1;
            if (!lock_prefs_table(prefs_live_path(), &prefs_lock)) {
                published = PublishResult::IoError;
            } else {
                const PrefsFile live = load_prefs(prefs_live_path());
                if (!fresh()) {
                    published = PublishResult::Rejected;
                } else if (live.status == PrefsStatus::Ready || live.status == PrefsStatus::Absent) {
                    prefs_host_wait("prepared");
                    if (!fresh()) {
                        published = PublishResult::Rejected;
                    } else {
                        std::vector<PrefsRow> rows = live.rows;
                        bool found = false;
                        for (PrefsRow& row : rows) {
                            if (row.volume == request.game.volume_id && row.relative == request.game.relative) {
                                row.emulator = request.emulator;
                                if (request.touch_governor) {
                                    row.extra.erase(std::remove_if(row.extra.begin(), row.extra.end(),
                                                                   [](const std::string& field) {
                                                                       return field.compare(0, 9, "governor=") == 0;
                                                                   }),
                                                    row.extra.end());
                                    if (governor_ok(request.governor))
                                        row.extra.push_back("governor=" + request.governor);
                                }
                                found = true;
                            }
                        }
                        if (!found) {
                            PrefsRow added{request.game.volume_id, request.game.relative, request.emulator, {}};
                            if (request.touch_governor && governor_ok(request.governor))
                                added.extra.push_back("governor=" + request.governor);
                            rows.push_back(std::move(added));
                        }
                        published = publish_prefs(prefs_live_path(), rows, &error);
                        if (published == PublishResult::Published || published == PublishResult::Uncertain)
                            written = load_prefs(prefs_live_path());
                    }
                } else {
                    published = live.status == PrefsStatus::Unreadable ? PublishResult::IoError
                                                                      : PublishResult::Rejected;
                }
                unlock_prefs_table(prefs_lock);
            }
        }
        prefs_host_wait("published");
        {
            std::lock_guard<std::mutex> lock(prefs_mu);
            if ((published == PublishResult::Published || published == PublishResult::Uncertain) &&
                written.status == PrefsStatus::Ready)
                prefs_cache = written;
            std::lock_guard<std::mutex> req(prefs_req_mu);
            prefs_inflight = false;
            bool newer = false;
            for (const PrefsChoice& waiting : prefs_queue) {
                if (waiting.key() == request.key() && waiting.id > request.id)
                    newer = true;
            }
            const auto key_state = prefs_keys.find(request.key());
            if (key_state != prefs_keys.end() && key_state->second.id > request.id)
                newer = true;
            if (!newer) {
                PrefsPaint paint = PrefsPaint::NotSaved;
                if (published == PublishResult::Published)
                    paint = PrefsPaint::Saved;
                else if (published == PublishResult::Uncertain)
                    paint = PrefsPaint::Uncertain;
                remember_key(request.key(), request.emulator, request.id, paint);
            }
        }
        prefs_notify();
    }
}

void start_prefs() {
    if (prefs_started)
        return;
    prefs_started = true;
    struct stat st;
    if (lstat(prefs_live_path().c_str(), &st) != 0 && errno == ENOENT) {
        std::lock_guard<std::mutex> lock(prefs_mu);
        prefs_loaded = true;
        prefs_cache = PrefsFile{};
    }
    prefs_thread = std::thread(prefs_worker);
}

void stop_prefs() {
    if (!prefs_started)
        return;
    {
        std::lock_guard<std::mutex> lock(prefs_req_mu);
        prefs_stop = true;
    }
    prefs_cv.notify_all();
    if (prefs_thread.joinable())
        prefs_thread.join();
    prefs_started = false;
}

void note_prefs_choice(const GameRow& game, const Publication& seen, const std::string& emulator, bool available,
                       const std::string& governor, bool touch_governor) {
    start_prefs();
    const Publication now = read_publication(registry_path(), generation_path());
    const bool named = preference_key_ok(game.volume_id, game.relative);
    if (!named) {
        if (!publication_live(seen, now) || !pref_target_ok(game))
            return;
        std::lock_guard<std::mutex> lock(prefs_mu);
        prefs_session.active = true;
        prefs_session.library = game.library;
        prefs_session.relative = game.relative;
        prefs_session.seen = seen;
        prefs_session.emulator = emulator;
        return;
    }
    const std::string key = pref_key(game);
    auto reject = [&] {
        std::lock_guard<std::mutex> lock(prefs_mu);
        std::lock_guard<std::mutex> req(prefs_req_mu);
        prefs_generation += 1;
        remember_key(key, emulator, prefs_generation, PrefsPaint::NotSaved);
    };
    if (!available || !publication_live(seen, now) || !pref_target_ok(game) || !durable_volume_matches(game, now)) {
        reject();
        return;
    }
    {
        std::lock_guard<std::mutex> lock(prefs_mu);
        if (prefs_loaded && (prefs_cache.status == PrefsStatus::Invalid || prefs_cache.status == PrefsStatus::Newer ||
                             prefs_cache.status == PrefsStatus::Unreadable)) {
            std::lock_guard<std::mutex> req(prefs_req_mu);
            prefs_generation += 1;
            remember_key(key, emulator, prefs_generation, PrefsPaint::NotSaved);
            return;
        }
        bool pending = false;
        {
            std::lock_guard<std::mutex> req(prefs_req_mu);
            for (const PrefsChoice& waiting : prefs_queue) {
                if (waiting.key() == key)
                    pending = true;
            }
            if (prefs_inflight && prefs_inflight_choice.key() == key)
                pending = true;
        }
        if (!pending) {
            if (const PrefsRow* row = find_pref(prefs_cache, game.volume_id, game.relative)) {
                const bool same_governor = !touch_governor || pref_governor(*row) == governor;
                if (row->emulator == emulator && same_governor) {
                    remember_key(key, emulator, 0, PrefsPaint::Saved);
                    return;
                }
            }
        }
        {
            std::lock_guard<std::mutex> req(prefs_req_mu);
            prefs_generation += 1;
            const std::uint64_t id = prefs_generation;
            PrefsChoice choice;
            choice.game = game;
            choice.seen = seen;
            choice.emulator = emulator;
            choice.governor = governor;
            choice.touch_governor = touch_governor;
            choice.id = id;
            for (PrefsChoice& waiting : prefs_queue) {
                if (waiting.key() == key) {
                    waiting = choice;
                    remember_key(key, emulator, id, PrefsPaint::Saving);
                    prefs_cv.notify_all();
                    return;
                }
            }
            if (prefs_accepted_locked() >= kPrefsQueueMax) {
                remember_key(key, emulator, id, PrefsPaint::NotSaved);
                return;
            }
            prefs_queue.push_back(choice);
            remember_key(key, emulator, id, PrefsPaint::Saving);
        }
    }
    prefs_cv.notify_all();
}

std::string paint_suffix(const KeyState& state, PrefsStatus status) {
    if (status == PrefsStatus::Newer && state.paint != PrefsPaint::Saving && state.paint != PrefsPaint::NotSaved)
        return "read only";
    if (state.paint == PrefsPaint::Saving)
        return "saving";
    if (state.paint == PrefsPaint::NotSaved)
        return "not saved";
    if (state.paint == PrefsPaint::Uncertain)
        return "uncertain";
    if (state.paint == PrefsPaint::Saved)
        return "saved";
    return "not saved";
}

PrefView preference_view(const GameRow& game, const Publication& current, const std::vector<std::string>& choices,
                         bool use_draft) {
    PrefView view;
    {
        std::lock_guard<std::mutex> lock(prefs_mu);
        view.loaded = prefs_loaded;
        if (!prefs_loaded) {
            view.suffix = "loading";
            return view;
        }
        const bool broken = prefs_cache.status == PrefsStatus::Invalid || prefs_cache.status == PrefsStatus::Unreadable;
        const bool named = preference_key_ok(game.volume_id, game.relative);
        const bool session = prefs_session.active && prefs_session.library == game.library &&
                             prefs_session.relative == game.relative && same_publication(prefs_session.seen, current);
        if (use_draft && model.screen == Screen::Details && games_nav.draft_dirty &&
            !games_nav.draft_emulator.empty()) {
            view.selected = games_nav.draft_emulator;
            view.explicit_choice = true;
            view.suffix = "not saved";
        } else if (named) {
            view.disk = resolve_emulator(prefs_cache, game.volume_id, game.relative, parent_relative(game.relative));
            const auto found = prefs_keys.find(pref_key(game));
            if (found != prefs_keys.end() && !found->second.emulator.empty() &&
                found->second.emulator != "inherit") {
                view.selected = found->second.emulator;
                view.explicit_choice = true;
                view.suffix = paint_suffix(found->second, prefs_cache.status);
            } else if (!view.disk.empty()) {
                view.selected = view.disk;
                const PrefsRow* own = find_pref(prefs_cache, game.volume_id, game.relative);
                view.explicit_choice = own != nullptr && own->emulator != "inherit" && !own->emulator.empty();
                view.suffix = view.explicit_choice
                                  ? (prefs_cache.status == PrefsStatus::Newer ? "read only" : "saved")
                                  : "inherited";
            } else {
                view.suffix = "default";
            }
        } else if (session) {
            view.selected = prefs_session.emulator;
            view.explicit_choice = true;
            view.suffix = "not saved";
        } else {
            view.suffix = "default";
        }
        if (broken)
            view.suffix = "unreadable";
        if (view.selected.empty() && !choices.empty() && !view.explicit_choice)
            view.selected = choices.front();
    }
    const std::string identity = game.library + "\n" + game.relative + "\n" + game.volume_id;
    if (view.explicit_choice && !view.selected.empty() && view.suffix != "unreadable" && view.suffix != "loading" &&
        view.suffix != "saving" && view.suffix != "uncertain" &&
        backend_state(game.tag, view.selected, identity, library_serial, false, view.selected) != BackendState::Ready)
        view.suffix = "unavailable";
    return view;
}

bool open_collection_entry() {
    std::string library;
    std::string relative;
    bool blocked = false;
    {
        std::lock_guard<std::mutex> lock(library_mu);
        std::string wanted;
        std::string owner;
        if (library_serial != applied_serial)
            blocked = true;
        if (!collection_identity(model.collection_index, &owner, &wanted))
            blocked = true;
        int which = model.row;
        if (!selected_entry_key.empty()) {
            const int found = find_collection_entry(library_view, owner, wanted, selected_entry_key,
                                                    selected_entry_seen, selected_collection_volume, false);
            if (found < 0 || (which >= 0 && found != which))
                blocked = true;
            else if (which < 0)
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
        selected_disc = -1;
        model.screen = Screen::Details;
        return true;
    }
    return false;
}

bool open_recent_entry() {
    RecentRow recent;
    {
        const RecentsFile file = recents_snapshot();
        if (model.row < 0 || static_cast<std::size_t>(model.row) >= file.rows.size())
            return false;
        recent = file.rows[static_cast<std::size_t>(model.row)];
    }
    std::lock_guard<std::mutex> lock(library_mu);
    if (library_serial != applied_serial)
        return false;
    const GameRow* game = catalog_game(recent.volume, recent.relative);
    if (game == nullptr)
        return false;
    const int system = find_system(library_view, game->tag);
    const int row = find_game_row(library_view, game->tag, game->library, game->relative, game->volume_id, true);
    if (system < 0 || row < 0)
        return false;
    {
        const std::string tag = game->tag;
        model.recents_row = model.row;
        model.system_index = system;
        model.row = row;
        selected_tag = tag;
        selected_library = game->library;
        selected_relative = game->relative;
        selected_volume = game->volume_id;
        model.back_screen = Screen::Recents;
        selected_disc = -1;
        model.screen = Screen::Details;
        return true;
    }
}

void stop_quick() {
    quick_cancel.store(true);
    quick_press_pending.store(false);
    if (quick_thread.joinable())
        quick_thread.join();
    if (quick_read_thread.joinable())
        quick_read_thread.join();
    // Process exit waits for an accepted radio transition. Closing Quick
    // Menu does not reach this path, and the helper is not cancelled here.
    if (radio_thread.joinable())
        radio_thread.join();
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

void store_quick(int row, const std::string& text, std::uint32_t event_type, const std::string* saved = nullptr,
                 const std::string* effective = nullptr) {
    {
        std::lock_guard<std::mutex> lock(quick_mu);
        if (row >= 0 && row < 7) {
            quick_lines[row] = text;
            if (saved != nullptr)
                quick_saved[row] = *saved;
            if (effective != nullptr)
                quick_effective[row] = *effective;
        }
    }
    quick_running.store(false);
    quick_dirty.store(true);
    wake_shell(event_type);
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

std::string radio_effective(bool wifi, const CommandResult& status) {
    if (!command_ok(status))
        return "unknown";
    switch (parse_link_line(status.output, wifi ? "wifi" : "bluetooth")) {
    case LinkState::Connected:
        return "connected";
    case LinkState::Disconnected:
        return "disconnected";
    case LinkState::Off:
        return "off";
    case LinkState::Unavailable:
        return "unavailable";
    case LinkState::Unknown:
        return "unknown";
    }
    return "unknown";
}

int hud_adjust_row = -1;

void show_hud(const std::string& kind, const std::string& value, int percent) {
    hud_kind = kind;
    hud_value = value;
    hud_percent = percent;
    hud_until = static_cast<std::uint64_t>(SDL_GetTicks()) + 1400;
    dirty = true;
}

void paint_hud(Rml::ElementDocument* document) {
    if (document == nullptr)
        return;
    Rml::Element* hud = document->GetElementById("hud");
    if (hud == nullptr)
        return;
    const bool on = !hud_kind.empty() && hud_until != 0;
    hud->SetClass("hidden", !on);
    if (!on)
        return;
    if (Rml::Element* icon = document->GetElementById("hud-icon"))
        icon->SetAttribute("src", hud_kind == "Brightness" ? "q-bright.png" : "q-volume.png");
    if (Rml::Element* title = document->GetElementById("hud-title"))
        title->SetInnerRML(rml_text(hud_kind));
    if (Rml::Element* value = document->GetElementById("hud-value"))
        value->SetInnerRML(rml_text(hud_value));
    if (Rml::Element* fill = document->GetElementById("hud-fill")) {
        const int width = hud_percent < 0 ? 0 : hud_percent;
        fill->SetProperty("width", std::to_string(width) + "%");
    }
}

void start_quick(int row, int direction) {
    if (quick_running.load() || row < 0 || row > 6)
        return;
    if ((row == 2 || row == 3) && radio_running.load())
        return;
    if (row <= 1 && direction == 0)
        return;
    if (row >= 2 && direction < 0)
        return;
    if (quick_reading.load()) {
        quick_press_row.store(row);
        quick_press_direction.store(direction);
        quick_press_pending.store(true);
#ifdef ZLYME_UI_HOST_TEST
        quick_deferred.fetch_add(1);
#endif
        quick_expect.store(true);
        return;
    }
    if (row <= 1)
        hud_adjust_row = row;
    if (quick_read_thread.joinable())
        quick_read_thread.join();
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
        std::string saved_line;
        std::string effective_line;
        const std::string* saved_ptr = nullptr;
        const std::string* effective_ptr = nullptr;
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
            if (!set.started && !got.started) {
                text = "unavailable";
                saved_line = "unavailable";
                effective_line = "unread";
                saved_ptr = &saved_line;
                effective_ptr = &effective_line;
            } else if (!command_ok(set))
                text = read ? std::string("command failed; readback ") + std::to_string(number)
                            : "command failed";
            else if (!read)
                text = "readback failed";
            else
                text = std::string(name) + " " + std::to_string(number) + " readback";
            if (set.started || got.started) {
                if (row == 0) {
                    const VolumeReadback lines = volume_readback(got);
                    saved_line = lines.saved;
                    effective_line = lines.effective;
                } else {
                    saved_line = read ? "saved " + std::to_string(number) : "readback failed";
                    effective_line = "panel unread";
                }
                saved_ptr = &saved_line;
                effective_ptr = &effective_line;
            }
        } else if (row == 2 || row == 3) {
            const bool wifi = row == 2;
            const std::string ctl = status_tool("zlyme-ctl");
            const std::string name = wifi ? "wifi" : "bluetooth";
            const CommandResult saved = run_tool(ctl, "get", name, 32, 1500);
            bool enabled = false;
            if (!command_ok(saved) || !flag_known(command_text(saved), &enabled)) {
                const std::string failed = "readback failed";
                store_quick(row, failed, event_type, &failed, &failed);
                return;
            }
            const bool turn_on = !enabled;
            const std::string apply = status_tool(wifi ? "zlyme-wifi" : "zlyme-bluetooth");
            const std::string verb = turn_on ? "enable" : "disable";
            bool command_failed = false;
            // The helper owns the saved flag. The wait stays off the
            // render thread and keeps the row pending until the bounded
            // worker finishes. Closing Quick Menu does not cancel it.
            // Init-script diagnostics can exceed 64 bytes; truncation is
            // not a successful command. A hung helper still has a 30 s
            // safety bound. That bound is not descendant containment.
            const int safety_ms = 30000;
            const int capture = 2048;
            if (radio_thread.joinable() && !radio_running.load())
                radio_thread.join();
            radio_running.store(true);
            radio_thread = std::thread([apply, verb, safety_ms, capture] {
                const char* args[] = {apply.c_str(), verb.c_str(), nullptr};
                const CommandResult ran = run_bounded(args, safety_ms, capture, nullptr);
                {
                    std::lock_guard<std::mutex> lock(radio_mu);
                    radio_result = ran;
                }
                radio_running.store(false);
            });
            while (radio_running.load())
                SDL_Delay(10);
            if (radio_thread.joinable())
                radio_thread.join();
            CommandResult ran;
            {
                std::lock_guard<std::mutex> lock(radio_mu);
                ran = radio_result;
            }
            command_failed = !command_ok(ran);
            const CommandResult again = run_tool(ctl, "get", name, 32, 1500);
            const std::string now = command_ok(again) ? command_text(again) : std::string();
            bool again_enabled = false;
            const bool again_ok = command_ok(again) && flag_known(now, &again_enabled);
            const char* saved_text = again_ok ? (again_enabled ? "saved on" : "saved off") : "readback failed";
            const CommandResult live = run_tool(apply, wifi ? "link" : "status", "", 64, 1500);
            std::string live_state = radio_effective(wifi, live);
            text = std::string(saved_text) + (command_failed ? "; command failed; " : "; ") + live_state;
            saved_line = saved_text;
            effective_line = live_state;
            saved_ptr = &saved_line;
            effective_ptr = &effective_line;
        } else {
            const char* names[] = {"ssh", "samba", "syncthing"};
            const char* name = names[row - 4];
            const std::string ctl = status_tool("zlyme-ctl");
            const CommandResult saved = run_tool(ctl, "get", name, 32, 1500);
            bool enabled = false;
            if (!command_ok(saved) || !flag_known(command_text(saved), &enabled)) {
                const std::string failed = "readback failed";
                store_quick(row, failed, event_type, &failed, &failed);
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
            saved_line = saved_text;
            effective_line = "service unread";
            saved_ptr = &saved_line;
            effective_ptr = &effective_line;
        }
        store_quick(row, text, event_type, saved_ptr, effective_ptr);
    });
}

void dispatch_quick_press() {
    // A press accepted during the opening read keeps the row and direction
    // captured then. Leaving the page does not turn it into a later control,
    // and it is not dropped. stop_quick() is process exit, not page exit.
    if (!quick_press_pending.load() || quick_reading.load() || quick_running.load())
        return;
    const int row = quick_press_row.load();
    const int direction = quick_press_direction.load();
    quick_press_pending.store(false);
    start_quick(row, direction);
}

void start_quick_read() {
    if (quick_running.load() || quick_reading.load())
        return;
    if (quick_read_thread.joinable())
        quick_read_thread.join();
    quick_reading.store(true);
    quick_expect.store(true);
    const std::uint32_t event_type = active_worker != nullptr ? active_worker->event_type() : 0;
    quick_read_thread = std::thread([event_type] {
        auto finish = [&] {
            quick_reading.store(false);
            quick_dirty.store(true);
            wake_shell(event_type);
        };
        if (quick_cancel.load()) {
            finish();
            return;
        }
        std::string saved[7];
        std::string effective[7];
        bool filled[7] = {};
        auto put = [&](int row, const std::string& saved_text, const std::string& effective_text) {
            saved[row] = saved_text;
            effective[row] = effective_text;
            filled[row] = true;
        };
        auto yield = [] { return quick_press_pending.load() || quick_cancel.load(); };
        if (!yield()) {
            const CommandResult volume = run_tool(status_tool("zlyme-audio"), "getSystemVolume", "", 32, 1500);
            const VolumeReadback lines = volume_readback(volume);
            put(0, lines.saved, lines.effective);
        }
        if (!yield()) {
            const CommandResult bright = run_tool(status_tool("zlyme-brightness"), "get", "", 32, 1500);
            int number = -1;
            if (parse_tool_number(bright, 10, &number))
                put(1, "saved " + std::to_string(number), "panel unread");
            else
                put(1, "readback failed", "panel unread");
        }
        const std::string ctl = status_tool("zlyme-ctl");
        auto flag = [&](const std::string& name, std::string* text) {
            const CommandResult got = run_tool(ctl, "get", name, 32, 1500);
            bool enabled = false;
            if (!command_ok(got) || !flag_known(command_text(got), &enabled)) {
                *text = "readback failed";
                return;
            }
            *text = std::string("saved ") + (enabled ? "on" : "off");
        };
        std::string wifi_saved = "unread";
        std::string bt_saved = "unread";
        if (!yield())
            flag("wifi", &wifi_saved);
        std::string wifi_effective = "unknown";
        if (!yield())
            wifi_effective = radio_effective(true, run_tool(status_tool("zlyme-wifi"), "link", "", 64, 1500));
        if (wifi_saved != "unread")
            put(2, wifi_saved, wifi_effective);
        if (!yield())
            flag("bluetooth", &bt_saved);
        std::string bt_effective = "unknown";
        if (!yield())
            bt_effective = radio_effective(false, run_tool(status_tool("zlyme-bluetooth"), "status", "", 64, 1500));
        if (bt_saved != "unread")
            put(3, bt_saved, bt_effective);
        const char* names[] = {"ssh", "samba", "syncthing"};
        for (int i = 0; i < 3; ++i) {
            if (yield())
                break;
            std::string text;
            flag(names[i], &text);
            put(4 + i, text, "service unread");
        }
        {
            std::lock_guard<std::mutex> lock(quick_mu);
            for (int i = 0; i < 7; ++i) {
                if (!filled[i])
                    continue;
                quick_saved[i] = saved[i];
                quick_effective[i] = effective[i];
                // A fresh read replaces an older command result. A row the
                // read skipped, because a press was waiting, keeps its line.
                quick_lines[i] = "current";
            }
        }
        finish();
    });
}

std::string cores_dir() {
    const char* names[] = {"ZLYME_RA_SYSTEM_CORES", "ZLYME_UI_CORES", "ZLYME_CORES_PATH", "CORES_PATH"};
    for (const char* name : names) {
        if (const char* env = std::getenv(name)) {
            if (env[0] != '\0')
                return env;
        }
    }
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
    // ra-run.sh aliases this pair only.
    if (id == "mupen64plus_next")
        return present(dir + "/mupen64plus-next_libretro.so");
    if (id == "mupen64plus-next")
        return present(dir + "/mupen64plus_next_libretro.so");
    return false;
}

std::string user_cores_dir() {
    if (const char* user = std::getenv("ZLYME_RA_USER_CORES")) {
        if (user[0] != '\0')
            return user;
    }
    const char* xdg = std::getenv("XDG_CONFIG_HOME");
    const std::string root = (xdg != nullptr && xdg[0] != '\0') ? xdg : "/storage/.config";
    return root + "/retroarch/cores";
}

struct PicoProbe {
    std::mutex mu;
    std::thread thread;
    std::atomic<bool> running{false};
    ProbeSlot display;
    ProbeSlot launch;
    bool inflight_launch = false;
    std::uint64_t launch_epoch = 0;
    std::uint64_t inflight_epoch = 0;
    std::string inflight_key;
    std::uint64_t inflight_serial = 0;
    std::string inflight_backend;
    bool relaunch = false;
    std::string relaunch_key;
    std::uint64_t relaunch_serial = 0;
    std::string relaunch_backend;
    std::uint64_t relaunch_epoch = 0;
};

PicoProbe pico_probe;
std::atomic<bool> pico_dirty{false};
std::atomic<bool> pico_expect{false};

void abandon_launch() {
    std::lock_guard<std::mutex> lock(pico_probe.mu);
    pico_probe.launch_epoch += 1;
    pico_probe.launch.have = false;
    pico_probe.launch.consumed = true;
    pico_probe.relaunch = false;
}

void pico_spawn(const std::string& key, std::uint64_t serial) {
    if (pico_probe.thread.joinable())
        pico_probe.thread.join();
    const std::uint32_t event_type = active_worker != nullptr ? active_worker->event_type() : 0;
    const std::uint64_t epoch = pico_probe.launch_epoch;
    pico_expect.store(true);
    pico_probe.thread = std::thread([key, serial, event_type, epoch] {
        const char* args[] = {"/bin/sh", "-c", pico_probe_shell(), nullptr};
        const CommandResult result = run_bounded(args, 1500, 256, nullptr);
        const PicoAnswer answer = classify_pico(result);
        {
            std::lock_guard<std::mutex> lock(pico_probe.mu);
            pico_probe.display.have = true;
            pico_probe.display.answer = answer;
            pico_probe.display.key = key;
            pico_probe.display.serial = serial;
            if (pico_probe.inflight_launch && epoch == pico_probe.launch_epoch) {
                pico_probe.launch.have = true;
                pico_probe.launch.consumed = false;
                pico_probe.launch.answer = answer;
                pico_probe.launch.key = pico_probe.inflight_key;
                pico_probe.launch.serial = pico_probe.inflight_serial;
                pico_probe.launch.backend = pico_probe.inflight_backend;
            }
            pico_probe.running.store(false);
        }
        if (!wake_live.load()) {
            pico_dirty.store(true);
            pico_expect.store(true);
            return;
        }
        std::lock_guard<std::mutex> wake(sdl_wake_mu);
        if (!wake_live.load()) {
            pico_dirty.store(true);
            pico_expect.store(true);
            return;
        }
        signal_completion(event_type, &pico_expect, &pico_dirty);
    });
}

void arm_relaunch(const std::string& key, std::uint64_t serial, const std::string& backend) {
    pico_probe.relaunch = true;
    pico_probe.relaunch_key = key;
    pico_probe.relaunch_serial = serial;
    pico_probe.relaunch_backend = backend;
    pico_probe.relaunch_epoch = pico_probe.launch_epoch;
    pico_expect.store(true);
}

PicoAnswer pico_answer(const std::string& key, std::uint64_t serial, bool fresh, const std::string& backend) {
    ProbeStart start = ProbeStart::None;
    PicoAnswer answer = PicoAnswer::Unchecked;
    bool defer = false;
    {
        std::lock_guard<std::mutex> lock(pico_probe.mu);
        const bool running = pico_probe.running.load();
        // An abandoned check still occupies the thread. Joining it here would
        // stall the frame until that process exits. Treat it as idle for the
        // decision, and start the replacement after it has returned.
        const bool abandoned = fresh && running && pico_probe.inflight_epoch != pico_probe.launch_epoch;
        const ProbeDecision decision =
            decide_probe(pico_probe.display, pico_probe.launch, abandoned ? false : running, pico_probe.inflight_launch,
                         pico_probe.inflight_key, pico_probe.inflight_serial, pico_probe.inflight_backend, fresh, key,
                         serial, backend);
        if (decision.consume_launch)
            pico_probe.launch.consumed = true;
        if (decision.promote) {
            pico_probe.inflight_launch = true;
            pico_probe.inflight_backend = backend;
            pico_probe.inflight_epoch = pico_probe.launch_epoch;
        }
        answer = decision.answer;
        start = decision.start;
        if (start != ProbeStart::None && running) {
            arm_relaunch(key, serial, backend);
#ifdef ZLYME_UI_HOST_TEST
            host_overlap.fetch_add(1);
#endif
            start = ProbeStart::None;
            defer = true;
        } else if (start != ProbeStart::None) {
            pico_probe.relaunch = false;
            pico_probe.running.store(true);
            pico_probe.inflight_launch = start == ProbeStart::Launch;
            pico_probe.inflight_epoch = pico_probe.launch_epoch;
            pico_probe.inflight_key = key;
            pico_probe.inflight_serial = serial;
            pico_probe.inflight_backend = backend;
        }
    }
    if (defer)
        return answer;
    if (start != ProbeStart::None)
        pico_spawn(key, serial);
    return answer;
}

void start_deferred_pico() {
    std::string key;
    std::string backend;
    std::uint64_t serial = 0;
    {
        std::lock_guard<std::mutex> lock(pico_probe.mu);
        if (!pico_probe.relaunch)
            return;
        if (pico_probe.relaunch_epoch != pico_probe.launch_epoch) {
            pico_probe.relaunch = false;
            return;
        }
        if (pico_probe.running.load())
            return;
        key = pico_probe.relaunch_key;
        serial = pico_probe.relaunch_serial;
        backend = pico_probe.relaunch_backend;
        pico_probe.relaunch = false;
    }
    pico_answer(key, serial, true, backend);
}

void stop_pico() {
    std::thread done;
    {
        std::lock_guard<std::mutex> lock(pico_probe.mu);
        done = std::move(pico_probe.thread);
    }
    if (done.joinable())
        done.join();
}

bool pak_invokes_ra_run(const std::string& path) {
    std::ifstream in(path);
    if (!in)
        return false;
    std::string line;
    while (std::getline(in, line)) {
        std::size_t i = 0;
        while (i < line.size() && (line[i] == ' ' || line[i] == '\t'))
            i += 1;
        if (i >= line.size() || line[i] == '#')
            continue;
        std::string word;
        for (; i <= line.size(); ++i) {
            const bool boundary = i == line.size() || line[i] == ' ' || line[i] == '\t';
            if (!boundary) {
                word.push_back(line[i]);
                continue;
            }
            if (word == "ra-run")
                return true;
            word.clear();
        }
    }
    return false;
}

bool standalone_pak(const std::string& tag) {
    const std::string pak = pak_root() + "/" + tag + ".pak/launch.sh";
    struct stat st;
    if (lstat(pak.c_str(), &st) != 0 || !S_ISREG(st.st_mode) || S_ISLNK(st.st_mode))
        return false;
    return !pak_invokes_ra_run(pak);
}

BackendState backend_state(const std::string& tag, const std::string& id, const std::string& identity,
                           std::uint64_t serial, bool fresh, const std::string& backend) {
    if (id == "native") {
        const PicoAnswer answer = pico_answer(identity, serial, fresh, backend);
        if (answer == PicoAnswer::Present)
            return BackendState::Ready;
        if (answer == PicoAnswer::Absent)
            return BackendState::Missing;
        if (answer == PicoAnswer::Failed)
            return BackendState::Failed;
        return BackendState::Unchecked;
    }
    if (so_present(user_cores_dir(), id) || so_present(cores_dir(), id))
        return BackendState::Ready;
    if (standalone_pak(tag))
        return BackendState::Ready;
    return BackendState::Missing;
}

std::vector<std::string> emulator_choices(const std::string& tag, bool fresh, bool* blocked,
                                          const std::string& identity, std::uint64_t serial, PicoAnswer* native_state,
                                          bool* native_seen, const std::string& launch_backend) {
    std::vector<std::string> choices;
    PicoAnswer native_answer = PicoAnswer::Unchecked;
    bool native_asked = false;
    auto state_of = [&](const std::string& id) {
        if (id != "native")
            return backend_state(tag, id, identity, serial, false, launch_backend);
        if (!native_asked) {
            native_answer = pico_answer(identity, serial, fresh, fresh ? launch_backend : std::string());
            native_asked = true;
            if (native_state != nullptr)
                *native_state = native_answer;
            if (native_seen != nullptr)
                *native_seen = true;
        }
        if (native_answer == PicoAnswer::Present)
            return BackendState::Ready;
        if (native_answer == PicoAnswer::Absent)
            return BackendState::Missing;
        if (native_answer == PicoAnswer::Failed)
            return BackendState::Failed;
        return BackendState::Unchecked;
    };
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
            auto consider = [&](const std::string& id) {
                const BackendState state = state_of(id);
                if (state == BackendState::Unchecked || state == BackendState::Failed) {
                    if (blocked != nullptr)
                        *blocked = true;
                    return;
                }
                if (state == BackendState::Ready)
                    choices.push_back(id);
            };
            for (char ch : rest) {
                if (ch == ' ' || ch == '\t') {
                    if (!word.empty()) {
                        consider(word);
                        word.clear();
                        if (first_only)
                            return;
                    }
                } else {
                    word.push_back(ch);
                }
            }
            if (!word.empty())
                consider(word);
            return;
        }
    };
    take(systems_dir() + "/emu-defaults.txt", true);
    if (blocked != nullptr && *blocked && choices.empty())
        return choices;
    const std::size_t defaults = choices.size();
    take(systems_dir() + "/emu-alts.txt", false);
    if (defaults == 1 && choices.size() > 1 && choices[0] == choices[1])
        choices.erase(choices.begin() + 1);
    return choices;
}

void cycle_emulator(int direction) {
    std::string chosen_id;
    bool accept = false;
    {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr || !preference_selection_current())
        return;
    const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
    std::vector<std::string> choices = emulator_choices(game->tag, false, nullptr, key, library_serial, nullptr);
    const PrefView pref = preference_view(*game, library_view.seen, choices);
    const std::string saved = pref.disk;
    const bool saved_listed = !saved.empty() &&
                              std::find(choices.begin(), choices.end(), saved) != choices.end();
    if (!saved.empty() && !saved_listed)
        choices.insert(choices.begin(), saved);
    if (choices.size() < 2)
        return;
    std::string current = !pref.selected.empty() ? pref.selected : choices[0];
    int index = 0;
    for (int i = 0; i < static_cast<int>(choices.size()); ++i) {
        if (choices[static_cast<size_t>(i)] == current)
            index = i;
    }
    index = (index + direction + static_cast<int>(choices.size())) % static_cast<int>(choices.size());
    chosen_id = choices[static_cast<size_t>(index)];
    accept = true;
    }
    if (accept) {
        games_nav.draft_active = true;
        games_nav.draft_dirty = true;
        games_nav.draft_emulator_dirty = true;
        games_nav.draft_emulator = chosen_id;
    }
}

void open_options_draft() {
    games_nav.draft_active = false;
    games_nav.draft_dirty = false;
    games_nav.draft_emulator_dirty = false;
    games_nav.draft_governor_dirty = false;
    games_nav.draft_emulator.clear();
    games_nav.draft_governor.clear();
    games_nav.options_window = 0;
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return;
    const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
    const std::vector<std::string> choices =
        emulator_choices(game->tag, false, nullptr, key, library_serial, nullptr);
    const PrefView view = preference_view(*game, library_view.seen, choices);
    games_nav.draft_emulator = view.selected;
    {
        std::lock_guard<std::mutex> prefs(prefs_mu);
        games_nav.draft_governor =
            resolve_governor(prefs_cache, game->volume_id, game->relative, parent_relative(game->relative));
    }
    games_nav.draft_active = true;
    games_nav.draft_dirty = false;
}

void cycle_governor(int direction) {
    static const char* choices[] = {"inherit", "auto", "play", "heavy", "smart", "idle"};
    std::string current = games_nav.draft_governor.empty() ? "inherit" : games_nav.draft_governor;
    int index = 0;
    for (int i = 0; i < 6; ++i) {
        if (current == choices[i])
            index = i;
    }
    index = (index + direction + 6) % 6;
    games_nav.draft_active = true;
    games_nav.draft_dirty = true;
    games_nav.draft_governor_dirty = true;
    games_nav.draft_governor = std::string(choices[index]) == "inherit" ? std::string() : choices[index];
}

void cycle_disc(int direction) {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return;
    const PlaylistView listed = current_playlist(*game);
    if (listed.discs.empty())
        return;
    const int count = static_cast<int>(listed.discs.size()) + 1;
    int index = selected_disc < 0 ? 0 : selected_disc + 1;
    index = (index + direction + count) % count;
    selected_disc = index == 0 ? -1 : index - 1;
}

int options_row_count() {
    if (games_nav.picking_library)
        return static_cast<int>(games_nav.library_choices.size());
    if (scoped_pref_page())
        return 4;
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return 7;
    const PlaylistView listed = current_playlist(*game);
    int count = listed.discs.empty() ? 7 : 8;
    if (!folder_pref_relative(*game).empty())
        count += 1;
    if (game_deletable(*game))
        count += 1;
    return count;
}

void options_adjust(int direction) {
    if (games_nav.options_row == 0)
        cycle_emulator(direction);
    else if (games_nav.options_row == 1)
        cycle_governor(direction);
    else if (!scoped_pref_page() && games_nav.options_row == 6)
        cycle_disc(direction);
}

void clear_options_draft() {
    games_nav.draft_active = false;
    games_nav.draft_dirty = false;
    games_nav.draft_emulator_dirty = false;
    games_nav.draft_governor_dirty = false;
    games_nav.draft_emulator.clear();
    games_nav.draft_governor.clear();
    selected_disc = -1;
    games_nav.system_scope = false;
    games_nav.folder_scope = false;
    games_nav.picking_library = false;
    games_nav.naming_collection = false;
    games_nav.system_game = GameRow{};
    games_nav.folder_game = GameRow{};
    games_nav.folder_rom = GameRow{};
    games_nav.library_choices.clear();
    games_nav.library_volumes.clear();
    games_nav.options_window = 0;
}

int options_selected_row() {
    return games_nav.options_row;
}

bool open_folder_options() {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return false;
    const std::string folder = folder_pref_relative(*game);
    if (folder.empty() || !durable_volume(game->volume_id))
        return false;
    games_nav.folder_scope = true;
    games_nav.folder_rom = *game;
    games_nav.folder_game = *game;
    games_nav.folder_game.relative = folder;
    games_nav.folder_game.name = folder;
    games_nav.folder_game.path = game->library + "/" + folder;
    games_nav.folder_game.bytes = 0;
    selected_relative = folder;
    games_nav.options_row = 0;
    games_nav.options_window = 0;
    return true;
}

bool confirm_library_pick() {
    if (!games_nav.picking_library)
        return false;
    if (games_nav.options_row < 0 ||
        games_nav.options_row >= static_cast<int>(games_nav.library_choices.size()))
        return false;
    const std::string library = games_nav.library_choices[static_cast<size_t>(games_nav.options_row)];
    const std::string volume = games_nav.library_volumes[static_cast<size_t>(games_nav.options_row)];
    const GameRow* first = nullptr;
    {
        std::lock_guard<std::mutex> lock(library_mu);
        if (model.system_index < 0 || model.system_index >= static_cast<int>(library_view.systems.size()))
            return false;
        const std::string tag = library_view.systems[static_cast<size_t>(model.system_index)].tag;
        for (const GameRow& game : library_view.games) {
            if (game.tag == tag && game.library == library && game.volume_id == volume) {
                first = &game;
                break;
            }
        }
        if (first == nullptr)
            return false;
        games_nav.picking_library = false;
        games_nav.system_scope = true;
        games_nav.system_game = *first;
        games_nav.system_game.relative = system_relative_of(first->relative);
        games_nav.system_game.name = library_view.systems[static_cast<size_t>(model.system_index)].title;
        games_nav.system_game.path = first->library + "/" + games_nav.system_game.relative;
        games_nav.system_game.bytes = 0;
        selected_tag = first->tag;
        selected_library = first->library;
        selected_relative = games_nav.system_game.relative;
        selected_volume = first->volume_id;
    }
    games_nav.options_row = 0;
    games_nav.options_window = 0;
    open_options_draft();
    return true;
}

bool confirm_options() {
    if (games_nav.picking_library) {
        // confirm_options() returning true asks the shell to quit, which is the
        // launch path. A library pick stays on Options for the chosen card.
        confirm_library_pick();
        return false;
    }
    if (!scoped_pref_page() && games_nav.options_row == 2) {
        games_action(Action::Aux);
        return false;
    }
    if (games_nav.options_row == (scoped_pref_page() ? 2 : 3)) {
        GameRow game;
        Publication seen;
        bool have = false;
        {
            std::lock_guard<std::mutex> lock(library_mu);
            if (const GameRow* selected = selected_game()) {
                game = *selected;
                seen = library_view.seen;
                have = true;
            }
        }
        if (have)
            note_prefs_choice(game, seen, "inherit", preference_selection_current(), {}, true);
        games_nav.draft_emulator.clear();
        games_nav.draft_governor.clear();
        games_nav.draft_dirty = false;
        games_nav.draft_emulator_dirty = false;
        games_nav.draft_governor_dirty = false;
        return false;
    }
    if (games_nav.options_row == (scoped_pref_page() ? 3 : 4)) {
        GameRow game;
        Publication seen;
        bool have = false;
        std::string emulator = games_nav.draft_emulator;
        const std::string governor = games_nav.draft_governor;
        const bool emulator_dirty = games_nav.draft_emulator_dirty;
        const bool governor_dirty = games_nav.draft_governor_dirty;
        {
            std::lock_guard<std::mutex> lock(library_mu);
            if (const GameRow* selected = selected_game()) {
                game = *selected;
                seen = library_view.seen;
                have = true;
            }
        }
        if (have && (emulator_dirty || governor_dirty)) {
            if (!emulator_dirty) {
                std::lock_guard<std::mutex> prefs(prefs_mu);
                const PrefsRow* own = find_pref(prefs_cache, game.volume_id, game.relative);
                emulator = (own && own->emulator != "inherit" && !own->emulator.empty()) ? own->emulator
                                                                                       : std::string("inherit");
            } else if (emulator.empty()) {
                emulator = "inherit";
            }
            note_prefs_choice(game, seen, emulator, preference_selection_current(), governor, governor_dirty);
        }
        games_nav.draft_dirty = false;
        games_nav.draft_emulator_dirty = false;
        games_nav.draft_governor_dirty = false;
        return false;
    }
    if (!scoped_pref_page() && games_nav.options_row == 5)
        return try_launch();
    if (!scoped_pref_page()) {
        int collection_row = 6;
        int folder_row = -1;
        int delete_row = -1;
        {
            std::lock_guard<std::mutex> lock(library_mu);
            if (const GameRow* game = selected_game()) {
                const PlaylistView listed = current_playlist(*game);
                collection_row = listed.discs.empty() ? 6 : 7;
                if (!folder_pref_relative(*game).empty())
                    folder_row = collection_row + 1;
                if (game_deletable(*game)) {
                    delete_row = (folder_row < 0 ? collection_row : folder_row) + 1;
                    games_nav.confirm_game = *game;
                }
            }
        }
        if (games_nav.options_row == collection_row) {
            games_nav.naming_collection = true;
            games_nav.keyboard.open("Collection name", std::string());
        } else if (folder_row >= 0 && games_nav.options_row == folder_row) {
            if (open_folder_options())
                open_options_draft();
        } else if (delete_row >= 0 && games_nav.options_row == delete_row) {
            const GameRow& game = games_nav.confirm_game;
            if (lstat(game.path.c_str(), &asked_file) == 0)
                ask(Asked::DeleteGame, "Delete " + display_game_name(game.name, game.relative) + "?",
                    "The ROM, its saves and states, its artwork and its emulator and governor choices are deleted. "
                    "Folder and system choices stay.", "Delete");
        }
    }
    return false;
}

void take_game_delete() {
    if (game_delete == nullptr || !game_delete->done.load())
        return;
    game_delete_thread.join();
    const bool ok = game_delete->ok;
    session_error_text = ok ? "Game deleted" :
                         game_delete->other_card ? "Another card is in the slot. Nothing was deleted." :
                         "The game was not fully deleted. The ROM is still on the card, but a save, picture or "
                         "setting may be gone.";
    game_delete.reset();
    {
        const PrefsFile loaded = load_prefs(prefs_live_path());
        std::lock_guard<std::mutex> lock(prefs_mu);
        prefs_cache = loaded;
    }
    reload_recents_cache();
    library_retry = true;
    if (ok && model.screen == Screen::Details) {
        clear_options_draft();
        model.screen = model.back_screen;
        model.focus = Focus::Content;
    }
    dirty = true;
}

std::string settings_rml() {
    const char* names[] = {"Network", "Games", "Appearance", "System", "Update", "About"};
    const char* help[] = {
        "Wi-Fi, Bluetooth, proxy and sharing accounts.",
        "Achievements, notifications, cleanup and resets.",
        "Theme, font, colors and button prompts.",
        "Display, sleep, joysticks, storage and backup.",
        "Check for a newer Zlyme version.",
        "Version, hardware and network details."
    };
    std::vector<PresentItem> rows;
    // Hidden Settings markup is rebuilt with the rest of the document.
    // Do not slice it from another page's window.
    const int window = model.screen == Screen::Settings ? model.window : 0;
    const int last = window + visible_rows(Screen::Settings);
    for (int i = window; i < kSettingsCount && i < last; ++i) {
        PresentItem item;
        item.title = names[i];
        item.detail = "";
        item.role = PresentRole::Nav;
        item.selected = model.row == i;
        item.action = std::string("settings-") + names[i];
        rows.push_back(item);
    }
    const std::string hint = model.row >= 0 && model.row < kSettingsCount ? help[model.row] : "";
    return present_value_list(rows, hint);
}

// The session runs this once the shell is gone, because the command replaces
// the files this shell keeps open or refuses to run beside it.
bool write_session_task(const std::string& task) {
#ifdef ZLYME_UI_HOST_TEST
    const char* env = std::getenv("ZLYME_UI_SESSION_TASK");
    const std::string path = env != nullptr && env[0] != '\0' ? env : "/run/zlyme/frontend-task";
#else
    const std::string path = "/run/zlyme/frontend-task";
#endif
    std::string tmp = path + ".XXXXXX";
    const int fd = mkstemp(tmp.data());
    if (fd < 0)
        return false;
    const std::string body = task + "\n";
    const bool written = write(fd, body.data(), body.size()) == static_cast<ssize_t>(body.size());
    if (close(fd) == 0 && written && rename(tmp.c_str(), path.c_str()) == 0)
        return true;
    unlink(tmp.c_str());
    return false;
}

void settings_jump() {
    const auto jump = settings_panel.take_jump();
    if (jump == SettingsActionKind::OpenControllers) {
        model.screen = Screen::Controllers;
        model.row = 0;
        model.list_count = kControllerCount;
    } else if (jump == SettingsActionKind::OpenStorage) {
        model.screen = Screen::Storage;
        model.row = 0;
        model.list_count = 0;
    } else if (jump == SettingsActionKind::UpdateReboot || jump == SettingsActionKind::Restart ||
               jump == SettingsActionKind::PowerOff) {
        const bool off = jump == SettingsActionKind::PowerOff;
        if (request_power(off ? "poweroff" : "reboot"))
            model.quit = true;
        else
            session_error_text = off ? "Shutdown was not armed" : "Reboot was not armed";
    } else if (jump == SettingsActionKind::SessionTask) {
        if (write_session_task(settings_panel.session_task()))
            model.quit = true;
        else
            session_error_text = "The action could not start";
    }
}

bool settings_action(Action action, StatusWorker* worker) {
    if (model.screen != Screen::SettingsPage)
        return false;
    const auto event_type = worker ? worker->event_type() : 0;
    if (!settings_panel.input(action, [event_type] { wake_shell(event_type); }))
        return false;
    settings_jump();
    return true;
}

bool open_controller_tool(int row) {
    switch (static_cast<ControllerRow>(row)) {
    case ControllerRow::TestSticks: controller_panel.enter(ControllerTool::Sticks); break;
    case ControllerRow::CalibrateLeft: controller_panel.enter(ControllerTool::Calibrate, false); break;
    case ControllerRow::CalibrateRight: controller_panel.enter(ControllerTool::Calibrate, true); break;
    case ControllerRow::TuneLeft: controller_panel.enter(ControllerTool::Deadzone, false); break;
    case ControllerRow::TuneRight: controller_panel.enter(ControllerTool::Deadzone, true); break;
    default: return false;
    }
    model.screen = Screen::ControllerTool;
    model.list_count = 0;
    return true;
}

bool controller_tool_action(Action action, StatusWorker* worker) {
    if (model.screen != Screen::ControllerTool)
        return false;
    const auto event_type = worker ? worker->event_type() : 0;
    if (!controller_panel.input(action, [event_type] { wake_shell(event_type); }))
        return false;
    if (controller_panel.done()) {
        model.screen = Screen::Controllers;
        model.list_count = kControllerCount;
    }
    return true;
}

bool try_launch() {
    std::lock_guard<std::mutex> lock(library_mu);
    const GameRow* game = selected_game();
    if (game == nullptr)
        return false;
    if (!launch_still_valid(*game))
        return false;
    GameRow launch = *game;
    if (selected_disc >= 0) {
        const PlaylistView listed = current_playlist(*game);
        if (selected_disc >= static_cast<int>(listed.discs.size()))
            return false;
        const std::string member = listed.discs[static_cast<std::size_t>(selected_disc)];
        const auto slash = game->path.find_last_of('/');
        if (slash == std::string::npos)
            return false;
        launch.path = game->path.substr(0, slash + 1) + member;
        launch.relative = game->relative.substr(0, game->relative.find_last_of('/') + 1) + member;
        if (!rom_file_ok(launch))
            return false;
    }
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
#ifdef ZLYME_UI_HOST_TEST
    const char* dest_env = std::getenv("ZLYME_LAUNCH_FILE");
    const std::string dest = (dest_env != nullptr && dest_env[0] != '\0') ? dest_env : "/tmp/next";
#else
    const std::string dest = "/tmp/next";
#endif
    const std::string key = game->library + "\n" + game->relative + "\n" + game->volume_id;
    const PrefView pref = preference_view(*game, library_view.seen, {}, false);
    if (!pref.loaded)
        return false;
    const std::string explicit_id =
        (!pref.selected.empty() && (pref.explicit_choice || pref.suffix == "inherited")) ? pref.selected
                                                                                     : std::string();
    const std::string launch_backend = explicit_id.empty() ? std::string("auto") : explicit_id;
    bool blocked = false;
    bool native_seen = false;
    PicoAnswer native_state = PicoAnswer::Unchecked;
    const std::vector<std::string> choices = emulator_choices(game->tag, true, &blocked, key, library_serial,
                                                              &native_state, &native_seen, launch_backend);
    std::string shown;
    if (!choices.empty())
        shown = choices[0];
    const bool explicit_pick = !explicit_id.empty();
    if (explicit_pick)
        shown = explicit_id;
    if (native_seen && !pico_probe_settled(native_state))
        return false;
    if (native_seen && native_state == PicoAnswer::Absent && shown.empty())
        return false;
    if (explicit_pick && shown == "native") {
        if (native_state != PicoAnswer::Present)
            return false;
    } else if (explicit_pick) {
        if (backend_state(game->tag, shown, key, library_serial, false, launch_backend) != BackendState::Ready)
            return false;
    } else if (blocked) {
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
    std::string emulator = "-";
    if (explicit_pick)
        emulator = shown;
    else if (!shown.empty() && shown != table_default)
        emulator = shown;
    std::string error;
    write_search_restore();
    if (!write_launch_record(dest, pak, launch.path, &error))
        return false;
    const std::string meta_path = dest + ".meta";
    std::string meta_tmp = meta_path + ".XXXXXX";
    const int meta_fd = mkstemp(meta_tmp.data());
    if (meta_fd < 0) {
        unlink(dest.c_str());
        return false;
    }
    std::string meta = std::string("token=") + token + "\nexe=" + pak + "\nrom=" + launch.path +
                             "\nvolume=" + game->volume_id + "\ngeneration=" +
                             std::to_string(library_view.generation) + "\nlibrary=" + game->library +
                             "\nrelative=" + launch.relative + "\nemulator=" + emulator;
    {
        std::lock_guard<std::mutex> prefs(prefs_mu);
        const std::string governor =
            resolve_governor(prefs_cache, game->volume_id, game->relative, parent_relative(game->relative));
        if (!governor.empty())
            meta += "\ngovernor=" + governor;
    }
    meta += "\n";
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

void set_rml(Rml::ElementDocument* document, const char* id, const std::string& text);

#ifdef ZLYME_UI_HOST_TEST
const char* link_name(LinkState state) {
    switch (state) {
    case LinkState::Connected:
        return "connected";
    case LinkState::Disconnected:
        return "disconnected";
    case LinkState::Off:
        return "off";
    case LinkState::Unavailable:
        return "unavailable";
    case LinkState::Unknown:
        return "unknown";
    }
    return "unknown";
}
#endif

std::string current_clock() {
#ifdef ZLYME_UI_HOST_TEST
    const char* fixed = std::getenv("ZLYME_UI_CLOCK");
    if (fixed != nullptr && fixed[0] != '\0')
        return clock_text_ok(fixed) ? std::string(fixed) : std::string();
#endif
    const std::time_t now = std::time(nullptr);
    if (now == static_cast<std::time_t>(-1))
        return {};
    std::tm local{};
    if (localtime_r(&now, &local) == nullptr)
        return {};
    const ShellPrefsFile loaded = load_shell_prefs_file();
    if (loaded.status != ShellPrefsStatus::Ready && loaded.status != ShellPrefsStatus::Absent)
        return {};
    const ShellPrefs prefs = loaded.value;
    if (!prefs.show_clock)
        return {};
    char buf[12];
    if (prefs.clock_24h)
        std::snprintf(buf, sizeof buf, "%02d:%02d", local.tm_hour, local.tm_min);
    else {
        int hour = local.tm_hour % 12;
        if (hour == 0)
            hour = 12;
        std::snprintf(buf, sizeof buf, "%02d:%02d", hour, local.tm_min);
    }
    return buf;
}

// 0 means the host clock fixture is fixed and must not wake the loop.
std::uint64_t minute_wake(std::uint64_t now) {
#ifdef ZLYME_UI_HOST_TEST
    const char* fixed = std::getenv("ZLYME_UI_CLOCK");
    if (fixed != nullptr && fixed[0] != '\0')
        return 0;
#endif
    struct timespec ts{};
    if (clock_gettime(CLOCK_REALTIME, &ts) != 0)
        return now + 60000;
    const int into = static_cast<int>(ts.tv_sec % 60) * 1000 + static_cast<int>(ts.tv_nsec / 1000000);
    return now + static_cast<std::uint64_t>(clock_wait_ms(into));
}

void paint_icon(Rml::ElementDocument* document, const char* id, LinkState state, const char* connected,
                 const char* idle, const char* off) {
    Rml::Element* element = document->GetElementById(id);
    if (element == nullptr)
        return;
    const char* src = nullptr;
    const char* tone = nullptr;
    if (state == LinkState::Connected) {
        src = connected;
        tone = "status-on";
    } else if (state == LinkState::Disconnected) {
        src = idle;
        tone = "status-idle";
    } else if (state == LinkState::Off) {
        src = off;
        tone = "status-off";
    }
    element->SetClass("hidden", false);
    element->SetClass("status-blank", src == nullptr);
    element->SetClass("status-on", tone != nullptr && std::strcmp(tone, "status-on") == 0);
    element->SetClass("status-idle", tone != nullptr && std::strcmp(tone, "status-idle") == 0);
    element->SetClass("status-off", tone != nullptr && std::strcmp(tone, "status-off") == 0);
    if (src != nullptr)
        element->SetAttribute("src", src);
}

void paint_rail(Rml::ElementDocument* document) {
    set_rml(document, "rail-clock", clock_shown);
    paint_icon(document, "wifi-icon", rail_view.wifi, "status-wifi.png", "status-wifi-idle.png", "status-wifi-off.png");
    paint_icon(document, "bt-icon", rail_view.bluetooth, "status-bt.png", "status-bt-idle.png", "status-bt-off.png");
    Rml::Element* battery = document->GetElementById("battery-icon");
    const bool show_battery = rail_view.battery_known || rail_view.charging == 1;
    if (battery != nullptr) {
        battery->SetClass("hidden", !show_battery);
        battery->SetClass("status-on", show_battery);
        if (show_battery)
            battery->SetAttribute("src", rail_view.charging == 1 ? "status-charging.png" : "status-battery.png");
    }
    set_rml(document, "battery-text",
            rail_view.battery_known ? std::to_string(rail_view.battery) + "%" : std::string());
}

void set_rml(Rml::ElementDocument* document, const char* id, const std::string& text) {
    if (Rml::Element* element = document->GetElementById(id))
        element->SetInnerRML(rml_text(text));
}

bool read_osd(std::uint64_t* seq, std::string* kind, std::string* value, std::string* status) {
    const std::string path_storage = osd_file_path();
    const char* path = path_storage.c_str();
    struct stat named;
    if (lstat(path, &named) != 0 || !S_ISREG(named.st_mode) || named.st_size <= 0 || named.st_size > 256)
        return false;
    const int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0)
        return false;
    struct stat opened;
    if (fstat(fd, &opened) != 0 || !S_ISREG(opened.st_mode) || opened.st_size != named.st_size) {
        close(fd);
        return false;
    }
    char buf[257];
    const ssize_t n = read(fd, buf, 256);
    close(fd);
    if (n <= 0 || n != named.st_size)
        return false;
    buf[n] = '\0';
    std::string body(buf, static_cast<size_t>(n));
    std::string line;
    *seq = 0;
    kind->clear();
    value->clear();
    status->clear();
    size_t start = 0;
    while (start <= body.size()) {
        const size_t end = body.find('\n', start);
        line = body.substr(start, end == std::string::npos ? std::string::npos : end - start);
        if (line.compare(0, 4, "seq=") == 0)
            *seq = static_cast<std::uint64_t>(std::strtoull(line.c_str() + 4, nullptr, 10));
        else if (line.compare(0, 5, "kind=") == 0)
            *kind = line.substr(5);
        else if (line.compare(0, 6, "value=") == 0)
            *value = line.substr(6);
        else if (line.compare(0, 7, "status=") == 0)
            *status = line.substr(7);
        if (end == std::string::npos)
            break;
        start = end + 1;
    }
    return *seq != 0;
}

void seed_osd() {
    std::uint64_t seq = 0;
    std::string kind;
    std::string value;
    std::string status;
    if (read_osd(&seq, &kind, &value, &status))
        osd_seq_seen = seq;
}

void take_osd() {
    std::uint64_t seq = 0;
    std::string kind;
    std::string value;
    std::string status;
    if (!read_osd(&seq, &kind, &value, &status))
        return;
    if (seq == osd_seq_seen)
        return;
    osd_seq_seen = seq;
    if (idle_blank.phase != IdlePhase::Active) {
        idle_consume_wake(&idle_blank, SDL_GetTicks());
        clear_idle_suspend_request();
        return;
    }
    if (model.screen == Screen::Quick)
        return;
    if (kind != "volume" && kind != "brightness")
        return;
    const std::string title = kind == "brightness" ? "Brightness" : "Volume";
    if (status != "ok") {
        show_hud(title, "failed", -1);
        return;
    }
    const int number = osd_percent(value);
    if (number < 0) {
        show_hud(title, "failed", -1);
        return;
    }
    const std::string shown = value.find('%') == std::string::npos ? value + "%" : value;
    show_hud(title, shown, number);
}

int saved_number(const std::string& text) {
    const std::string prefix = "saved ";
    if (text.compare(0, prefix.size(), prefix) != 0)
        return -1;
    int value = 0;
    for (size_t i = prefix.size(); i < text.size(); ++i) {
        if (text[i] < '0' || text[i] > '9')
            return -1;
        value = value * 10 + (text[i] - '0');
        if (value > 100)
            return -1;
    }
    return text.size() == prefix.size() ? -1 : value;
}

int osd_percent(const std::string& text) {
    std::string digits = text;
    if (!digits.empty() && digits.back() == '%')
        digits.pop_back();
    if (digits.empty() || digits.size() > 3)
        return -1;
    int value = 0;
    for (char ch : digits) {
        if (ch < '0' || ch > '9')
            return -1;
        value = value * 10 + (ch - '0');
        if (value > 100)
            return -1;
    }
    return value;
}

bool command_pending(const std::string& line) {
    return line == "pending";
}

bool command_failed_line(const std::string& line) {
    return line.find("command failed") != std::string::npos || line.find("readback failed") != std::string::npos ||
           line.find("apply failed") != std::string::npos;
}

std::string radio_words(const std::string& saved, const std::string& live) {
    const bool on = saved == "saved on";
    const bool off = saved == "saved off";
    if (live == "connected")
        return off ? "Off · connected" : "Connected";
    if (live == "disconnected") {
        if (on)
            return "On · disconnected";
        if (off)
            return "Off · disconnected";
        return "Disconnected";
    }
    if (live == "off")
        return on ? "On · off" : "Off";
    if (live == "unavailable") {
        if (on)
            return "On · unavailable";
        if (off)
            return "Off · unavailable";
        return "Unavailable";
    }
    if (on)
        return "On · unknown";
    if (off)
        return "Off · unknown";
    return "Unknown";
}

// The word drawn for a control. Tests read this same decision.
std::string control_state(int index, const std::string& saved, const std::string& effective, const std::string& line,
                          const std::string& wifi_effective) {
    if (command_pending(line))
        return "Pending";
    if (line == "unavailable" || saved == "unavailable")
        return "Unavailable";
    if (command_failed_line(line) || saved == "readback failed" || saved == "command failed")
        return "Failed";
    if (index <= 1) {
        int number = saved_number(saved);
        if (index == 1 && number >= 0)
            number *= 10;
        if (number < 0)
            return "—";
        return std::to_string(number) + "%";
    }
    if (index == 2 || index == 3)
        return radio_words(saved, effective);
    if (saved == "saved on" && wifi_effective == "off")
        return "On · Wi-Fi off";
    if (saved == "saved on")
        return "On";
    if (saved == "saved off")
        return "Off";
    return "Unknown";
}

std::string quick_panel() {
    std::string saved[7];
    std::string effective[7];
    std::string lines[7];
    for (int i = 0; i < 7; ++i) {
        saved[i] = "unread";
        effective[i] = "unread";
        lines[i] = "unread";
    }
    {
        std::lock_guard<std::mutex> lock(quick_mu);
        for (int i = 0; i < 7; ++i) {
            saved[i] = quick_saved[i];
            effective[i] = quick_effective[i];
            lines[i] = quick_lines[i];
        }
    }
    const bool content = model.focus == Focus::Content;
    const int volume = saved_number(saved[0]);
    const int bright_step = saved_number(saved[1]);
    const int bright = bright_step < 0 ? -1 : bright_step * 10;
    auto slider = [&](int index, const char* icon, const char* label, int percent) {
        const bool focused = content && index == model.row;
        const std::string state = control_state(index, saved[index], effective[index], lines[index], effective[2]);
        const bool show_meter = state.find('%') != std::string::npos;
        std::string body = std::string("<div class=\"q-slider q-gap") + (focused ? " focused" : "") + "\">";
        body += "<img class=\"q-icon\" src=\"" + std::string(icon) + "\"/>";
        body += "<div class=\"q-name\">" + rml_text(label) + "</div><div class=\"q-track\">";
        if (show_meter) {
            body += "<div class=\"q-fill\" style=\"width: " + std::to_string(percent) + "%;\"></div>";
            body += "<div class=\"q-thumb-lane\"><div class=\"q-thumb\" style=\"left: " + std::to_string(percent) +
                    "%;\"></div></div>";
        }
        const bool word = !show_meter;
        body += "</div><div class=\"q-value" + std::string(word ? " word" : "") + "\">";
        body += rml_text(state);
        body += "</div></div>";
        return body;
    };
    auto tile = [&](int index, const char* icon, const char* label) {
        const bool focused = content && index == model.row;
        const std::string state = control_state(index, saved[index], effective[index], lines[index], effective[2]);
        std::string kind;
        if (state == "Pending")
            kind = "pending";
        else if (state == "Failed")
            kind = "failed";
        else if (state == "On · Wi-Fi off")
            kind = "blocked";
        else if (state == "Connected" || state == "On · disconnected" || state == "Off · connected" || state == "On")
            kind = "on";
        std::string body = "<div class=\"q-tile";
        if (!kind.empty())
            body += " " + kind;
        if (focused)
            body += " focused";
        body += "\"><img class=\"q-icon\" src=\"" + std::string(icon) + "\"/>";
        body += "<div class=\"q-label\">" + rml_text(label) + "</div>";
        body += "<div class=\"q-state\">" + rml_text(state) + "</div></div>";
        return body;
    };
    std::string body = slider(0, "q-volume.png", "Volume", volume) + slider(1, "q-bright.png", "Brightness", bright);
    body += "<div class=\"q-row pair q-gap\">" + tile(2, "q-wifi.png", "Wi-Fi") + tile(3, "q-bt.png", "Bluetooth") +
            "</div>";
    body += "<div class=\"q-row q-gap\">" + tile(4, "q-ssh.png", "SSH") + tile(5, "q-samba.png", "Samba") +
            tile(6, "q-sync.png", "Syncthing") + "</div>";
    body += "<div class=\"q-row\">";
    const char* power[] = {"Sleep", "Shutdown", "Reboot"};
    const char* icons[] = {"q-sleep.png", "q-power.png", "q-reboot.png"};
    for (int i = 0; i < 3; ++i) {
        const bool focused = content && model.row == 7 + i;
        const char* detail = "Power button";
        if (i == 1)
            detail = power_ask == PowerAsk::Shutdown ? "Confirm" : "Power off";
        else if (i == 2)
            detail = power_ask == PowerAsk::Reboot ? "Confirm" : "Restart";
        body += std::string("<div class=\"q-tile power");
        if (focused)
            body += " focused";
        body += "\"><img class=\"q-icon\" src=\"" + std::string(icons[i]) + "\"/><div class=\"q-label\">" +
                rml_text(power[i]) + "</div><div class=\"q-state\">" + rml_text(detail) + "</div></div>";
    }
    body += "</div>";
    return body;
}

void show_screen(Rml::ElementDocument* document) {
#ifdef ZLYME_UI_HOST_TEST
    list_builds += 1;
#endif
    if (appearance_panel)
        appearance_panel->paint(*document);
    paint_rail(document);
    auto page = [&](const char* id, bool on) {
        if (Rml::Element* element = document->GetElementById(id))
            element->SetClass("hidden", !on);
    };
    page("home", model.screen == Screen::Home);
    page("library", model.screen == Screen::Library);
    const bool games_backdrop = false;
    page("games", model.screen == Screen::Games);
    page("collections", model.screen == Screen::Collections);
    page("collection", model.screen == Screen::Collection || model.screen == Screen::Recents ||
                       model.screen == Screen::Search);
    page("details", false);
    page("status", model.screen == Screen::Status);
    page("quick", model.screen == Screen::Quick);
    page("tools", model.screen == Screen::Tools || model.screen == Screen::Overlays);
    page("settings", model.screen == Screen::Settings);
    page("settings-page", model.screen == Screen::SettingsPage || model.screen == Screen::Details);
    page("appearance", model.screen == Screen::Appearance);
    page("about", model.screen == Screen::About);
    page("storage", model.screen == Screen::Storage);
    page("controllers", model.screen == Screen::Controllers);
    page("controller-values", model.screen == Screen::ControllerValues || model.screen == Screen::ControllerTool);
    if (Rml::Element* error = document->GetElementById("session-error")) {
        const bool power = power_ask != PowerAsk::None;
        error->SetClass("hidden", session_error_text.empty() && !power && !settings_restart_ask && game_delete == nullptr);
        if (Rml::Element* body = document->GetElementById("session-error-body")) {
            if (game_delete != nullptr)
                body->SetInnerRML("<div class=\"dialog-title\">Deleting</div>");
            else if (!session_error_text.empty())
                body->SetInnerRML("<div class=\"dialog-text\">" + rml_text(session_error_text) +
                                  "</div><div class=\"detail-hints\">A Close</div>");
            else if (settings_restart_ask)
                body->SetInnerRML("<div class=\"dialog-title\">Restart to apply changes?</div>"
                                  "<div class=\"detail-hints\">A Restart  B Later</div>");
            else if (power)
                body->SetInnerRML(std::string("<div class=\"dialog-title\">") +
                                  (power_ask == PowerAsk::Shutdown ? "Shut down?" : "Restart?") +
                                  "</div><div class=\"detail-hints\">A Confirm  B Cancel</div>");
        }
    }
    const bool games_section = model.screen == Screen::Home || model.screen == Screen::Library ||
                               model.screen == Screen::Games || model.screen == Screen::Collections ||
                               model.screen == Screen::Collection || model.screen == Screen::Recents ||
                               model.screen == Screen::Details || model.screen == Screen::Search;
    const bool settings_section = model.screen == Screen::Settings || model.screen == Screen::Appearance ||
                                  model.screen == Screen::About || model.screen == Screen::Storage ||
                                  model.screen == Screen::Controllers ||
                                  model.screen == Screen::ControllerValues ||
                                  model.screen == Screen::ControllerTool ||
                                  model.screen == Screen::SettingsPage;
    const bool rail = model.focus == Focus::Rail;
    const bool wide = model.screen == Screen::Settings || model.screen == Screen::SettingsPage ||
                      model.screen == Screen::Appearance || model.screen == Screen::About ||
                      model.screen == Screen::Storage || model.screen == Screen::Controllers ||
                      model.screen == Screen::ControllerValues || model.screen == Screen::ControllerTool ||
                      model.screen == Screen::Tools ||
                      model.screen == Screen::Overlays ||
                      model.screen == Screen::Details;
    if (Rml::Element* stage = document->GetElementById("stage")) {
        stage->SetClass("rail-focus", rail);
        stage->SetClass("wide-page", wide);
        stage->SetClass("tools-root", model.screen == Screen::Tools);
    }
    if (Rml::Element* nav = document->GetElementById("rail-games")) {
        nav->SetClass("active", games_section);
        nav->SetClass("focused", rail && games_section);
    }
    if (Rml::Element* nav = document->GetElementById("rail-quick")) {
        nav->SetClass("active", model.screen == Screen::Quick);
        nav->SetClass("focused", rail && model.screen == Screen::Quick);
    }
    if (Rml::Element* nav = document->GetElementById("rail-settings")) {
        nav->SetClass("active", settings_section);
        nav->SetClass("focused", rail && settings_section);
    }
    if (Rml::Element* nav = document->GetElementById("rail-tools")) {
        nav->SetClass("unavailable", false);
        nav->SetClass("active", model.screen == Screen::Tools || model.screen == Screen::Overlays);
        nav->SetClass("focused", rail && (model.screen == Screen::Tools || model.screen == Screen::Overlays));
    }
    std::string heading = "Zlyme";
    std::string count;
    bool show_heading = model.screen != Screen::Library && model.screen != Screen::Quick &&
                        model.screen != Screen::Tools && model.screen != Screen::Settings;
    if (model.screen == Screen::Library)
        count = std::to_string(model.list_count) + (model.list_count == 1 ? " system" : " systems");
    else if (model.screen == Screen::Games || model.screen == Screen::Collection || games_backdrop) {
        heading = model.screen == Screen::Collection ? "Collection" : "Games";
        count = std::to_string(model.list_count) + (model.list_count == 1 ? " game" : " games");
        if (model.screen == Screen::Games || games_backdrop) {
            std::lock_guard<std::mutex> lock(library_mu);
            if (model.system_index >= 0 && model.system_index < static_cast<int>(library_view.systems.size())) {
                const SystemRow& system = library_view.systems[static_cast<size_t>(model.system_index)];
                heading = display_system_name(system.title, system.tag);
            }
        }
    } else if (model.screen == Screen::Search) {
        heading = "Search: " + games_nav.search.query;
    } else if (model.screen == Screen::Recents) {
        heading = "Recently Played";
        count = std::to_string(model.list_count) + (model.list_count == 1 ? " game" : " games");
    } else if (model.screen == Screen::Collections) {
        heading = "Collections";
        count = std::to_string(model.list_count) + (model.list_count == 1 ? " list" : " lists");
    } else if (model.screen == Screen::Details) {
        heading = "Options";
        std::lock_guard<std::mutex> lock(library_mu);
        if (const GameRow* game = selected_game())
            count = display_game_name(game->name, game->relative);
    } else if (model.screen == Screen::Quick)
        heading = "Quick";
    else if (model.screen == Screen::Tools)
        heading = "Tools";
    else if (model.screen == Screen::Overlays)
        heading = "Overlays";
    else if (model.screen == Screen::Settings)
        heading = "Settings";
    else if (model.screen == Screen::SettingsPage)
        heading = settings_panel.title();
    else if (model.screen == Screen::Appearance)
        heading = "Appearance";
    else if (model.screen == Screen::About)
        heading = "About";
    else if (model.screen == Screen::Storage)
        heading = storage_folders_open ? "Create game folders" : storage_format_open ? "Format storage" : "Storage";
    else if (model.screen == Screen::Controllers)
        heading = "Joysticks";
    else if (model.screen == Screen::ControllerValues)
        heading = "Values";
    else if (model.screen == Screen::ControllerTool)
        heading = controller_panel.title();
    else if (model.screen == Screen::Status)
        heading = "Status";
    else if (model.screen == Screen::Home)
        heading = "Zlyme";
    if (Rml::Element* row = document->GetElementById("heading-row"))
        row->SetClass("hidden", !show_heading);
    set_rml(document, "heading", heading);
    set_rml(document, "count", count);
    const char* primary_key = "A";
    const char* primary = "Select";
    const char* back_key = "B";
    const char* back = "Back";
    const char* menu_key = "MENU";
    const char* menu = "Quick";
    if (model.screen == Screen::Home)
        primary = "Open";
    else if (model.screen == Screen::Details) {
        const int option = options_selected_row();
        if (games_nav.picking_library)
            primary = "Select";
        else if (option == 0 || option == 1 || (!scoped_pref_page() && option == 6)) {
            primary_key = "Left/Right";
            primary = "Change";
        } else if (option == (scoped_pref_page() ? 3 : 4))
            primary = "Save";
        else if (!scoped_pref_page() && option == 5)
            primary = "Launch";
        else
            primary = "Select";
    }
    else if (model.screen == Screen::Games || model.screen == Screen::Search || model.screen == Screen::Collection ||
             model.screen == Screen::Recents)
        primary = "Launch";
    else if (model.screen == Screen::Quick) {
        if (model.focus == Focus::Rail) {
            primary_key = "A";
            primary = "Select";
        } else if (model.row <= 1) {
            primary_key = "Left/Right";
            primary = "Adjust";
        } else if (model.row <= 6) {
            primary_key = "A";
            primary = "Toggle";
        } else if (power_ask != PowerAsk::None) {
            primary_key = "A";
            primary = "Confirm";
            back = "Cancel";
        } else if (model.row == 7) {
            primary_key = "";
            primary = "";
        } else {
            primary_key = "A";
            primary = "Confirm";
        }
    }
    else if (model.screen == Screen::Status) {
        primary_key = "";
        primary = "";
        menu_key = "";
        menu = "";
    }
    auto hint = [&](const char* id, const char* key, const char* label) {
        if (Rml::Element* element = document->GetElementById(id)) {
            if (key[0] == '\0')
                element->SetInnerRML("");
            else {
                const std::string key_text(appearance_panel
                    ? appearance_prompt(appearance_panel->active().prompts, key) : std::string_view(key));
                element->SetInnerRML("<span class=\"key\">" + rml_text(key_text) + "</span> " + rml_text(label));
            }
        }
    };
    hint("hint-primary", primary_key, primary);
    hint("hint-back", back_key, back);
    hint("hint-menu", menu_key, menu);
    if (model.screen == Screen::Library || model.screen == Screen::Games || model.screen == Screen::Search ||
        model.screen == Screen::Collection || model.screen == Screen::Recents)
        hint("hint-menu", model.screen == Screen::Library ? "X" : "Y",
             model.screen == Screen::Library ? "Search · Y Options"
             : model.screen == Screen::Search ? "Options · X A–Z"
                                             : "Options · X Search");
    if (Rml::Element* row = document->GetElementById("row-library"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 0);
    if (Rml::Element* row = document->GetElementById("row-status"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 1);
    if (Rml::Element* row = document->GetElementById("row-quick"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 2);
    if (Rml::Element* row = document->GetElementById("row-settings"))
        row->SetClass("selected", model.screen == Screen::Home && model.row == 3);
    if (Rml::Element* body = document->GetElementById("quick-body"))
        body->SetInnerRML(quick_panel());
    if (Rml::Element* body = document->GetElementById("settings-body"))
        body->SetInnerRML(settings_rml());
    std::string tool_art_name;
    if (Rml::Element* body = document->GetElementById("tools-body")) {
        if (model.screen == Screen::Tools)
            body->SetInnerRML(tool_menu(model, pending_tool_return, tool_art_name));
        else if (model.screen == Screen::Overlays && overlays_panel)
            body->SetInnerRML(overlays_panel->markup());
    }
    if (Rml::Element* body = document->GetElementById("settings-page-body")) {
        body->SetClass("settings-list", model.screen == Screen::SettingsPage);
        body->SetInnerRML(model.screen == Screen::Details ? detail_rml() : settings_panel.markup());
    }
    if (model.screen == Screen::Appearance && appearance_panel) {
        if (Rml::Element* body = document->GetElementById("appearance-body"))
            body->SetInnerRML(appearance_panel->markup());
    }
    if (Rml::Element* body = document->GetElementById("about-body")) {
        if (model.screen == Screen::About)
            body->SetInnerRML(about_rml());
    }
    if (Rml::Element* body = document->GetElementById("storage-body")) {
        if (model.screen == Screen::Storage)
            body->SetInnerRML(storage_rml());
    }
    if (Rml::Element* body = document->GetElementById("controllers-body"))
        body->SetInnerRML(controller_menu_rml());
    if (Rml::Element* body = document->GetElementById("controller-values-body")) {
        if (model.screen == Screen::ControllerTool)
            body->SetInnerRML(controller_panel.markup());
        else if (model.screen == Screen::ControllerValues)
            body->SetInnerRML(controllers_rml());
    }
    // Quick Menu shows its own level feedback. Do not retain a hardware HUD
    // when the user enters Quick before the notice expires.
    if (model.screen == Screen::Quick) {
        hud_kind.clear();
        hud_until = 0;
    }
    paint_hud(document);
    paint_game_picker(document);
    if (model.screen == Screen::Library) {
        if (Rml::Element* list = document->GetElementById("system-list"))
            list->SetInnerRML(list_rml(Screen::Library));
    } else if (model.screen == Screen::Games ||
               (model.screen == Screen::Details && model.back_screen == Screen::Games)) {
        if (Rml::Element* list = document->GetElementById("game-list"))
            list->SetInnerRML(list_rml(Screen::Games));
    } else if (model.screen == Screen::Collections) {
        if (Rml::Element* list = document->GetElementById("collection-list"))
            list->SetInnerRML(list_rml(Screen::Collections));
    } else if (model.screen == Screen::Search) {
        if (Rml::Element* list = document->GetElementById("collection-games"))
            list->SetInnerRML(list_rml(Screen::Search));
    } else if (model.screen == Screen::Collection || model.screen == Screen::Recents ||
               (model.screen == Screen::Details &&
                (model.back_screen == Screen::Collection || model.back_screen == Screen::Recents))) {
        if (Rml::Element* list = document->GetElementById("collection-games"))
            list->SetInnerRML(list_rml(model.back_screen == Screen::Recents || model.screen == Screen::Recents
                                           ? Screen::Recents
                                           : Screen::Collection));
    }
    if (Rml::Element* body = document->GetElementById("detail-body"))
        body->SetInnerRML("");
    {
        std::string background, ambient;
        const std::string game_path = game_art_path(&background, &ambient);
        const bool game_show = paint_art(document->GetElementById("game-art"), game_path);
        std::string stock;
        if (model.screen == Screen::Library)
            stock = system_art_path();
        else if (model.screen == Screen::Tools && !tool_art_name.empty()) {
            const auto path = (std::filesystem::path(artbook_dir()).parent_path() /
                               "tools" / (tool_art_name + ".png")).string();
            if (regular_under(path, 2 * 1024 * 1024))
                stock = path;
        }
        auto* art = document->GetElementById("system-art");
        bool stock_show = false;
        if (model.screen == Screen::Overlays && overlays_panel)
            paint_art(art, overlays_panel->preview_path());
        else if (!background.empty())
            paint_art(art, background);
        else if (game_show)
            paint_art(art, ambient, true);
        else
            stock_show = paint_art(art, stock, true);
        // No stock ambient alone: only valid foreground art reserves its
        // width. Root stock art also reserves the original safe column.
        if (model.screen == Screen::Library || model.screen == Screen::Games ||
            model.screen == Screen::Tools || model.screen == Screen::Collections ||
            model.screen == Screen::Collection || model.screen == Screen::Recents ||
            model.screen == Screen::Search) {
            if (auto* stage = document->GetElementById("stage"))
                stage->SetClass("wide-page", !game_show && !stock_show);
        }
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
    if (!SDL_PushEvent(&event))
        std::cerr << "zlyme-ui: script key was not queued\n";
}

void push_pad(SDL_GamepadButton button) {
    SDL_Event event{};
    event.type = SDL_EVENT_GAMEPAD_BUTTON_DOWN;
    event.gbutton.button = button;
    if (!SDL_PushEvent(&event))
        std::cerr << "zlyme-ui: script pad was not queued\n";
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
    if (model.screen == Screen::Recents)
        return "recents";
    if (model.screen == Screen::Search)
        return "search";
    if (model.screen == Screen::Usb)
        return "usb";
    if (model.screen == Screen::Details)
        return "details";
    if (model.screen == Screen::Status)
        return "status";
    if (model.screen == Screen::Quick)
        return "quick";
    if (model.screen == Screen::Tools)
        return "tools";
    if (model.screen == Screen::Overlays)
        return "overlays";
    if (model.screen == Screen::Settings)
        return "settings";
    if (model.screen == Screen::SettingsPage)
        return "settings-page";
    if (model.screen == Screen::Appearance)
        return "appearance";
    if (model.screen == Screen::About)
        return "about";
    if (model.screen == Screen::Storage)
        return "storage";
    if (model.screen == Screen::Controllers)
        return "controllers";
    if (model.screen == Screen::ControllerValues)
        return "values";
    if (model.screen == Screen::ControllerTool)
        return "controller-tool";
    return "home";
}

std::string controller_menu_rml() {
    struct Entry { ControllerRow row; const char* title; const char* action; const char* help; };
    const Entry entries[] = {
        {ControllerRow::TestSticks, "Test sticks", "controller", "See both sticks move."},
        {ControllerRow::CalibrateLeft, "Calibrate left", "controller",
         "Set the range and center of this stick."},
        {ControllerRow::CalibrateRight, "Calibrate right", "controller",
         "Set the range and center of this stick."},
        {ControllerRow::TuneLeft, "Tune left deadzone", "controller", "Ignore small movements around the center."},
        {ControllerRow::TuneRight, "Tune right deadzone", "controller", "Ignore small movements around the center."},
        {ControllerRow::Values, "Values", "controller", "Saved and active calibration."},
        {ControllerRow::RumbleStrength, "Rumble strength", "controller", "Vibration strength. Each press adds 10%."},
        {ControllerRow::TestRumble, "Test rumble", "controller", "Vibrate once at the current strength."},
    };
    static_assert(sizeof(entries) / sizeof(entries[0]) == kControllerCount);
    std::vector<PresentItem> rows;
    for (const Entry& entry : entries) {
        PresentItem item;
        item.title = entry.title;
        item.role = PresentRole::Nav;
        item.selected = model.row == static_cast<int>(entry.row);
        item.action = entry.action;
        rows.push_back(item);
    }
    const std::string hint = model.row >= 0 && model.row < kControllerCount ? entries[model.row].help : "";
    // Hidden controller markup is rebuilt with the rest of the document.
    // Do not rewrite the active list count or window from that paint.
    if (model.screen != Screen::Controllers)
        return present_value_list(present_slice(rows, 0, visible_rows(Screen::Controllers)), hint);
    return present_value_list(present_slice(rows, model.row, visible_rows(Screen::Controllers)), hint);
}

std::string controllers_rml() {
    std::vector<PresentItem> rows;
    auto add = [&](const char* title, const std::string& detail, bool unavailable) {
        PresentItem item;
        item.title = title;
        item.detail = detail;
        item.role = PresentRole::Status;
        item.unavailable = unavailable;
        rows.push_back(item);
    };
    if (!controllers_ready)
        return present_value_list({}, "Reading the controller");
    if (controllers_cache.input_unavailable)
        add("Input", "Unavailable", true);
    else if (!controllers_cache.input_ok)
        add("Input", "Unreadable", true);
    else {
        add("Management", controllers_cache.manage == 1 ? "On" : "Off", false);
        add("Built-in", controllers_cache.builtin == "virtual" ? "Present" : "Released", false);
        add("Devices", controllers_cache.devices.empty() ? "None reported" : controllers_cache.devices, false);
    }
    if (controllers_cache.raw.empty()) {
        add("Raw", "unavailable", true);
    } else {
        int yl = 0, xl = 0, yr = 0, xr = 0;
        if (parse_stick_sample(controllers_cache.raw, &yl, &xl, &yr, &xr)) {
            add("Raw left", std::to_string(xl) + ", " + std::to_string(yl), false);
            add("Raw right", std::to_string(xr) + ", " + std::to_string(yr), false);
        } else {
            add("Raw", "malformed", true);
        }
    }
    if (controllers_final == "unavailable" || controllers_final == "ambiguous" || controllers_final == "malformed" ||
        controllers_final.empty()) {
        add("Virtual output", controllers_final.empty() ? "Unavailable" : controllers_final, true);
    } else {
        add("Virtual left X", std::to_string(controllers_lx), false);
        add("Virtual left Y", std::to_string(controllers_ly), false);
        add("Virtual right X", std::to_string(controllers_rx), false);
        add("Virtual right Y", std::to_string(controllers_ry), false);
    }
    auto add_axis = [&](const char* side, const std::string& body) {
        std::string line;
        auto flush = [&](const std::string& row) {
            const auto eq = row.find('=');
            if (eq == std::string::npos)
                return;
            std::string key = row.substr(0, eq);
            if (key == "x_min" || key == "y_min")
                key = key[0] == 'x' ? "X minimum" : "Y minimum";
            else if (key == "x_max" || key == "y_max")
                key = key[0] == 'x' ? "X maximum" : "Y maximum";
            else if (key == "x_saved_zero" || key == "y_saved_zero")
                key = key[0] == 'x' ? "X saved center" : "Y saved center";
            else if (key == "x_runtime_zero" || key == "y_runtime_zero")
                key = key[0] == 'x' ? "X runtime center" : "Y runtime center";
            else if (key == "x_source" || key == "y_source")
                key = key[0] == 'x' ? "X source" : "Y source";
            const std::string title = std::string(side) + " " + key;
            add(title.c_str(), row.substr(eq + 1), false);
        };
        for (char ch : body) {
            if (ch == '\n') {
                flush(line);
                line.clear();
            } else if (ch != '\r') {
                line.push_back(ch);
            }
        }
        if (!line.empty())
            flush(line);
    };
    if (!controllers_cache.cal_ok)
        add("Calibration", "Unavailable. Capture is not offered here.", true);
    else {
        add("Left file", controllers_cache.left_file, false);
        if (controllers_cache.left_active.empty())
            add("Left active", "unreadable", true);
        else
            add_axis("Left", controllers_cache.left_body);
        add("Right file", controllers_cache.right_file, false);
        if (controllers_cache.right_active.empty())
            add("Right active", "unreadable", true);
        else
            add_axis("Right", controllers_cache.right_body);
        add("Left deadzone", controllers_cache.deadzone_left + "%", false);
        add("Right deadzone", controllers_cache.deadzone_right + "%", false);
    }
    model.list_count = static_cast<int>(rows.size());
    if (model.row >= model.list_count)
        model.row = model.list_count > 0 ? model.list_count - 1 : 0;
    std::vector<PresentItem> visible;
    const int last = model.window + visible_rows(Screen::ControllerValues);
    for (int i = model.window; i < static_cast<int>(rows.size()) && i < last; ++i) {
        rows[static_cast<std::size_t>(i)].selected = i == model.row;
        visible.push_back(rows[static_cast<std::size_t>(i)]);
    }
    std::string help = "Saved file and active value. Capture is not available.";
    if (model.row >= 0 && static_cast<std::size_t>(model.row) < rows.size())
        help = rows[static_cast<std::size_t>(model.row)].title + ": " + rows[static_cast<std::size_t>(model.row)].detail;
    return present_value_list(visible, help);
}

CommandResult storage_command(const char* tool, std::initializer_list<const char*> tokens, int timeout_ms,
                             int cap) {
    const std::string bin = status_tool(tool);
    std::vector<const char*> args{bin.c_str()};
    for (const char* token : tokens)
        args.push_back(token);
    args.push_back(nullptr);
    return run_bounded(args.data(), timeout_ms, cap);
}

bool storage_ok(const CommandResult& ran) {
    return ran.started && ran.finished && !ran.killed && !ran.truncated && !ran.io_error &&
           !ran.kill_failed && !ran.wait_failed && ran.status == 0;
}

std::vector<std::string> storage_lines(const std::string& text) {
    std::vector<std::string> lines;
    std::istringstream in(text);
    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (!line.empty())
            lines.push_back(line);
    }
    return lines;
}

void refresh_portmaster_location() {
    storage_pm_roots.clear();
    storage_pm_current.clear();
    const auto listed = storage_command("zlyme-portmaster-root", {"list"}, 1500, 4096);
    const auto current = storage_command("zlyme-portmaster-root", {"get"}, 1500, 512);
    storage_pm_listed = storage_ok(listed);
    if (storage_pm_listed)
        storage_pm_roots = storage_lines(listed.output);
    if (storage_ok(current) && !storage_lines(current.output).empty())
        storage_pm_current = storage_lines(current.output).front();
    storage_pm_ready = true;
}

// The names of the original Create game folders page.
std::string library_label(const std::string& path) {
    if (path == "/storage")
        return "SD card 1";
    if (path == "/mnt/sd2")
        return "SD card 2";
    const auto slash = path.find_last_of('/');
    return "USB: " + (slash == std::string::npos ? path : path.substr(slash + 1));
}

std::string storage_rml() {
    const bool here = model.screen == Screen::Storage;
    if (here && storage_live && model.row >= 0 && static_cast<std::size_t>(model.row) < storage_rows.size()) {
        const std::string now = storage_key(storage_rows[static_cast<std::size_t>(model.row)]);
        if (storage_anchor.empty() || now != storage_shown)
            storage_anchor = now;
    }
    storage_live = here;
    storage_rows.clear();
    if (!storage_pm_ready)
        refresh_portmaster_location();
    std::vector<std::string> helps;
    auto add = [&](const std::string& title, const std::string& detail, PresentRole role, StorageKind kind,
                   const std::string& path, const std::string& help) {
        StorageRow row;
        row.item.title = title;
        row.item.detail = detail;
        row.item.role = role;
        row.item.unavailable = detail == "Unavailable";
        row.kind = kind;
        row.path = path;
        storage_rows.push_back(std::move(row));
        helps.push_back(help);
    };
    std::vector<RootReport> roots;
    std::vector<std::string> identities;
    std::string notice;
    {
        std::lock_guard<std::mutex> lock(library_mu);
        if (!library_ready || library_scanning.load())
            notice = "Reading";
        else if (!library_view.registry_ok)
            notice = "List unreadable";
        else if (!library_view.catalog_ok)
            notice = "Unavailable";
        else if (library_view.roots.empty())
            notice = "None";
        else {
            roots = library_view.roots;
            for (const RootReport& root : roots) {
                const std::string id = volume_id_from(library_view.seen, root.path);
                identities.push_back(id == "-" ? "identity unreadable" : id == "ambiguous" ? "identity ambiguous" :
                                     durable_volume(id) ? id : "identity missing");
            }
        }
    }
    const auto listed = [&roots](const std::string& path) {
        return std::any_of(roots.begin(), roots.end(), [&path](const RootReport& root) { return root.path == path; });
    };
    if (storage_folders_open && notice != "Reading") {
        const std::string chosen = std::to_string(static_cast<int>(StorageKind::Populate)) + '\t';
        const bool gone = storage_anchor.compare(0, chosen.size(), chosen) == 0 &&
                          !listed(storage_anchor.substr(chosen.size()));
        if (roots.empty() || gone) {
            storage_folders_open = false;
            storage_anchor = storage_folders_key();
        }
    }
    if (storage_folders_open && roots.empty()) {
        add("Libraries", notice, PresentRole::Status, StorageKind::Status, {}, "Cards with games.");
    } else if (storage_folders_open) {
        for (const RootReport& root : roots)
            add(library_label(root.path), {}, PresentRole::Nav,
                StorageKind::Populate, root.path, "Add the missing folders in " + root.path + "/Roms.");
    } else if (storage_format_open) {
        for (const FormatDevice& device : storage_format)
            add(device.label, device.ext4 ? "ext4" : "exFAT", PresentRole::Choice, StorageKind::FormatDevice, device.dev,
                device.dev + ". Left and Right choose the format. A erases.");
        if (storage_format.empty())
            add(storage_format_ready ? "No removable storage" : "Reading", {}, PresentRole::Status, StorageKind::Status, {},
                "The main card cannot be formatted here.");
    } else {
        const bool extra = std::any_of(roots.begin(), roots.end(),
                                       [](const RootReport& root) { return root.path != "/storage"; });
        if (extra)
            add("Eject library card", {}, PresentRole::Nav, StorageKind::Eject, {},
                "Unmount the second SD and USB disks before pulling one.");
        const bool pm_read = storage_pm_listed && !storage_pm_current.empty();
        if (!storage_pm_listed || !storage_pm_roots.empty())
            add("PortMaster location", pm_read ? library_label(storage_pm_current) : "Unavailable",
                pm_read ? PresentRole::Choice : PresentRole::Status, StorageKind::Portmaster, storage_pm_current,
                "Card for new ports. Installed ports are not moved.");
        if (!roots.empty())
            add("Create game folders", {}, PresentRole::Nav, StorageKind::Folders, {},
                "Add a folder for each system to a card.");
        add("Format removable storage", {}, PresentRole::Nav, StorageKind::Format, {},
            "Erase a second SD or USB disk. The main card cannot be selected.");
        if (!notice.empty())
            add("Libraries", notice, PresentRole::Status, StorageKind::Status, {}, "Cards with games.");
        for (std::size_t i = 0; i < roots.size(); ++i) {
            const RootReport& root = roots[i];
            // A card that works is not news. The PortMaster row lists it.
            if (root.state == "ok" || root.state == "empty")
                continue;
            const char* state = root.state == "missing" ? "Missing" : "Unreadable";
            add(library_label(root.path), state, PresentRole::Status, StorageKind::Status, root.path,
                root.path + " · " + identities[i]);
        }
    }
    if (here) {
        model.list_count = static_cast<int>(storage_rows.size());
        if (!storage_anchor.empty()) {
            auto at = std::find_if(storage_rows.begin(), storage_rows.end(),
                                   [](const StorageRow& row) { return storage_key(row) == storage_anchor; });
            // The row is gone for now. Wait on one that does nothing.
            if (at == storage_rows.end())
                at = std::find_if(storage_rows.begin(), storage_rows.end(), [](const StorageRow& row) {
                    return row.kind == StorageKind::Status || row.kind == StorageKind::Folders;
                });
            if (at != storage_rows.end())
                model.row = static_cast<int>(at - storage_rows.begin());
        }
        if (model.row >= model.list_count)
            model.row = model.list_count > 0 ? model.list_count - 1 : 0;
        storage_shown = storage_rows.empty() ? std::string() :
                        storage_key(storage_rows[static_cast<std::size_t>(model.row)]);
        reveal_selection(&model);
    }
    std::vector<PresentItem> visible;
    const int last = model.window + visible_rows(Screen::Storage);
    for (int i = model.window; i < static_cast<int>(storage_rows.size()) && i < last; ++i) {
        storage_rows[static_cast<std::size_t>(i)].item.selected = i == model.row;
        visible.push_back(storage_rows[static_cast<std::size_t>(i)].item);
    }
    std::string help = storage_help;
    if (help.empty() && model.row >= 0 && static_cast<std::size_t>(model.row) < helps.size())
        help = helps[static_cast<std::size_t>(model.row)];
    return present_value_list(visible, help);
}

// A question was asked about the cards and the page seen then. Another card can
// take a place, so it has to be asked again.
void drop_questions() {
    if (storage_format_open && (storage_action_state == nullptr || storage_action_state->listing))
        storage_format_ready = false;
    if (question.active() && asked != Asked::Notice)
        question.clear();
    settings_panel.drop_question();
}

bool question_action(Action action, StatusWorker* worker) {
    if (!question.active())
        return false;
    const auto answer = question.input(action);
    if (answer == Question::Result::Cancelled && model.screen == Screen::Storage)
        storage_help = "Cancelled";
    if (answer != Question::Result::Accepted)
        return true;
    switch (asked) {
    case Asked::Notice:
        break;
    case Asked::DeleteGame: {
        struct stat st;
        if (lstat(games_nav.confirm_game.path.c_str(), &st) != 0 || st.st_size != asked_file.st_size ||
            st.st_mtim.tv_sec != asked_file.st_mtim.tv_sec || st.st_mtim.tv_nsec != asked_file.st_mtim.tv_nsec)
            notice("The game changed. Nothing was deleted.");
        else
            start_game_delete(games_nav.confirm_game);
        break;
    }
    case Asked::Collection:
        remove_from_collection();
        break;
    case Asked::Eject:
        request_storage_eject(worker);
        break;
    case Asked::Format:
        storage_format_ready = false;
        request_format(asked_device, worker);
        break;
    case Asked::Populate:
        request_storage_populate(asked_root, worker);
        break;
    }
    return true;
}

bool storage_action(Action action) {
    if (storage_action_state != nullptr &&
        (action == Action::Confirm || action == Action::Left || action == Action::Right)) {
        storage_help = storage_action_state->working;
        return true;
    }
    if (action == Action::Back && storage_folders_open) {
        storage_folders_open = false;
        storage_help.clear();
        storage_select(storage_folders_key());
        return true;
    }
    if (action == Action::Back && storage_format_open) {
        storage_format_open = false;
        if (storage_action_state == nullptr)
            storage_help.clear();
        storage_select(storage_format_key());
        return true;
    }
    if (action == Action::Up || action == Action::Down) {
        // A question or a result belongs to the row that produced it.
        if (storage_action_state == nullptr)
            storage_help.clear();
        return false;
    }
    // Rows rebuilt behind Quick Menu are not the ones on screen yet.
    if (!storage_live || model.row < 0 || static_cast<std::size_t>(model.row) >= storage_rows.size())
        return action == Action::Confirm || action == Action::Left || action == Action::Right;
    const StorageRow& row = storage_rows[static_cast<std::size_t>(model.row)];
    if (row.kind == StorageKind::Portmaster && (action == Action::Left || action == Action::Right ||
                                                action == Action::Confirm)) {
        if (!storage_pm_ready)
            refresh_portmaster_location();
        if (storage_pm_roots.empty() || storage_pm_current.empty()) {
            storage_help = "PortMaster location is unavailable";
            return true;
        }
        // Left and Right already saved. Confirm must not move to the next card.
        if (action == Action::Confirm) {
            storage_help = "PortMaster location: " + library_label(storage_pm_current) + ". Left and Right change it.";
            return true;
        }
        const std::string now = storage_pm_current;
        int index = 0;
        for (int i = 0; i < static_cast<int>(storage_pm_roots.size()); ++i) {
            if (storage_pm_roots[static_cast<std::size_t>(i)] == now)
                index = i;
        }
        const int delta = action == Action::Left ? -1 : 1;
        index = (index + delta + static_cast<int>(storage_pm_roots.size())) %
                static_cast<int>(storage_pm_roots.size());
        const std::string next = storage_pm_roots[static_cast<std::size_t>(index)];
        const std::string bin = status_tool("zlyme-portmaster-root");
        const char* args[] = {bin.c_str(), "set", next.c_str(), nullptr};
        const CommandResult wrote = run_bounded(args, 1500, 256);
        const auto after = storage_command("zlyme-portmaster-root", {"get"}, 1500, 512);
        // Whatever happened, the page shows what the owner reports next.
        storage_pm_ready = false;
        if (storage_ok(wrote) && (!storage_ok(after) || storage_lines(after.output).empty())) {
            storage_help = "PortMaster location could not be checked";
            return true;
        }
        if (!storage_ok(wrote) || storage_lines(after.output).front() != next) {
            storage_help = "PortMaster location was not saved";
            return true;
        }
        storage_help = "PortMaster location saved";
        return true;
    }
    if (row.kind == StorageKind::Eject && action == Action::Confirm) {
        std::string cards;
        {
            std::lock_guard<std::mutex> lock(library_mu);
            for (const RootReport& root : library_view.roots) {
                if (root.path != "/storage")
                    cards += (cards.empty() ? "" : ", ") + library_label(root.path);
            }
        }
        ask(Asked::Eject, "Eject library cards?", cards + ". Games on them are not listed until they are back.", "Eject");
        return true;
    }
    if (row.kind == StorageKind::Format && action == Action::Confirm) {
        storage_format_open = true;
        storage_format_ready = false;
        storage_format.clear();
        storage_select({});
        model.row = 0;
        return true;
    }
    if (row.kind == StorageKind::FormatDevice) {
        const auto at = std::find_if(storage_format.begin(), storage_format.end(),
                                     [&row](const FormatDevice& device) { return device.dev == row.path; });
        if (at == storage_format.end() || !storage_format_ready)
            return true;
        if (action == Action::Left || action == Action::Right) {
            at->ext4 = !at->ext4;
            storage_help.clear();
            return true;
        }
        if (action == Action::Confirm) {
            asked_device = *at;
            ask(Asked::Format, "Erase " + at->label + "?",
                at->dev + " becomes an empty " + (at->ext4 ? "ext4" : "exFAT") + " card. ALL DATA WILL BE LOST.", "Erase");
            return true;
        }
    }
    if (row.kind == StorageKind::Folders && action == Action::Confirm) {
        storage_folders_open = true;
        storage_help.clear();
        storage_select({});
        model.row = 0;
        return true;
    }
    if (row.kind == StorageKind::Populate && action == Action::Confirm) {
        asked_root = row.path;
        ask(Asked::Populate, "Create game folders?", "Missing folders are added on " + library_label(row.path) + ".", "Create");
        return true;
    }
    if (action == Action::Left || action == Action::Right)
        return true;
    return false;
}

std::string about_rml() {
    std::vector<PresentItem> rows;
    std::string device = "device unread";
    std::string name = "name unread";
    const char* conf_env = std::getenv("ZLYME_DEVICE_CONF");
    const std::string conf = (conf_env != nullptr && conf_env[0] != '\0') ? conf_env
                                                                          : "/usr/share/zlyme/device.conf";
    std::ifstream in(conf);
    std::string row;
    while (std::getline(in, row)) {
        if (row.compare(0, 16, "ZLYME_DEVICE_ID=") == 0)
            device = row.substr(16);
        else if (row.compare(0, 18, "ZLYME_DEVICE_NAME=") == 0) {
            name = row.substr(18);
            if (name.size() >= 2 && name.front() == '\'' && name.back() == '\'')
                name = name.substr(1, name.size() - 2);
        }
    }
    std::string version = "version unread";
    const char* ver_env = std::getenv("ZLYME_VERSION_FILE");
    const std::string ver_path = (ver_env != nullptr && ver_env[0] != '\0') ? ver_env
                                                                              : "/usr/share/zlyme/version";
    std::ifstream ver(ver_path);
    std::string ver_line;
    if (std::getline(ver, ver_line) && !ver_line.empty())
        version = ver_line;
    auto status = [&](const char* title, const std::string& detail) {
        PresentItem item;
        item.title = title;
        item.detail = detail;
        item.role = PresentRole::Status;
        rows.push_back(item);
    };
    status("Version", version);
    status("Hardware", name.empty() ? device : name);
    std::string os = "Zlyme";
    std::ifstream osrel("/etc/os-release");
    std::string os_line;
    while (std::getline(osrel, os_line)) {
        if (os_line.compare(0, 12, "PRETTY_NAME=") == 0) {
            os = os_line.substr(12);
            if (os.size() >= 2 && os.front() == '"' && os.back() == '"')
                os = os.substr(1, os.size() - 2);
            break;
        }
    }
    status("OS", os);
    std::ifstream kernel("/proc/sys/kernel/osrelease");
    std::string kernel_line;
    if (std::getline(kernel, kernel_line) && !kernel_line.empty())
        status("Kernel", kernel_line);
    if (!about_helpers_ready) {
        status("SSH account", "root");
        status("SSH password", "Loading");
        status("Samba account", "zlyme");
        status("Samba password", "Loading");
        status("Syncthing account", "Loading");
        status("Syncthing password", "Loading");
        status("IP address", "Loading");
        status("BusyBox", "Loading");
    } else {
        status("SSH account", "root");
        status("SSH password", about_helpers.ssh_password);
        status("Samba account", "zlyme");
        status("Samba password", about_helpers.samba_password);
        status("Syncthing account", about_helpers.sync_user);
        status("Syncthing password", about_helpers.sync_password);
        status("IP address", about_helpers.ip);
        status("BusyBox", about_helpers.busybox);
    }
    model.list_count = static_cast<int>(rows.size());
    if (model.row >= model.list_count)
        model.row = model.list_count > 0 ? model.list_count - 1 : 0;
    reveal_selection(&model);
    std::vector<PresentItem> visible;
    const int last = model.window + visible_rows(Screen::About);
    for (int i = model.window; i < static_cast<int>(rows.size()) && i < last; ++i) {
        rows[static_cast<std::size_t>(i)].selected = i == model.row;
        visible.push_back(rows[static_cast<std::size_t>(i)]);
    }
    return present_value_list(visible, "Version, hardware and network details.");
}

// Host interaction driver. The product recipe does not define ZLYME_UI_HOST_TEST.
#ifdef ZLYME_UI_HOST_TEST
// The label of the painted selection. Fixtures name a row instead of counting
// keys, and the keys they send stay ordinary navigation.
std::string selected_label() {
    const char* id = model.screen == Screen::Settings ? "settings-body" :
                     model.screen == Screen::SettingsPage ? "settings-page-body" :
                     model.screen == Screen::Appearance ? "appearance-body" :
                     model.screen == Screen::About ? "about-body" :
                     model.screen == Screen::Storage ? "storage-body" :
                     model.screen == Screen::Controllers ? "controllers-body" :
                     model.screen == Screen::ControllerValues ? "controller-values-body" : nullptr;
    Rml::Element* body = id && host_document ? host_document->GetElementById(id) : nullptr;
    for (int i = 0; body != nullptr && i < body->GetNumChildren(); ++i) {
        Rml::Element* row = body->GetChild(i);
        if (!row->IsClassSet("selected"))
            continue;
        Rml::Element* label = row->IsClassSet("value-row") ? row->GetChild(0) : row;
        return label != nullptr ? label->GetInnerRML() : std::string();
    }
    return {};
}

// Every row of the settled Settings page, with choices, help and child rows.
bool dump_settings(const std::string& path) {
    const SettingsResult* state = settings_panel.settled();
    std::ofstream out(path);
    if (state == nullptr || !out)
        return false;
    const char* forms[] = {"status", "submenu", "command", "value", "nav", "text", "note"};
    const auto line = [&](const SettingsRow& row, const char* indent) {
        out << indent << row.title << '\t' << forms[static_cast<std::size_t>(row.form)] << '\t';
        if (row.form == SettingsForm::Value) {
            for (std::size_t i = 0; i < row.choices.size(); ++i)
                out << (i ? "|" : "") << (static_cast<int>(i) == row.choice ? "*" : "") << row.choices[i];
        } else
            out << row.detail;
        out << '\t';
        const auto& help = row.help.empty() ? row.detail : row.help;
        for (char ch : help) {
            if (ch == '\n')
                out << "\\n";
            else if (ch == '\t')
                out << "\\t";
            else if (ch == '\\')
                out << "\\\\";
            else
                out << ch;
        }
        out << '\n';
    };
    for (const SettingsRow& row : state->rows) {
        line(row, "");
        for (const SettingsRow& child : row.options)
            line(child, "  ");
    }
    return out.good();
}

bool script_matches(const std::string& cond) {
    if (cond.compare(0, 8, "serial>=") == 0)
        return library_serial >= static_cast<std::uint64_t>(std::strtoull(cond.c_str() + 8, nullptr, 10));
    if (cond.compare(0, 9, "overlap>=") == 0)
        return host_overlap.load() >= static_cast<int>(std::strtol(cond.c_str() + 9, nullptr, 10));
    const auto eq = cond.find('=');
    if (eq == std::string::npos)
        return false;
    const std::string key = cond.substr(0, eq);
    const std::string value = cond.substr(eq + 1);
    if (key == "screen")
        return value == screen_name();
#ifdef ZLYME_UI_HOST_TEST
    if (key == "idle-suspend")
        return (access(idle_suspend_path(), F_OK) == 0) == (value == "1");
#endif
    if (key == "picker")
        return value == (games_nav.keyboard.active() || settings_panel.keyboard_active() ? "keyboard" :
                         games_nav.alphabet.active() ? "alphabet" : open_question() ? "confirm" : "none");
    if (key == "ask")
        return open_question() ? open_question()->says(value) : value == "none";
    if (key == "choice")
        return open_question() && open_question()->choice() == value;
    if (key == "searchcount") {
        std::lock_guard<std::mutex> lock(library_mu);
        return games_nav.search.serial == library_serial &&
               std::to_string(games_nav.search.matches.size()) == value;
    }
    if (key == "settings") {
        const auto* state = settings_panel.settled();
        return state && settings_panel.title() == value;
    }
    if (key == "settings-has") {
        const auto* state = settings_panel.settled();
        if (!state)
            return false;
        for (const auto& row : state->rows) {
            if (row.title.find(value) != std::string::npos ||
                row.detail.find(value) != std::string::npos ||
                row.help.find(value) != std::string::npos)
                return true;
        }
        return false;
    }
    if (key == "at")
        return selected_label() == value;
    if (key == "settings-message") {
        const auto* state = settings_panel.settled();
        return state && state->message.find(value) != std::string::npos;
    }
    if (key == "storage-detail")
        return model.screen == Screen::Storage && model.row >= 0 &&
               static_cast<std::size_t>(model.row) < storage_rows.size() &&
               storage_rows[static_cast<std::size_t>(model.row)].item.detail == value;
    if (key == "format-list")
        return value == (storage_format_ready ? "ready" : "reading");
    if (key == "storage-message")
        return value == "none" ? storage_help.empty() : storage_help.find(value) != std::string::npos;
    if (key == "settings-result") {
        const auto* state = settings_panel.settled();
        return state && ((value == "verified" && state->outcome == SettingsOutcome::Verified) ||
                         (value == "read" && state->outcome == SettingsOutcome::Read) ||
                         (value == "partial" && state->outcome == SettingsOutcome::Partial) ||
                         (value == "failed" && (state->outcome == SettingsOutcome::Failed ||
                                                state->outcome == SettingsOutcome::Partial)));
    }
    if (key == "settings-draft") {
        const bool pending = settings_panel.pending_draft();
        return (value == "1" && pending) || (value == "0" && !pending);
    }
    if (key == "sticks")
        return controller_panel.active() && controller_panel.host_state() == value;
    if (key == "stick-message")
        return controller_panel.host_message() == value;
    if (key == "disc") {
        if (selected_disc < 0)
            return value == "playlist";
        const GameRow* game = selected_game();
        if (game == nullptr)
            return false;
        const PlaylistView listed = current_playlist(*game);
        if (selected_disc >= static_cast<int>(listed.discs.size()))
            return false;
        return listed.discs[static_cast<std::size_t>(selected_disc)] == value;
    }
    if (key == "options") {
        if (model.screen != Screen::Details)
            return false;
        if (games_nav.picking_library)
            return value == "library";
        if (games_nav.folder_scope)
            return value == "folder";
        if (games_nav.system_scope)
            return value == "system";
        return value == "rom";
    }
    if (key == "libraries")
        return games_nav.picking_library && library_choice_list() == value;
    if (key == "folder")
        return games_nav.folder_scope && games_nav.folder_game.relative == value;
    if (key == "library") {
        if (selected_library.empty())
            return false;
        const auto slash = selected_library.find_last_of('/');
        const std::string base =
            slash == std::string::npos ? selected_library : selected_library.substr(slash + 1);
        return (base.empty() ? selected_library : base) == value || selected_library == value;
    }
    if (key == "usb" && usb_panel) {
        const auto& usb = usb_panel->status();
        return (value == "off" && usb.state == UsbState::Off) ||
               (value == "waiting" && usb.state == UsbState::Waiting) ||
               (value == "bound" && usb.state == UsbState::Bound) ||
               (value == "failed" && usb.outcome == UsbOutcome::Failed);
    }
    if (key == "overlays") {
        if (!overlays_panel)
            return false;
        if (value == "ready")
            return !overlays_panel->busy();
        if (value == "busy")
            return overlays_panel->busy();
#ifdef ZLYME_UI_HOST_TEST
        return overlays_panel->host_state() == value;
#else
        return false;
#endif
    }
    if (key == "orow")
        return overlays_panel && std::to_string(overlays_panel->row()) == value;
    if (key == "power") {
        if (power_ask == PowerAsk::Shutdown)
            return value == "ask-shutdown";
        if (power_ask == PowerAsk::Reboot)
            return value == "ask-reboot";
        return value == "none";
    }
    if (key == "restart")
        return (settings_restart_ask ? "ask" : "none") == value;
    if (key == "theme" && appearance_panel)
        return appearance_panel->theme_id() == value;
    if (key == "recents")
        return (model.recents_first ? "1" : "0") == value;
    if (key == "held")
        return (selection_held ? "1" : "0") == value;
    if (key == "ready") {
        const bool ready = library_ready && !library_scanning.load();
        return (ready ? "1" : "0") == value;
    }
    if (key == "about")
        return (about_helpers_ready ? "ready" : "loading") == value;
    if (key == "hud") {
        if (hud_kind.empty() || hud_until == 0)
            return value == "none";
        if (value == "volume")
            return hud_kind == "Volume" && hud_value != "failed" && hud_value != "pending";
        if (value == "brightness")
            return hud_kind == "Brightness" && hud_value != "failed" && hud_value != "pending";
        if (value == "failed")
            return hud_value == "failed";
        if (value == "pending")
            return hud_value == "pending";
        return false;
    }
    if (key == "hudvalue")
        return !hud_kind.empty() && hud_until != 0 && hud_value == value;
    if (key == "controllers") {
        if (!controllers_ready)
            return value == "pending";
        std::string text;
        if (controllers_cache.input_unavailable)
            text = "unavailable";
        else if (!controllers_cache.input_ok)
            text = "unreadable";
        else
            text = std::string(controllers_cache.manage == 1 ? "on" : "off") + ":" + controllers_cache.builtin +
                   ":" + (controllers_cache.devices.empty() ? "-" : controllers_cache.devices);
        text += controllers_cache.cal_ok ? ":cal" : ":nocal";
        return text == value;
    }
    if (key == "cal") {
        if (!controllers_ready)
            return value == "pending";
        if (!controllers_cache.cal_ok)
            return value == "unavailable";
        if (value == "left-invalid")
            return controllers_cache.left_file == "present, invalid";
        if (value == "left-valid")
            return controllers_cache.left_file == "present, valid";
        if (value == "left-absent")
            return controllers_cache.left_file == "absent";
        return false;
    }
    if (key == "storage") {
        std::lock_guard<std::mutex> lock(library_mu);
        if (!library_ready || library_scanning.load())
            return value == "pending";
        if (!library_view.registry_ok)
            return value == "unreadable";
        std::string joined;
        for (const RootReport& root : library_view.roots) {
            if (!joined.empty())
                joined += "|";
            joined += root.path + ":" + root.state + ":" + volume_id_from(library_view.seen, root.path);
        }
        if (joined.empty())
            joined = "-";
        return joined == value;
    }
    if (key == "row")
        return std::to_string(model.row) == value;
    if (key == "window")
        return std::to_string(model.window) == value;
    if (key == "serial>=")
        return library_serial >= static_cast<std::uint64_t>(std::strtoull(value.c_str(), nullptr, 10));
    if (key == "qresult" || key == "qsaved" || key == "qeffective") {
        std::lock_guard<std::mutex> lock(quick_mu);
        if (model.row < 0 || model.row >= 7)
            return false;
        const std::string& line = key == "qresult" ? quick_lines[model.row]
                                  : key == "qsaved" ? quick_saved[model.row]
                                                    : quick_effective[model.row];
        return line == value;
    }
    if ((key.size() == 7 && key.compare(0, 6, "qsaved") == 0) ||
        (key.size() == 5 && key.compare(0, 4, "qeff") == 0)) {
        const char digit = key.back();
        if (digit < '0' || digit > '6')
            return false;
        const int row = digit - '0';
        std::lock_guard<std::mutex> lock(quick_mu);
        const std::string& line = key.size() == 7 ? quick_saved[row] : quick_effective[row];
        return line == value;
    }
    if (key == "qwifi") {
        std::lock_guard<std::mutex> lock(quick_mu);
        return quick_effective[2] == value;
    }
    if (key == "qshow") {
        std::lock_guard<std::mutex> lock(quick_mu);
        if (model.row < 0 || model.row >= 7)
            return false;
        return control_state(model.row, quick_saved[model.row], quick_effective[model.row], quick_lines[model.row],
                             quick_effective[2]) == value;
    }
    if (key == "hint") {
        if (model.screen == Screen::Quick) {
            if (model.focus == Focus::Rail)
                return value == "Select";
            if (model.row <= 1)
                return value == "Adjust";
            if (model.row <= 6)
                return value == "Toggle";
            if (power_ask != PowerAsk::None)
                return value == "Confirm";
            if (model.row == 7)
                return value == "none";
            return value == "Confirm";
        }
        return false;
    }
    if (key == "discs") {
        std::lock_guard<std::mutex> lock(library_mu);
        const GameRow* game = selected_game();
        if (game == nullptr)
            return value == "-";
        const PlaylistView listed = current_playlist(*game);
        if (!playlist_ready || playlist_cache_key != current_playlist_key_locked(*game))
            return value == "pending";
        if (listed.discs.empty())
            return value == "-";
        std::string joined;
        for (size_t i = 0; i < listed.discs.size(); ++i) {
            if (i != 0)
                joined += "|";
            joined += listed.discs[i];
        }
        return joined == value;
    }
    if (key == "err")
        return (session_error_text.empty() ? "0" : "1") == value;
    if (key == "job")
        return (controller_action_state != nullptr ? "pending" : "idle") == value;
    if (key == "storejob")
        return (storage_action_state != nullptr ? "pending" : "idle") == value;
    if (key == "errmsg")
        return session_error_text == value;
    if (key == "focus")
        return (model.focus == Focus::Rail ? "rail" : "content") == value;
    if (key == "pstate" || key == "pemu") {
        std::lock_guard<std::mutex> lock(library_mu);
        const GameRow* game = selected_game();
        if (game == nullptr)
            return false;
        const std::string identity = game->library + "\n" + game->relative + "\n" + game->volume_id;
        const std::vector<std::string> choices =
            emulator_choices(game->tag, false, nullptr, identity, library_serial, nullptr);
        const PrefView view = preference_view(*game, library_view.seen, choices);
        std::string suffix = view.suffix;
        if (suffix == "not saved")
            suffix = "notsaved";
        else if (suffix == "read only")
            suffix = "readonly";
        const std::string& selected = view.selected;
        if (key == "pemu")
            return selected == value;
        return suffix == value;
    }
    if (key == "builds")
        return std::to_string(list_builds) == value;
    if (key == "stable") {
        const bool stable = rail_applies >= 2 && rail_builds_prev >= 0 && rail_builds_prev == rail_builds_now;
        return (stable ? "1" : "0") == value;
    }
    if (key == "wifi" || key == "bt" || key == "bat" || key == "charge") {
        if (!rail_view.seen)
            return false;
        if (key == "wifi")
            return std::string(link_name(rail_view.wifi)) == value;
        if (key == "bt")
            return std::string(link_name(rail_view.bluetooth)) == value;
        if (key == "bat") {
            if (!rail_view.battery_known)
                return value == "unknown";
            return std::to_string(rail_view.battery) == value;
        }
        if (rail_view.charging < 0)
            return value == "unknown";
        return std::to_string(rail_view.charging) == value;
    }
    if (key == "probe") {
        std::lock_guard<std::mutex> lock(pico_probe.mu);
        const bool ready = pico_probe.launch.have && !pico_probe.launch.consumed && !pico_probe.running.load();
        if (value == "ready")
            return ready;
        if (value == "running")
            return pico_probe.running.load();
        if (value == "idle")
            return !pico_probe.running.load();
    }
    return false;
}

void collect_class(Rml::Element* node, const char* cls, std::vector<Rml::Element*>& out) {
    if (node == nullptr || node->IsClassSet("hidden"))
        return;
    if (node->IsClassSet(cls))
        out.push_back(node);
    const int count = node->GetNumChildren();
    for (int i = 0; i < count; ++i)
        collect_class(node->GetChild(i), cls, out);
}

void write_box(std::ostream& out, const std::string& name, Rml::Element* element) {
    if (element == nullptr) {
        out << name << " missing\n";
        return;
    }
    const Rml::Vector2f origin = element->GetAbsoluteOffset(Rml::BoxArea::Border);
    const Rml::Vector2f size = element->GetBox().GetSize(Rml::BoxArea::Border);
    out << name << ' ' << static_cast<int>(origin.x + 0.5f) << ' ' << static_cast<int>(origin.y + 0.5f) << ' '
        << static_cast<int>(size.x + 0.5f) << ' ' << static_cast<int>(size.y + 0.5f) << '\n';
}

bool write_boxes(Rml::ElementDocument* document, const std::string& path) {
    if (document == nullptr)
        return false;
    std::ofstream out(path);
    if (!out)
        return false;
    const char* ids[] = {"shell", "rail", "stage", "canvas", "footer", "heading-row", "library", "games",
                         "collections", "collection", "system-list", "game-list", "quick", "settings",
                         "appearance", "about", "about-body", "storage", "controllers", "controller-values", "hud", "status", "home", "details", "detail-shade", "detail-panel",
                         "session-error", "session-error-panel",
                         "system-art", "game-art", "rail-clock", "rail-games", "rail-status", "wifi-icon",
                         "bt-icon", "battery-icon"};
    for (const char* id : ids)
        write_box(out, id, document->GetElementById(id));
    const char* classes[] = {"q-slider", "q-track", "q-thumb-lane", "q-thumb", "q-row", "q-tile", "row",
                             "value-row", "help",
                             "search-row", "search-name", "search-source",
                             "detail-action", "detail-hints"};
    for (const char* cls : classes) {
        std::vector<Rml::Element*> found;
        collect_class(document, cls, found);
        for (size_t i = 0; i < found.size(); ++i)
            write_box(out, std::string(cls) + "-" + std::to_string(i), found[i]);
    }
    return static_cast<bool>(out);
}

bool drive_script() {
    const char* path = std::getenv("ZLYME_UI_SCRIPT");
    if (path == nullptr || path[0] == '\0')
        return true;
    if (!host_shot_path.empty() || !host_markup_path.empty())
        return true;
    static std::ifstream in(path);
    static std::string pending;
    static int spins = 0;
    static bool batch = false;
    static bool opened = in.is_open();
    if (!opened) {
        std::cerr << "zlyme-ui: script did not open\n";
        return false;
    }
    auto push_named = [](const std::string& kind, const std::string& name) {
        if (kind == "key") {
            if (name == "up")
                push_key(SDLK_UP);
            else if (name == "down")
                push_key(SDLK_DOWN);
            else if (name == "left")
                push_key(SDLK_LEFT);
            else if (name == "right")
                push_key(SDLK_RIGHT);
            else if (name == "confirm")
                push_key(SDLK_RETURN);
            else if (name == "back")
                push_key(SDLK_ESCAPE);
            else if (name == "menu")
                push_key(SDLK_F1);
            else if (name == "search")
                push_key(SDLK_F3);
            else if (name == "aux")
                push_key(SDLK_F2);
            else
                return false;
            return true;
        }
        if (kind == "pad") {
            if (name == "up")
                push_pad(SDL_GAMEPAD_BUTTON_DPAD_UP);
            else if (name == "down")
                push_pad(SDL_GAMEPAD_BUTTON_DPAD_DOWN);
            else if (name == "left")
                push_pad(SDL_GAMEPAD_BUTTON_DPAD_LEFT);
            else if (name == "right")
                push_pad(SDL_GAMEPAD_BUTTON_DPAD_RIGHT);
            else if (name == "confirm")
                push_pad(SDL_GAMEPAD_BUTTON_SOUTH);
            else if (name == "back")
                push_pad(SDL_GAMEPAD_BUTTON_EAST);
            else if (name == "menu")
                push_pad(SDL_GAMEPAD_BUTTON_GUIDE);
            else if (name == "search")
                push_pad(SDL_GAMEPAD_BUTTON_NORTH);
            else if (name == "aux")
                push_pad(SDL_GAMEPAD_BUTTON_WEST);
            else
                return false;
            return true;
        }
        return false;
    };
    for (int steps = 0; steps < 8; ++steps) {
        if (pending.empty()) {
            if (!std::getline(in, pending)) {
                model.quit = true;
                return true;
            }
            if (!pending.empty() && pending.back() == '\r')
                pending.pop_back();
            spins = 0;
        }
        if (pending.empty() || pending[0] == '#') {
            pending.clear();
            continue;
        }
        if (pending == "batch") {
            batch = true;
            pending.clear();
            continue;
        }
        if (pending == "end") {
            batch = false;
            pending.clear();
            return true;
        }
        if (pending == "quit") {
            model.quit = true;
            pending.clear();
            return true;
        }
        if (pending == "yield") {
            pending.clear();
            return true;
        }
        if (pending.compare(0, 5, "wait ") == 0) {
            bool ok = true;
            std::string rest = pending.substr(5);
            std::vector<std::string> parts;
            std::string token;
            auto take = [&] {
                if (token.empty())
                    return;
                if (!parts.empty() && token.find('=') == std::string::npos)
                    parts.back() += " " + token;
                else
                    parts.push_back(token);
                token.clear();
            };
            for (char ch : rest) {
                if (ch == ' ')
                    take();
                else
                    token.push_back(ch);
            }
            take();
            for (const std::string& cond : parts) {
                if (!script_matches(cond))
                    ok = false;
            }
            if (!ok) {
                spins += 1;
                if (spins > 400) {
                    std::cerr << "zlyme-ui: script timed out: " << pending << " observed " << script_trace()
                              << '\n';
                    return false;
                }
                return true;
            }
            pending.clear();
            continue;
        }
        if (pending.compare(0, 6, "stick ") == 0) {
            int x = 0;
            int y = 0;
            if (std::sscanf(pending.c_str() + 6, "%d %d", &x, &y) != 2)
                return false;
            host_stick_present = true;
            host_stick_x = x;
            host_stick_y = y;
            pending.clear();
            continue;
        }
        if (pending == "stick-off") {
            host_stick_present = false;
            host_stick_x = 0;
            host_stick_y = 0;
            zlyme::stick_reset(&stick_nav);
            pending.clear();
            continue;
        }
        if (pending.compare(0, 5, "dpad ") == 0) {
            const std::string name = pending.substr(5);
            host_dpad_present = true;
            if (name == "up")
                host_dpad = zlyme::StickAction::Up;
            else if (name == "down")
                host_dpad = zlyme::StickAction::Down;
            else if (name == "left")
                host_dpad = zlyme::StickAction::Left;
            else if (name == "right")
                host_dpad = zlyme::StickAction::Right;
            else
                return false;
            pending.clear();
            continue;
        }
        if (pending == "dpad-off") {
            host_dpad_present = false;
            host_dpad = zlyme::StickAction::None;
            zlyme::dpad_reset(&dpad_nav);
            pending.clear();
            continue;
        }
        if (pending.compare(0, 6, "sleep ") == 0) {
            const int ms = std::atoi(pending.c_str() + 6);
            if (ms < 0 || ms > 2000)
                return false;
            SDL_Delay(static_cast<Uint32>(ms));
            pending.clear();
            continue;
        }
        if (pending.compare(0, 5, "shot ") == 0) {
            host_shot_path = pending.substr(5);
            if (host_shot_path.empty())
                return false;
            pending.clear();
            return true;
        }
        if (pending.compare(0, 6, "boxes ") == 0) {
            host_box_path = pending.substr(6);
            if (host_box_path.empty())
                return false;
            pending.clear();
            return true;
        }
        if (pending.compare(0, 7, "markup ") == 0) {
            host_markup_path = pending.substr(7);
            if (host_markup_path.empty())
                return false;
            pending.clear();
            return true;
        }
        if (pending.compare(0, 5, "goto ") == 0) {
            // Down keys only, so a sequence of these also checks the order.
            if (dirty || selected_label() == pending.substr(5)) {
                if (dirty)
                    return true;
                pending.clear();
                continue;
            }
            spins += 1;
            if (spins > 200) {
                std::cerr << "zlyme-ui: script did not reach: " << pending.substr(5) << " from "
                          << selected_label() << " observed " << script_trace() << '\n';
                return false;
            }
            return push_named("key", "down");
        }
        if (pending.compare(0, 5, "dump ") == 0) {
            if (!dump_settings(pending.substr(5)))
                return false;
            pending.clear();
            continue;
        }
        if (pending.compare(0, 13, "check-absent ") == 0) {
            const std::string file = pending.substr(13);
            std::string meta;
            if (file.size() < 5 || file.compare(file.size() - 5, 5, ".meta") != 0)
                meta = file + ".meta";
            if (access(file.c_str(), F_OK) == 0 || (!meta.empty() && access(meta.c_str(), F_OK) == 0)) {
                std::cerr << "zlyme-ui: launch record appeared: " << file << '\n';
                return false;
            }
            pending.clear();
            continue;
        }
        if (pending.compare(0, 6, "shell ") == 0) {
            const int rc = std::system(pending.substr(6).c_str());
            if (rc != 0) {
                std::cerr << "zlyme-ui: script shell failed\n";
                return false;
            }
            pending.clear();
            continue;
        }
        const auto space = pending.find(' ');
        if (space == std::string::npos)
            return false;
        const std::string kind = pending.substr(0, space);
        const std::string name = pending.substr(space + 1);
        if (!push_named(kind, name)) {
            std::cerr << "zlyme-ui: script command rejected: " << pending << '\n';
            return false;
        }
        pending.clear();
        if (!batch)
            return true;
    }
    return true;
}

std::string script_trace() {
    if (std::getenv("ZLYME_UI_SCRIPT") == nullptr)
        return {};
    std::string ident = "held";
    std::string discs = "-";
    {
        std::lock_guard<std::mutex> lock(library_mu);
        if (!selection_held && model.row >= 0) {
            if (const GameRow* game = selected_game()) {
                ident = game->relative + "@" + game->volume_id;
                const PlaylistView listed = current_playlist(*game);
                if (!playlist_ready || playlist_cache_key != current_playlist_key_locked(*game))
                    discs = "pending";
                else if (!listed.discs.empty()) {
                    discs.clear();
                    for (size_t i = 0; i < listed.discs.size(); ++i) {
                        if (i != 0)
                            discs += "|";
                        discs += listed.discs[i];
                    }
                }
            }
        }
    }
    std::string probe;
    {
        std::lock_guard<std::mutex> lock(pico_probe.mu);
        probe = std::string(" lh=") + (pico_probe.launch.have ? "1" : "0") +
                " lc=" + (pico_probe.launch.consumed ? "1" : "0") +
                " run=" + (pico_probe.running.load() ? "1" : "0") +
                " il=" + (pico_probe.inflight_launch ? "1" : "0");
    }
    std::string qline = "unread";
    std::string qwifi = "unread";
    {
        std::lock_guard<std::mutex> lock(quick_mu);
        qwifi = quick_effective[2];
        if (model.row >= 0 && model.row < 7)
            qline = quick_lines[model.row];
    }
    for (char& ch : qline) {
        if (ch == '\n' || ch == '\r')
            ch = ' ';
    }
    std::string hint = "Select";
    if (model.screen == Screen::Quick) {
        if (model.focus == Focus::Rail)
            hint = "Select";
        else if (model.row <= 1)
            hint = "Adjust";
        else if (model.row <= 6)
            hint = "Toggle";
        else if (power_ask != PowerAsk::None)
            hint = "Confirm";
        else if (model.row == 7)
            hint = "none";
        else
            hint = "Confirm";
    } else if (model.screen == Screen::Details) {
        if (games_nav.picking_library)
            hint = "Select";
        else if (!scoped_pref_page() && options_selected_row() == 5)
            hint = "Launch";
        else if (options_selected_row() == (scoped_pref_page() ? 3 : 4))
            hint = "Save";
        else
            hint = "Select";
    }
    std::string pref = "none";
    {
        std::lock_guard<std::mutex> lock(library_mu);
        if (const GameRow* game = selected_game()) {
            const std::string identity = game->library + "\n" + game->relative + "\n" + game->volume_id;
            const std::vector<std::string> choices =
                emulator_choices(game->tag, false, nullptr, identity, library_serial, nullptr);
            const PrefView view = preference_view(*game, library_view.seen, choices);
            std::string suffix = view.suffix;
            if (suffix == "not saved")
                suffix = "notsaved";
            pref = suffix + "/" + (view.selected.empty() ? "-" : view.selected);
        }
    }
    return " held=" + std::string(selection_held ? "1" : "0") + " serial=" + std::to_string(library_serial) +
           " ident=" + ident + probe + " qd=" + std::to_string(quick_deferred.load()) +
           " ov=" + std::to_string(host_overlap.load()) + " builds=" + std::to_string(list_builds) +
           " qline=" + qline + " qwifi=" + qwifi + " hint=" + hint +
           " err=" + std::string(session_error_text.empty() ? "0" : "1") +
           " discs=" + discs + " pref=" + pref;
}
#endif

}  // namespace

void reload_prefs_cache() {
    const PrefsFile loaded = load_prefs(prefs_live_path());
    std::lock_guard<std::mutex> lock(prefs_mu);
    prefs_cache = loaded;
    prefs_loaded = true;
}

// RmlUi treats a leading slash as a web root and removes it. Artwork and
// other files on this system are absolute paths, so that slash has to stay.
class FilesystemInterface : public Rml::SystemInterface {
public:
    explicit FilesystemInterface(Rml::SystemInterface* next) : next(next) {}
    double GetElapsedTime() override { return next->GetElapsedTime(); }
    int TranslateString(Rml::String& translated, const Rml::String& input) override {
        return next->TranslateString(translated, input);
    }
    void JoinPath(Rml::String& translated_path, const Rml::String& document_path, const Rml::String& path) override {
        if (!path.empty() && path.front() == '/') {
            translated_path = path;
            return;
        }
        next->JoinPath(translated_path, document_path, path);
    }
    bool LogMessage(Rml::Log::Type type, const Rml::String& message) override {
        return next->LogMessage(type, message);
    }
    void SetMouseCursor(const Rml::String& cursor_name) override { next->SetMouseCursor(cursor_name); }
    void SetClipboardText(const Rml::String& text) override { next->SetClipboardText(text); }
    void GetClipboardText(Rml::String& text) override { next->GetClipboardText(text); }
    void ActivateKeyboard(Rml::Vector2f caret_position, float line_height) override {
        next->ActivateKeyboard(caret_position, line_height);
    }
    void DeactivateKeyboard() override { next->DeactivateKeyboard(); }

private:
    Rml::SystemInterface* next;
};

int usb_display(Rml::Context* context, Rml::ElementDocument* document,
                std::vector<OpenPad>& pads, StatusWorker& worker) {
    UsbPanel panel;
    usb_panel = &panel;
    model.screen = Screen::Usb;
    accept_pad.store(true);
    auto* body = document->GetElementById("tools-body");
    auto* tools = document->GetElementById("tools");
    if (!body || !tools) {
        usb_panel = nullptr;
        return 1;
    }
    if (auto* home = document->GetElementById("home"))
        home->SetClass("hidden", true);
    if (auto* stage = document->GetElementById("stage"))
        stage->SetClass("wide-page", true);
    tools->SetClass("hidden", false);
    if (auto* heading = document->GetElementById("heading"))
        heading->SetInnerRML("USB Transfer");
    const auto wake = [type = worker.event_type()] { wake_shell(type); };
    int status = 0;
    while (!panel.done() && !model.quit) {
        drain_pads(&pads, &worker);
        if (!Backend::ProcessEvents(context, on_key, false))
            break; // The session reaper covers loss of the rendering process.
        drain_pads(&pads, &worker);
        if (panel.pump(SDL_GetTicks(), wake))
            dirty = true;
        if (panel.done())
            break;
        if (dirty) {
            body->SetInnerRML(panel.markup());
            std::string primary_key;
            std::string primary;
            std::string back_label;
            panel.prompts(&primary_key, &primary, &back_label);
            auto hint = [&](const char* id, const std::string& key, const std::string& label) {
                if (Rml::Element* element = document->GetElementById(id)) {
                    if (key.empty())
                        element->SetInnerRML("");
                    else
                        element->SetInnerRML("<span class=\"key\">" + rml_text(key) + "</span> " + rml_text(label));
                }
            };
            hint("hint-primary", primary_key, primary);
            hint("hint-back", "B", back_label);
            hint("hint-menu", "", "");
            dirty = false;
#ifdef ZLYME_UI_HOST_TEST
            usb_painted_at = SDL_GetTicks();
#endif
        }
        context->Update();
        Backend::BeginFrame();
        context->Render();
        std::string err;
        bool captured = false;
#ifdef ZLYME_UI_HOST_TEST
        if (!host_shot_path.empty() && SDL_GetTicks() - usb_painted_at >= 150) {
            if (!(present(true, host_shot_path, &captured, &err) && captured)) {
                status = 1;
                break;
            }
            host_shot_path.clear();
        } else
#endif
        if (!present(false, {}, &captured, &err)) {
            status = 1;
            break;
        }
#ifdef ZLYME_UI_HOST_TEST
        if (!drive_script()) {
            status = 1;
            break;
        }
#endif
        const auto deadline = panel.deadline();
        const auto now = SDL_GetTicks();
        int wait = deadline ? (*deadline > now ? static_cast<int>(*deadline - now) : 0) : -1;
#ifdef ZLYME_UI_HOST_TEST
        if (std::getenv("ZLYME_UI_SCRIPT") != nullptr && (wait < 0 || wait > 50))
            wait = 50;
#endif
        if (worker.event_type() == 0 && (wait < 0 || wait > 50))
            wait = 50;
        if (!panel.done() && !model.quit && wait != 0)
            SDL_WaitEventTimeout(nullptr, wait);
    }
    usb_panel = nullptr;
    return status;
}

int shell_main(int argc, char** argv) {
    bool demo = false;
    bool usb = false;
    std::string screenshot;
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--shell")
            continue;
        if (arg == "--demo") {
            demo = true;
            continue;
        }
        if (arg == "--usb-transfer") {
            usb = true;
            continue;
        }
        if (arg == "--screenshot") {
            if (i + 1 >= argc)
                return 2;
            screenshot = argv[++i];
            continue;
        }
        std::cerr << "usage: zlyme-ui --shell [--demo | --usb-transfer] [--screenshot PATH]\n";
        return 2;
    }
    if (usb) {
#ifndef ZLYME_UI_HOST_TEST
        // The helper's existing reaper watches this PAK group leader.
        if (getpgrp() != getpid() || !usb_transfer_available())
            return 1;
#endif
        if (prctl(PR_SET_NAME, "zlyme-usb-ui", 0, 0, 0) != 0)
            return 1;
    }
    if (const char* driver = std::getenv("ZLYME_UI_RENDER_DRIVER"))
        SDL_SetHint(SDL_HINT_RENDER_DRIVER, driver);
    else
        SDL_SetHint(SDL_HINT_RENDER_DRIVER, "opengles2");
    int view_w = 640;
    int view_h = 480;
#ifdef ZLYME_UI_HOST_TEST
    if (const char* w = std::getenv("ZLYME_UI_ROOT_WIDTH"))
        view_w = std::atoi(w) > 0 ? std::atoi(w) : view_w;
    if (const char* h = std::getenv("ZLYME_UI_ROOT_HEIGHT"))
        view_h = std::atoi(h) > 0 ? std::atoi(h) : view_h;
#endif
    if (!Backend::Initialize("Zlyme", view_w, view_h, false)) {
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
    {
        const std::string tool = status_tool("zlyme-brightness");
        const char* args[] = {tool.c_str(), "unblank", nullptr};
        const CommandResult started = run_bounded(args, 1500, 64);
        if (!started.finished || started.status != 0) {
            idle_blank.phase = IdlePhase::Failed;
            idle_blank.wake_requested = true;
        }
    }
    clear_idle_suspend_request();
    if (!usb) {
        start_watch(&worker);
        start_osd_watch(&worker);
    }
    int status = 0;
    bool rml = false;
    FilesystemInterface filesystem(Backend::GetSystemInterface());
    ThemeFiles theme_files(theme_dir(), theme_dir());
    Rml::SetSystemInterface(&filesystem);
    Rml::SetFileInterface(&theme_files.interface());
    Rml::SetRenderInterface(Backend::GetRenderInterface());
    if (!Rml::Initialise()) {
        std::cerr << "zlyme-ui: RmlUi init failed\n";
        status = 1;
    } else {
        rml = true;
    }
    bool atkinson_family = false, dejavu_family = false;
    std::string override_family;
    if (rml) {
        const char* font_env = nullptr;
#ifdef ZLYME_UI_HOST_TEST
        font_env = std::getenv("ZLYME_UI_FONT");
#endif
        if (font_env != nullptr && font_env[0] != '\0') {
            if (!Rml::LoadFontFace(font_env))
                std::cerr << "zlyme-ui: font was not loaded\n";
            else
                override_family = ttf_family(font_env);
        }
        {
            atkinson_family = Rml::LoadFontFace(theme_dir() + "/AtkinsonHyperlegible-Regular.ttf");
            const bool bold = Rml::LoadFontFace(theme_dir() + "/AtkinsonHyperlegible-Bold.ttf");
            if (!atkinson_family || !bold)
                std::cerr << "zlyme-ui: Atkinson Hyperlegible was not loaded\n";
            // Atkinson does not cover every Shapes prompt.
            dejavu_family = Rml::LoadFontFace(theme_dir() + "/DejaVuSans.ttf", true);
            // RmlUi does not synthesize a weight. Font style needs the bold face.
            if (!Rml::LoadFontFace(theme_dir() + "/DejaVuSans-Bold.ttf"))
                std::cerr << "zlyme-ui: DejaVu Sans Bold was not loaded\n";
        }
    }
    Rml::Context* context = nullptr;
    if (status == 0) {
        context = Rml::CreateContext("shell", Rml::Vector2i(view_w, view_h));
        if (context == nullptr) {
            std::cerr << "zlyme-ui: context failed\n";
            status = 1;
        }
    }
    Rml::ElementDocument* document = nullptr;
    std::string installed_themes = kInstalledThemeRoot;
    std::string appearance_file = kAppearancePath;
#ifdef ZLYME_UI_HOST_TEST
    if (const auto* path = std::getenv("ZLYME_UI_INSTALLED_THEMES"))
        installed_themes = path;
    if (const auto* path = std::getenv("ZLYME_UI_APPEARANCE"))
        appearance_file = path;
#endif
    AppearancePanel appearance(theme_dir(), installed_themes, appearance_file,
                               atkinson_family, dejavu_family, override_family);
    std::string loaded_theme_root = theme_dir();
    if (status == 0) {
        if (!appearance.load()) {
            std::cerr << "zlyme-ui: default theme failed: " << appearance.message() << '\n';
            status = 1;
        } else {
            loaded_theme_root = appearance.theme().root().empty() ? theme_dir() : appearance.theme().root();
            theme_files.set_active(loaded_theme_root);
            const std::string path = loaded_theme_root + "/shell.rml";
            document = context->LoadDocument(path);
#ifdef ZLYME_UI_HOST_TEST
            host_document = document;
#endif
            if (document == nullptr) {
                theme_files.set_active(theme_dir());
                loaded_theme_root = theme_dir();
                document = context->LoadDocument(theme_dir() + "/shell.rml");
#ifdef ZLYME_UI_HOST_TEST
                host_document = document;
#endif
            }
        }
        if (document == nullptr) {
            std::cerr << "zlyme-ui: document failed\n";
            status = 1;
        } else if (status == 0) {
            appearance_panel = &appearance;
            appearance.paint(*document);
            document->Show();
#ifdef ZLYME_UI_HOST_TEST
            if (view_w != 640 || view_h != 480) {
                document->SetProperty("width", std::to_string(view_w) + "px");
                document->SetProperty("height", std::to_string(view_h) + "px");
                if (Rml::Element* shell = document->GetElementById("shell")) {
                    shell->SetProperty("width", std::to_string(view_w) + "px");
                    shell->SetProperty("height", std::to_string(view_h) + "px");
                }
            }
#endif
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
            const char* error_env = std::getenv("ZLYME_UI_ERROR");
            const std::string error_path =
                (error_env != nullptr && error_env[0] != '\0') ? error_env : "/run/zlyme/ui-error";
            session_error_text = zlyme::take_session_error(error_path);
            if (session_error_text == "Game could not start") {
                std::ifstream returned(path);
                std::string line;
                std::string kind;
                std::string exe;
                while (std::getline(returned, line)) {
                    if (line.compare(0, 5, "kind=") == 0)
                        kind = line.substr(5);
                    else if (line.compare(0, 4, "exe=") == 0)
                        exe = line.substr(4);
                }
                if (kind == "tool")
                    session_error_text = tool_name(exe) + " could not start";
            }
        }
    }
    std::uint64_t last_visual_change = 0;
    bool software_ready_published = false;
    if (usb && status == 0)
        status = usb_display(context, document, pads, worker);
    if (!usb) {
        start_prefs();
        seed_osd();
    }
    if (status == 0 && !usb) {
        while (!model.quit) {
            frame_painted = false;
            take_library();
            take_playlist();
            take_controllers();
            take_about();
            take_controller_action();
            take_game_delete();
            take_storage_action();
            if (appearance.pump()) {
                const std::string next_root = appearance.theme().root().empty() ? theme_dir() : appearance.theme().root();
                if (next_root != loaded_theme_root) {
                    if (document)
                        document->Close();
                    theme_files.set_active(next_root);
                    document = context->LoadDocument(next_root + "/shell.rml");
                    if (document == nullptr) {
                        theme_files.set_active(theme_dir());
                        loaded_theme_root = theme_dir();
                        document = context->LoadDocument(theme_dir() + "/shell.rml");
                    } else
                        loaded_theme_root = next_root;
#ifdef ZLYME_UI_HOST_TEST
                    host_document = document;
#endif
                    if (document)
                        document->Show();
                }
                dirty = true;
            }
            if (model.screen == Screen::About)
                request_about(&worker);
            if (model.screen == Screen::ControllerValues) {
                if (!controllers_visit)
                    controllers_ready = false;
                request_controllers(&worker);
            }
            controllers_visit = model.screen == Screen::ControllerValues;
            if (model.screen == Screen::ControllerTool || model.screen == Screen::ControllerValues ||
                controller_panel.busy()) {
                bool present = false;
                bool malformed = false;
                int lx = 0, ly = 0, rx = 0, ry = 0;
#ifdef ZLYME_UI_HOST_TEST
                if (const char* out = std::getenv("ZLYME_STICK_OUT")) {
#else
                if (false) {
                    const char* out = nullptr;
#endif
                    std::ifstream in(out);
                    std::string line;
                    if (std::getline(in, line)) {
                        char extra = 0;
                        if (std::sscanf(line.c_str(), "LX=%d LY=%d RX=%d RY=%d%c", &lx, &ly, &rx, &ry, &extra) == 4)
                            present = true;
                        else
                            malformed = true;
                    }
                } else {
                    int matches = 0;
                    for (const OpenPad& pad : pads) {
                        if (pad.pad == nullptr)
                            continue;
                        const char* path = SDL_GetGamepadPath(pad.pad);
                        if (path == nullptr)
                            continue;
                        const char* base = std::strrchr(path, '/');
                        base = base == nullptr ? path : base + 1;
                        if (std::strncmp(base, "event", 5) != 0)
                            continue;
                        const int fd = open(path, O_RDONLY | O_NONBLOCK);
                        if (fd < 0)
                            continue;
                        char sys[320];
                        char link[512];
                        std::snprintf(sys, sizeof(sys), "/sys/class/input/%s", base);
                        const ssize_t n = readlink(sys, link, sizeof(link) - 1);
                        struct input_id id {};
                        char pad_name[256] = {};
                        const bool identified = n >= 0 &&
                                                ioctl(fd, EVIOCGNAME(sizeof(pad_name) - 1), pad_name) >= 0 &&
                                                ioctl(fd, EVIOCGID, &id) >= 0;
                        close(fd);
                        if (!identified)
                            continue;
                        link[n] = '\0';
                        if (std::strstr(link, "/devices/virtual/") == nullptr ||
                            std::strcmp(pad_name, "Microsoft X-Box 360 pad") != 0 || id.bustype != BUS_USB ||
                            id.vendor != 0x045e || id.product != 0x028e || id.version != 0x0001)
                            continue;
                        lx = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTX);
                        ly = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTY);
                        rx = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_RIGHTX);
                        ry = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_RIGHTY);
                        ++matches;
                    }
                    present = matches == 1;
                    if (matches != 1)
                        controllers_final = matches == 0 ? "unavailable" : "ambiguous";
                }
                controller_panel.set_output(present, lx, ly, rx, ry, malformed);
                if (malformed)
                    controllers_final = "malformed";
                else if (present) {
                    controllers_lx = lx;
                    controllers_ly = ly;
                    controllers_rx = rx;
                    controllers_ry = ry;
                    controllers_final = "present";
                }
                else if (controllers_final != "ambiguous")
                    controllers_final = "unavailable";
                if (controller_panel.pump([type = worker.event_type()] { wake_shell(type); }))
                    dirty = true;
            }
            if (controller_panel.active() && model.screen != Screen::ControllerTool &&
                !(model.screen == Screen::Quick && model.quick_from == Screen::ControllerTool)) {
                controller_panel.leave();
            }
            if (model.screen == Screen::Storage && storage_format_open && !storage_format_ready &&
                storage_action_state == nullptr)
                request_format_list(&worker);
            if (hud_until != 0 && SDL_GetTicks() >= hud_until) {
                hud_until = 0;
                hud_kind.clear();
                dirty = true;
            }
            if (model.screen == Screen::Details) {
                GameRow copy;
                std::string key;
                bool have = false;
                {
                    std::lock_guard<std::mutex> lock(library_mu);
                    if (const GameRow* game = selected_game()) {
                        copy = *game;
                        key = current_playlist_key_locked(*game);
                        have = true;
                    }
                }
                if (have)
                    request_playlist(&worker, copy, key);
            }
            if (quick_dirty.exchange(false)) {
                dirty = true;
                if (!quick_running.load() && !quick_reading.load() && !quick_press_pending.load())
                    quick_expect.store(false);
                // Quick Menu sliders keep their own row result. Hardware keys
                // publish /run/zlyme/osd, and that HUD stays outside Quick Menu.
                if (hud_adjust_row >= 0 && !quick_running.load() && !quick_reading.load())
                    hud_adjust_row = -1;
            }
            if (prefs_dirty.exchange(false))
                dirty = true;
            dispatch_quick_press();
            start_deferred_pico();
            if (pico_dirty.exchange(false)) {
                dirty = true;
                if (!pico_probe.running.load())
                    pico_expect.store(false);
            }
            if (library_refresh.exchange(false)) {
                library_retry = true;
                drop_questions();
                storage_pm_ready = false;
            }
            sync_lists();
            drain_pads(&pads, &worker);
            take_osd();
            sample_stick(&pads, &worker);
            if (!Backend::ProcessEvents(context, on_key, false))
                break;
            drain_pads(&pads, &worker);
            take_osd();
            sample_stick(&pads, &worker);
            if (idle_blank.suppress_until_release) {
                bool held = false;
                for (const OpenPad& pad : pads) {
                    if (pad.pad == nullptr)
                        continue;
                    const int ax = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTX);
                    const int ay = SDL_GetGamepadAxis(pad.pad, SDL_GAMEPAD_AXIS_LEFTY);
                    if (SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_SOUTH) ||
                        SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_EAST) ||
                        SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_UP) ||
                        SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_DOWN) ||
                        SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_LEFT) ||
                        SDL_GetGamepadButton(pad.pad, SDL_GAMEPAD_BUTTON_DPAD_RIGHT) ||
                        zlyme::stick_abs(ax) >= zlyme::kStickRelease ||
                        zlyme::stick_abs(ay) >= zlyme::kStickRelease)
                        held = true;
                }
                if (!held)
                    idle_blank.suppress_until_release = false;
            }
            idle_event_type = worker.event_type();
            apply_idle_unblank();
            apply_idle_blank();
            request_idle_suspend(settings_panel.working() || game_delete != nullptr || storage_action_state != nullptr ||
                                 (overlays_panel != nullptr && overlays_panel->busy()));
            if (model.screen != Screen::About)
                leave_about();
            if (in_settings_session())
                capture_settings_boot();
            else {
                settings_boot_captured = false;
                settings_restart_ask = false;
            }
            if (model.screen != Screen::Storage)
                storage_pm_ready = false;
            // Leaving the page or opening Quick Menu withdraws its question.
            if (model.screen != asked_screen) {
                asked_screen = model.screen;
                drop_questions();
                if (appearance_panel)
                    appearance_panel->drop_question();
            }
            if (!in_settings_session() || model.screen == Screen::SettingsPage) {
                storage_folders_open = false;
                storage_format_open = false;
                storage_select({});
                if (storage_action_state == nullptr)
                    storage_help.clear();
            }
            const bool keep_settings =
                model.screen == Screen::SettingsPage || model.screen == Screen::Controllers ||
                model.screen == Screen::Storage || model.screen == Screen::ControllerValues ||
                model.screen == Screen::ControllerTool ||
                (model.screen == Screen::Quick &&
                 (model.quick_from == Screen::SettingsPage || model.quick_from == Screen::Controllers ||
                  model.quick_from == Screen::Storage || model.quick_from == Screen::ControllerValues ||
                  model.quick_from == Screen::ControllerTool));
            if (model.screen == Screen::SettingsPage)
                settings_panel.enter(model.settings_page);
            else if (!keep_settings)
                settings_panel.leave();
            if (overlays_panel != nullptr && overlays_panel->done() && model.screen != Screen::Overlays) {
                overlays_panel = nullptr;
                dirty = true;
            }
            if (model.screen == Screen::Overlays) {
                if (overlays_panel == nullptr) {
                    static OverlaysPanel panel;
                    overlays_panel = &panel;
                    overlays_panel->open([type = worker.event_type()] { wake_shell(type); });
                    dirty = true;
                } else if (overlays_panel->pump([type = worker.event_type()] { wake_shell(type); }))
                    dirty = true;
                if (overlays_panel != nullptr && overlays_panel->done()) {
                    overlays_panel = nullptr;
                    model.screen = Screen::Tools;
                    dirty = true;
                }
            }
            if (settings_panel.pump([type = worker.event_type()] { wake_shell(type); })) {
                idle_prefs_loaded = false;
                // The timezone owner replaces /etc/localtime. localtime_r
                // alone does not refresh glibc's cached zone.
                tzset();
                settings_jump();
                dirty = true;
            }
            remember_selection();
            const bool in_lists = model.screen == Screen::Library || model.screen == Screen::Games ||
                                  model.screen == Screen::Details || model.screen == Screen::Collections ||
                                  model.screen == Screen::Collection || model.screen == Screen::Search;
            if (return_pending)
                request_library(&worker, true);
            else if (in_lists)
                request_library(&worker, !library_visit || library_retry);
            else if ((model.screen == Screen::Quick || model.screen == Screen::Settings ||
                       model.screen == Screen::Appearance || model.screen == Screen::About ||
                       model.screen == Screen::Storage) &&
                      (library_retry || (model.screen == Screen::Storage && !library_ready)))
                request_library(&worker, true);
            library_visit = in_lists;
            const bool library_current = sync_lists();
            if (in_lists && library_current != library_painted) {
                dirty = true;
                library_painted = library_current;
            } else if (!in_lists) {
                library_painted = false;
            }
            const std::string face = current_clock();
            if (face != clock_shown) {
                clock_shown = face;
                rail_dirty = true;
            }
            StatusQuery query;
            if (worker.take(&query)) {
                if (query.gauges) {
                    note_status(&model, query.volume, query.volume_ok, query.brightness, query.brightness_ok);
                    dirty = true;
                }
                const bool same = rail_view.seen && rail_view.wifi == query.wifi &&
                                  rail_view.bluetooth == query.bluetooth &&
                                  rail_view.battery_known == query.battery_known &&
                                  rail_view.battery == query.battery && rail_view.charging == query.charging;
                rail_view.wifi = query.wifi;
                rail_view.bluetooth = query.bluetooth;
                rail_view.battery_known = query.battery_known;
                rail_view.battery = query.battery;
                rail_view.charging = query.charging;
                rail_view.seen = true;
                if (!same)
                    rail_dirty = true;
#ifdef ZLYME_UI_HOST_TEST
                rail_builds_prev = rail_builds_now;
                rail_builds_now = list_builds;
                rail_applies += 1;
#endif
            }
            if (model.quit)
                break;
            if (dirty && document != nullptr) {
                show_screen(document);
                last_visual_change = SDL_GetTicks();
                dirty = false;
                rail_dirty = false;
            } else if (rail_dirty && document != nullptr) {
                paint_rail(document);
                rail_dirty = false;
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
            const bool capture_stable = SDL_GetTicks() - last_visual_change >= 150;
            const bool pad_library = demo && pad_input && !browse_input;
            const bool want_shot = capture_stable && ((demo && settled) || list_shot || pad_library) &&
                                   !screenshot.empty() && !shot;
            bool frame_ok;
#ifdef ZLYME_UI_HOST_TEST
            if (!host_box_path.empty()) {
                if (!write_boxes(document, host_box_path)) {
                    std::cerr << "zlyme-ui: boxes were not written\n";
                    status = 1;
                    break;
                }
                host_box_path.clear();
            }
            if (capture_stable && !host_markup_path.empty()) {
                std::ofstream markup(host_markup_path);
                if (!markup || document == nullptr) {
                    std::cerr << "zlyme-ui: markup was not written\n";
                    status = 1;
                    break;
                }
                markup << document->GetInnerRML();
                host_markup_path.clear();
            }
            if (capture_stable && !host_shot_path.empty()) {
                bool captured = false;
                frame_ok = present(true, host_shot_path, &captured, &err) && captured;
                if (frame_ok)
                    host_shot_path.clear();
                else {
                    std::cerr << "zlyme-ui: " << (err.empty() ? "screenshot was not written" : err) << '\n';
                    status = 1;
                    break;
                }
            } else
#endif
#ifdef ZLYME_UI_HOST_TEST
            if (const char* probe = std::getenv("ZLYME_UI_PROBE")) {
                if (probe[0] != '\0') {
                    if (FILE* out = std::fopen(probe, "w")) {
                        std::fprintf(out, "screen=%s row=%d err=%d job=%s\n", screen_name(), model.row,
                                     session_error_text.empty() ? 0 : 1,
                                     controller_action_state != nullptr ? "pending" : "idle");
                        std::fclose(out);
                    }
                }
            }
#endif
                frame_ok = present(want_shot, screenshot, &shot, &err);
            if (!frame_ok) {
                std::cerr << "zlyme-ui: " << err << '\n';
                status = 1;
                break;
            }
            if (!software_ready_published) {
#ifdef ZLYME_UI_HOST_TEST
                const char* ready_path = std::getenv("ZLYME_FRONTEND_READY");
                if (ready_path != nullptr && ready_path[0] != '\0' &&
                    zlyme_publish_software_ready(ready_path, "/usr/bin/zlyme-ui"))
                    software_ready_published = true;
#else
                const char* ready_path = std::getenv("ZLYME_FRONTEND_READY");
                if (ready_path == nullptr || ready_path[0] == '\0')
                    ready_path = "/run/zlyme/frontend-ready";
                if (zlyme_publish_software_ready(ready_path, "/usr/bin/zlyme-ui"))
                    software_ready_published = true;
#endif
            }
            if (demo && (settled || library_finished || (pad_input && !browse_input && shot)) &&
                (screenshot.empty() || shot))
                model.quit = true;
            std::ostringstream screen_log;
            screen_log << "zlyme-ui: screen " << screen_name();
            if (model.screen == Screen::Library || model.screen == Screen::Games) {
                screen_log << " rows=" << model.list_count << " row=" << model.row << " window=" << model.window;
                if (frame_painted)
                    screen_log << " painted=" << frame_nodes;
                else
                    screen_log << " painted=stale";
            }
            if (model.screen == Screen::Status) {
                screen_log << " volume=" << (model.status.volume_state == Reading::Ready
                                                 ? std::to_string(model.status.volume)
                                                 : (model.status.volume_state == Reading::Missing ? "unavailable" : "pending"));
                screen_log << " brightness=" << (model.status.brightness_state == Reading::Ready
                                                     ? std::to_string(model.status.brightness)
                                                     : (model.status.brightness_state == Reading::Missing ? "unavailable" : "pending"));
            }
#ifdef ZLYME_UI_HOST_TEST
            std::cerr << screen_log.str() << script_trace() << '\n';
#else
            static std::string last_screen_log;
            if (screen_log.str() != last_screen_log) {
                last_screen_log = screen_log.str();
                std::cerr << last_screen_log << '\n';
            }
#endif
            if (!presented) {
                presented = true;
                accept_pad.store(true);
                if (!demo)
                    haptic_thread = std::thread(haptic_pulse);
            }
#ifdef ZLYME_UI_HOST_TEST
            if (!drive_script()) {
                status = 1;
                model.quit = true;
            }
#endif
            if (demo && presented && !demo_sent) {
                demo_sent = true;
                if (!library_input && !scroll_input && !browse_input) {
                    model.screen = Screen::Status;
                    model.focus = Focus::Content;
                    model.status = begin_pending(nullptr);
                    model.status_reads += 1;
                    dirty = true;
                    if (pad_input)
                        push_pad(SDL_GAMEPAD_BUTTON_SOUTH);
                } else if (browse_input) {
                    if (model.screen != Screen::Library)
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
            Deadline deadline = next_deadline(context->GetNextUpdateDelay(), start);
            const std::uint64_t minute = minute_wake(start);
            if (minute != 0 && (!deadline || minute < *deadline))
                deadline = minute;
            if (hud_until != 0 && (!deadline || hud_until < *deadline))
                deadline = hud_until;
            if (idle_blank.timeout_s > 0 && idle_blank.phase == IdlePhase::Active && idle_blank.last_input != 0) {
                const std::uint64_t idle_at =
                    static_cast<std::uint64_t>(idle_blank.last_input) +
                    static_cast<std::uint64_t>(idle_blank.timeout_s) * 1000u;
                if (!deadline || idle_at < *deadline)
                    deadline = idle_at;
            }
            // A request that is written waits for the power owner. One that is held
            // back by running work is tried again once a second, not in a tight loop.
            if (idle_suspend_timeout_s > 0 && !idle_suspend_requested && idle_blank.phase == IdlePhase::Blanked &&
                idle_blank.blanked_at != 0) {
                const std::uint64_t suspend_at =
                    std::max(static_cast<std::uint64_t>(idle_blank.blanked_at) +
                                 static_cast<std::uint64_t>(idle_suspend_timeout_s) * 1000u,
                             start + 1000u);
                if (!deadline || suspend_at < *deadline)
                    deadline = suspend_at;
            }
            int wait = wait_ms(deadline, static_cast<std::uint64_t>(SDL_GetTicks()));
            const bool scan_ready = scan_state != nullptr && scan_state->done.load();
            // Event type 0 cannot wake the wait. A minute deadline must not
            // hide that poll, or a scan that finished without an event.
            const bool playlist_ready_wait = playlist_state != nullptr || playlist_obsolete_state != nullptr;
            const bool controllers_wait = controllers_state != nullptr || controller_action_state != nullptr ||
                                          storage_action_state != nullptr || about_state != nullptr ||
                                          model.screen == Screen::ControllerTool;
            const bool poll = worker.event_type() == 0 || worker.busy() || library_scanning.load() ||
                              library_refresh.load() || scan_ready || playlist_ready_wait || controllers_wait ||
                              quick_expect.load() || pico_expect.load() ||
                              stick_nav.held != zlyme::StickAction::None ||
                              dpad_nav.held != zlyme::StickAction::None;
            if (poll && (wait < 0 || wait > 50))
                wait = 50;
            if (model.screen == Screen::ControllerTool && (wait < 0 || wait > 80))
                wait = 80;
            if (!osd_watch_live && (wait < 0 || wait > 100))
                wait = 100;
#ifdef ZLYME_UI_HOST_TEST
            if (std::getenv("ZLYME_UI_SCRIPT") != nullptr && (wait < 0 || wait > 50))
                wait = 50;
            if (host_stick_present && (wait < 0 || wait > 50))
                wait = 50;
            if (host_dpad_present && (wait < 0 || wait > 50))
                wait = 50;
#endif
            if (demo && !shot && !screenshot.empty() && (wait < 0 || wait > 50))
                wait = 50;
            if (demo && pad_input && !browse_input && (wait < 0 || wait > 50))
                wait = 50;
#ifdef ZLYME_UI_HOST_TEST
            if ((!host_shot_path.empty() || !host_box_path.empty() || !host_markup_path.empty()) &&
                (wait < 0 || wait > 50))
                wait = 50;
#endif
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
#ifdef ZLYME_UI_HOST_TEST
    // The host script exits here so a failed image load cannot wedge
    // static teardown. This does not run worker.stop(), the library
    // watch, or Rml::Shutdown. Production shutdown is the path below.
    stop_prefs();
    appearance.stop();
    std::cerr << "zlyme-ui: shell exit status " << status << "\n";
    std::cerr.flush();
    _exit(status);
#endif
    shutdown_idle_thread();
    stop_prefs();
    appearance.stop();
    appearance_panel = nullptr;
    stop_osd_watch();
    stop_watch();
    stop_library();
    stop_pico();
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
