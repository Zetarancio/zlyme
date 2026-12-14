#include "os_status.h"

#include <SDL3/SDL.h>

#include <condition_variable>
#include <cstdio>
#include <mutex>
#include <thread>

namespace zlyme {
namespace {

int read_command(const char* command) {
    FILE* pipe = popen(command, "r");
    int value = -1;
    if (pipe == nullptr)
        return -1;
    if (std::fscanf(pipe, "%d", &value) != 1)
        value = -1;
    const int rc = pclose(pipe);
    if (rc != 0)
        return -1;
    return value;
}

}  // namespace

struct StatusWorker::Impl {
    std::mutex mu;
    std::condition_variable cv;
    bool stop = false;
    bool requested = false;
    bool ready = false;
    StatusQuery query;
    std::thread thread;
    std::uint32_t event_type = 0;
};

StatusWorker::StatusWorker() : impl_(new Impl) {
    impl_->event_type = SDL_RegisterEvents(1);
    event_type_ = impl_->event_type;
    impl_->thread = std::thread([this] {
        for (;;) {
            StatusQuery query;
            {
                std::unique_lock<std::mutex> lock(impl_->mu);
                impl_->cv.wait(lock, [this] { return impl_->stop || impl_->requested; });
                if (impl_->stop)
                    return;
                impl_->requested = false;
            }
            const int volume = read_command("zlyme-audio getSystemVolume");
            const int brightness = read_command("zlyme-brightness get");
            query.volume_ok = volume >= 0 && volume <= 100;
            query.brightness_ok = brightness >= 0 && brightness <= 10;
            if (query.volume_ok)
                query.volume = volume;
            if (query.brightness_ok)
                query.brightness = brightness;
            bool wake = false;
            std::uint32_t event_type = 0;
            {
                std::lock_guard<std::mutex> lock(impl_->mu);
                if (!impl_->stop) {
                    impl_->query = query;
                    impl_->ready = true;
                    wake = true;
                    event_type = impl_->event_type;
                }
            }
            if (wake && event_type != static_cast<std::uint32_t>(-1)) {
                SDL_Event event{};
                event.type = event_type;
                SDL_PushEvent(&event);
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
    impl_->requested = true;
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

void StatusWorker::stop() {
    if (impl_ == nullptr)
        return;
    {
        std::lock_guard<std::mutex> lock(impl_->mu);
        impl_->stop = true;
        impl_->cv.notify_one();
    }
    if (impl_->thread.joinable())
        impl_->thread.join();
}

}  // namespace zlyme
