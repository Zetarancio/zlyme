#include "os_status.h"

#include <SDL3/SDL.h>

#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdlib>
#include <mutex>
#include <thread>

namespace zlyme {
namespace {

constexpr int kTimeoutMs = 1500;
constexpr int kMaxBytes = 64;

int rail_interval_ms() {
#ifdef ZLYME_UI_HOST_TEST
    const char* env = std::getenv("ZLYME_UI_STATUS_INTERVAL_MS");
#else
    const char* env = nullptr;
#endif
    if (env == nullptr || env[0] == '\0')
        return 10000;
    int value = 0;
    for (const char* p = env; *p != '\0'; ++p) {
        if (*p < '0' || *p > '9')
            return 10000;
        value = value * 10 + (*p - '0');
        if (value > 60000)
            return 60000;
    }
    if (value < 50)
        return 10000;
    return value;
}

}  // namespace

static CommandResult run_command(const char* const* args, int timeout_ms, int max_bytes,
                                 std::atomic<bool>* cancel, const std::string* stdin_bytes,
                                 bool finish_started, bool graceful_cancel, bool with_errors) {
    CommandResult result;
    if (args == nullptr || args[0] == nullptr || (!finish_started && timeout_ms < 1) || max_bytes < 1)
        return result;
    const SDL_PropertiesID how = SDL_CreateProperties();
    if (how == 0)
        return result;
    SDL_SetPointerProperty(how, SDL_PROP_PROCESS_CREATE_ARGS_POINTER, const_cast<const char**>(args));
    SDL_SetNumberProperty(how, SDL_PROP_PROCESS_CREATE_STDIN_NUMBER, SDL_PROCESS_STDIO_APP);
    SDL_SetNumberProperty(how, SDL_PROP_PROCESS_CREATE_STDOUT_NUMBER, SDL_PROCESS_STDIO_APP);
    SDL_SetBooleanProperty(how, SDL_PROP_PROCESS_CREATE_STDERR_TO_STDOUT_BOOLEAN, with_errors);
    SDL_Process* process = SDL_CreateProcessWithProperties(how);
    SDL_DestroyProperties(how);
    if (process == nullptr)
        return result;
    result.started = true;
    if (stdin_bytes != nullptr) {
        SDL_IOStream* input = SDL_GetProcessInput(process);
        if (input == nullptr) {
            result.io_error = true;
            SDL_KillProcess(process, true);
            SDL_DestroyProcess(process);
            return result;
        }
        std::size_t wrote = 0;
        while (wrote < stdin_bytes->size()) {
            const size_t n = SDL_WriteIO(input, stdin_bytes->data() + wrote, stdin_bytes->size() - wrote);
            if (n == 0) {
                result.io_error = true;
                break;
            }
            wrote += n;
        }
        if (!SDL_FlushIO(input))
            result.io_error = true;
        SDL_CloseIO(input);
        if (result.io_error) {
            SDL_KillProcess(process, true);
            SDL_DestroyProcess(process);
            return result;
        }
    }
    SDL_IOStream* output = SDL_GetProcessOutput(process);
    const auto start = std::chrono::steady_clock::now();
    bool exited = false;
    int code = -1;
    bool saw_eof = output == nullptr;
    auto take_output = [&] {
        if (output == nullptr || saw_eof)
            return false;
        char buf[64];
        const bool at_cap = static_cast<int>(result.output.size()) >= max_bytes;
        const size_t want = at_cap ? 1 : static_cast<size_t>(max_bytes - static_cast<int>(result.output.size()));
        const size_t got = SDL_ReadIO(output, buf, want > sizeof buf ? sizeof buf : want);
        if (got == 0) {
            const SDL_IOStatus io = SDL_GetIOStatus(output);
            if (io == SDL_IO_STATUS_EOF)
                saw_eof = true;
            else if (io == SDL_IO_STATUS_ERROR)
                result.io_error = true;
            return false;
        }
        if (at_cap) {
            result.truncated = true;
            return true;
        }
        const size_t room = static_cast<size_t>(max_bytes - static_cast<int>(result.output.size()));
        if (got > room) {
            result.output.append(buf, room);
            result.truncated = true;
        } else {
            result.output.append(buf, got);
        }
        return true;
    };
    auto expired = [&] {
        if (finish_started)
            return false;
        const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                                 std::chrono::steady_clock::now() - start)
                                 .count();
        return elapsed >= timeout_ms || (cancel != nullptr && cancel->load());
    };
    while (!exited && !expired()) {
        take_output();
        exited = SDL_WaitProcess(process, false, &code);
        if (exited)
            break;
        if (expired())
            break;
        SDL_Delay(10);
    }
    if (!exited) {
        const bool term_first = graceful_cancel && cancel != nullptr && cancel->load();
        if (term_first) {
            if (!SDL_KillProcess(process, false))
                result.kill_failed = true;
            const auto grace_until = std::chrono::steady_clock::now() + std::chrono::milliseconds(8000);
            while (!exited && std::chrono::steady_clock::now() < grace_until) {
                take_output();
                if (SDL_WaitProcess(process, false, &code)) {
                    exited = true;
                    break;
                }
                SDL_Delay(10);
            }
        }
        if (!exited) {
            if (!SDL_KillProcess(process, true))
                result.kill_failed = true;
            result.killed = true;
            for (int i = 0; i < 32 && !saw_eof && !result.io_error; ++i) {
                if (!take_output())
                    break;
            }
            // SIGKILL needs a moment to become waitable. A failed kill
            // does not wait. Two hundred milliseconds is the reap bound.
            const auto reap_until = std::chrono::steady_clock::now() +
                                    std::chrono::milliseconds(result.kill_failed ? 0 : 200);
            while (!exited) {
                if (SDL_WaitProcess(process, false, &code)) {
                    exited = true;
                    break;
                }
                if (std::chrono::steady_clock::now() >= reap_until) {
                    result.wait_failed = true;
                    break;
                }
                SDL_Delay(10);
            }
        }
    }
    if (exited && !result.killed) {
        int reads = 0;
        // A helper that has already written its result, before a cancel or in
        // answer to it, must still have that stdout collected. Queue
        // publication is one such result.
        while (reads < 1000 && take_output())
            reads += 1;
    }
    result.finished = true;
    result.status = code;
    SDL_DestroyProcess(process);
    return result;
}

