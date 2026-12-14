#include "os_status.h"

#include <SDL3/SDL.h>

#include <chrono>
#include <cstdio>
#include <thread>

static int fails;

static void expect(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "process: %s\n", msg);
        fails += 1;
    }
}

int main() {
    if (!SDL_Init(SDL_INIT_EVENTS))
        return 1;
    const char* echo_args[] = {"/bin/echo", "40", nullptr};
    const zlyme::CommandResult echo = zlyme::run_bounded(echo_args, 1000, 32);
    expect(echo.finished && echo.status == 0 && echo.output.find("40") == 0, "echo did not return 40");

    const char* long_args[] = {"/bin/echo", "0123456789abcdef", nullptr};
    const zlyme::CommandResult limited = zlyme::run_bounded(long_args, 1000, 4);
    expect(limited.finished && limited.output.size() <= 4, "output exceeded the cap");

    const char* bad_args[] = {"/bin/echo", "nope", nullptr};
    const zlyme::CommandResult bad = zlyme::run_bounded(bad_args, 1000, 32);
    expect(bad.finished && bad.output.find("nope") == 0, "malformed output was dropped");

    const char* fail_args[] = {"/bin/false", nullptr};
    const zlyme::CommandResult failed = zlyme::run_bounded(fail_args, 1000, 32);
    expect(failed.finished && failed.status != 0, "a failing command looked successful");

    const auto slow_start = std::chrono::steady_clock::now();
    const char* slow_args[] = {"/bin/sleep", "0.2", nullptr};
    const zlyme::CommandResult slow = zlyme::run_bounded(slow_args, 1000, 8);
    const auto slow_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                             std::chrono::steady_clock::now() - slow_start)
                             .count();
    expect(slow.finished && !slow.killed && slow_ms < 1000, "a short command was killed");

    const auto hung_start = std::chrono::steady_clock::now();
    const char* hung_args[] = {"/bin/sleep", "30", nullptr};
    const zlyme::CommandResult hung = zlyme::run_bounded(hung_args, 200, 8);
    const auto hung_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                             std::chrono::steady_clock::now() - hung_start)
                             .count();
    expect(hung.killed && hung_ms < 2000, "a hung command was not bounded");

    std::atomic<bool> cancel{false};
    std::thread killer([&cancel] {
        SDL_Delay(50);
        cancel.store(true);
    });
    const auto stop_start = std::chrono::steady_clock::now();
    const zlyme::CommandResult stopped = zlyme::run_bounded(hung_args, 10000, 8, &cancel);
    killer.join();
    const auto stop_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                             std::chrono::steady_clock::now() - stop_start)
                             .count();
    expect(stopped.killed && stop_ms < 2000, "shutdown waited on a hung command");

    SDL_Quit();
    if (fails)
        return 1;
    std::printf("process bounds ok\n");
    return 0;
}
