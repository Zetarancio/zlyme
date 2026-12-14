#include "os_status.h"

#include <SDL3/SDL.h>

#include <chrono>
#include <condition_variable>
#include <mutex>
#include <thread>

namespace zlyme {
namespace {

constexpr int kTimeoutMs = 1500;
constexpr int kMaxBytes = 64;

}  // namespace

CommandResult run_bounded(const char* const* args, int timeout_ms, int max_bytes,
                          std::atomic<bool>* cancel) {
    CommandResult result;
    if (args == nullptr || args[0] == nullptr || timeout_ms < 1 || max_bytes < 1)
        return result;
    SDL_Process* process = SDL_CreateProcess(args, true);
    if (process == nullptr)
        return result;
    result.started = true;
    SDL_IOStream* output = SDL_GetProcessOutput(process);
    const auto start = std::chrono::steady_clock::now();
    bool exited = false;
    int code = -1;
    while (!exited) {
        auto take_output = [&] {
            if (output == nullptr || static_cast<int>(result.output.size()) >= max_bytes)
                return;
            char buf[64];
            const int room = max_bytes - static_cast<int>(result.output.size());
            const size_t want = static_cast<size_t>(room) < sizeof buf ? static_cast<size_t>(room) : sizeof buf;
            const size_t got = SDL_ReadIO(output, buf, want);
            if (got > 0)
                result.output.append(buf, got < want ? got : want);
        };
        take_output();
        exited = SDL_WaitProcess(process, false, &code);
        if (exited)
            break;
        const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                                 std::chrono::steady_clock::now() - start)
                                 .count();
        if ((cancel != nullptr && cancel->load()) || elapsed >= timeout_ms) {
            SDL_KillProcess(process, true);
            result.killed = true;
            take_output();
            SDL_WaitProcess(process, true, &code);
            exited = true;
            break;
        }
        SDL_Delay(10);
    }
    result.finished = true;
    result.status = code;
    SDL_DestroyProcess(process);
    return result;
}

namespace {

int parse_number(const CommandResult& result, int max_value) {
    if (!result.finished || result.killed || result.status != 0)
        return -1;
    if (result.output.empty())
        return -1;
    int value = 0;
    bool any = false;
    for (char ch : result.output) {
        if (ch == '\n' || ch == '\r' || ch == ' ')
            break;
        if (ch < '0' || ch > '9')
            return -1;
        any = true;
        value = value * 10 + (ch - '0');
        if (value > max_value)
            return -1;
    }
    if (!any)
        return -1;
    return value;
}

}  // namespace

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
        for (;;) {
            std::uint64_t generation = 0;
            {
                std::unique_lock<std::mutex> lock(impl_->mu);
                impl_->cv.wait(lock, [this] { return impl_->stop || impl_->requested; });
                if (impl_->stop)
                    return;
                impl_->requested = false;
                impl_->running = true;
                generation = impl_->generation;
            }
            const char* volume_args[] = {"zlyme-audio", "getSystemVolume", nullptr};
            const char* bright_args[] = {"zlyme-brightness", "get", nullptr};
            const CommandResult volume = run_bounded(volume_args, kTimeoutMs, kMaxBytes, &impl_->stop);
            const CommandResult bright = run_bounded(bright_args, kTimeoutMs, kMaxBytes, &impl_->stop);
            StatusQuery query;
            query.generation = generation;
            const int volume_value = parse_number(volume, 100);
            const int bright_value = parse_number(bright, 10);
            query.volume_ok = volume_value >= 0;
            query.brightness_ok = bright_value >= 0;
            if (query.volume_ok)
                query.volume = volume_value;
            if (query.brightness_ok)
                query.brightness = bright_value;
            bool wake = false;
            Uint32 event_type = 0;
            {
                std::lock_guard<std::mutex> lock(impl_->mu);
                impl_->running = false;
                if (!impl_->stop && generation == impl_->generation) {
                    impl_->query = query;
                    impl_->ready = true;
                    wake = impl_->event_type != 0;
                    event_type = impl_->event_type;
                }
                if (impl_->stop)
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