CommandResult run_bounded(const char* const* args, int timeout_ms, int max_bytes,
                          std::atomic<bool>* cancel, const std::string* stdin_bytes,
                          bool graceful_cancel) {
    return run_command(args, timeout_ms, max_bytes, cancel, stdin_bytes, false, graceful_cancel, false);
}

CommandResult run_to_completion(const char* const* args, int max_bytes, bool with_errors) {
    return run_command(args, 0, max_bytes, nullptr, nullptr, true, false, with_errors);
}

std::string status_tool(const char* name) {
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    if (root != nullptr && root[0] != '\0')
        return std::string(root) + "/" + name;
    return std::string("/usr/sbin/") + name;
}

struct StatusWorker::Impl {
    std::mutex mu;
    std::condition_variable cv;
    std::atomic<bool> stop{false};
    bool requested = false;
    bool ready = false;
    bool running = false;
    std::uint64_t generation = 0;
    StatusQuery query;
    std::thread thread;
    std::uint32_t event_type = 0;
};

StatusWorker::StatusWorker() : impl_(new Impl) {
    const Uint32 registered = SDL_RegisterEvents(1);
    impl_->event_type = registered;
    event_type_ = registered;
    impl_->thread = std::thread([this] {
        const int interval = rail_interval_ms();
        bool first = true;
        auto read_link = [this](const char* tool, const char* verb, const char* key) {
            const std::string bin = status_tool(tool);
            const char* args[] = {bin.c_str(), verb, nullptr};
            const CommandResult result = run_bounded(args, kTimeoutMs, 512, &impl_->stop);
            if (!result.finished || result.killed || result.truncated || result.io_error ||
                result.kill_failed || result.wait_failed || result.status != 0)
                return LinkState::Unknown;
            return parse_link_line(result.output, key);
        };
        for (;;) {
            bool gauges = false;
            std::uint64_t generation = 0;
            {
                std::unique_lock<std::mutex> lock(impl_->mu);
                if (!first) {
                    impl_->cv.wait_for(lock, std::chrono::milliseconds(interval),
                                       [this] { return impl_->stop.load() || impl_->requested; });
                }
                first = false;
                if (impl_->stop.load())
                    return;
                gauges = impl_->requested;
                impl_->requested = false;
                impl_->running = true;
                generation = impl_->generation;
            }
            StatusQuery query;
            query.generation = generation;
            if (gauges) {
                const std::string volume_bin = status_tool("zlyme-audio");
                const std::string bright_bin = status_tool("zlyme-brightness");
                const char* volume_args[] = {volume_bin.c_str(), "getSystemVolume", nullptr};
                const char* bright_args[] = {bright_bin.c_str(), "get", nullptr};
                const CommandResult volume = run_bounded(volume_args, kTimeoutMs, kMaxBytes, &impl_->stop);
                const CommandResult bright = run_bounded(bright_args, kTimeoutMs, kMaxBytes, &impl_->stop);
                const int volume_value = [&] {
                    int parsed = -1;
                    return parse_tool_number(volume, 100, &parsed) ? parsed : -1;
                }();
                const int bright_value = [&] {
                    int parsed = -1;
                    return parse_tool_number(bright, 10, &parsed) ? parsed : -1;
                }();
                query.gauges = true;
                query.volume_ok = volume_value >= 0;
                query.brightness_ok = bright_value >= 0;
                if (query.volume_ok)
                    query.volume = volume_value;
                if (query.brightness_ok)
                    query.brightness = bright_value;
            }
            if (!impl_->stop.load()) {
                query.wifi = read_link("zlyme-wifi", "link", "wifi");
                if (!impl_->stop.load())
                    query.bluetooth = read_link("zlyme-bluetooth", "status", "bluetooth");
                if (!impl_->stop.load()) {
                    const std::string power_bin = status_tool("zlyme-led");
                    const char* power_args[] = {power_bin.c_str(), "status", nullptr};
                    const CommandResult power = run_bounded(power_args, kTimeoutMs, 128, &impl_->stop);
                    if (power.finished && !power.killed && !power.truncated && !power.io_error &&
                        !power.kill_failed && !power.wait_failed && power.status == 0)
                        parse_power_status(power.output, &query.battery_known, &query.battery, &query.charging);
                }
            }
            bool wake = false;
            Uint32 event_type = 0;
            {
                std::lock_guard<std::mutex> lock(impl_->mu);
                impl_->running = false;
                const bool current = !gauges || generation == impl_->generation;
                if (!impl_->stop.load() && current) {
                    if (!gauges) {
                        query.volume = impl_->query.volume;
                        query.brightness = impl_->query.brightness;
                        query.volume_ok = impl_->query.volume_ok;
                        query.brightness_ok = impl_->query.brightness_ok;
                        query.gauges = false;
                    }
                    impl_->query = query;
                    impl_->ready = true;
                    wake = impl_->event_type != 0;
                    event_type = impl_->event_type;
                }
                if (impl_->stop.load())
                    return;
            }
            if (wake) {
                SDL_Event event{};
                event.type = event_type;
                if (!SDL_PushEvent(&event)) {
                    // The result is already stored. A full queue still wakes
                    // the shell, and the next take() reads it. event_type 0
                    // never reaches this push; the shell polls in that case.
                }
            }
        }
    });
}

StatusWorker::~StatusWorker() {
    stop();
    delete impl_;
    impl_ = nullptr;
}

void StatusWorker::request() {
    std::lock_guard<std::mutex> lock(impl_->mu);
    if (impl_->stop)
        return;
    impl_->generation += 1;
    impl_->requested = true;
    impl_->ready = false;
    impl_->cv.notify_one();
}

bool StatusWorker::take(StatusQuery* out) {
    if (out == nullptr)
        return false;
    std::lock_guard<std::mutex> lock(impl_->mu);
    if (!impl_->ready)
        return false;
    *out = impl_->query;
    impl_->ready = false;
    return true;
}

bool StatusWorker::busy() const {
    std::lock_guard<std::mutex> lock(impl_->mu);
    return impl_->requested || impl_->running;
}

void StatusWorker::stop() {
    if (impl_ == nullptr)
        return;
    {
        std::lock_guard<std::mutex> lock(impl_->mu);
        impl_->stop.store(true);
        impl_->cv.notify_one();
    }
    if (impl_->thread.joinable())
        impl_->thread.join();
}

}  // namespace zlyme
