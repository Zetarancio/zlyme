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
    expect(limited.finished && limited.truncated && limited.output.size() <= 4, "output exceeded the cap");
    int parsed = -1;
    zlyme::CommandResult good;
    good.finished = true;
    good.status = 0;
    good.output = "40\n";
    expect(zlyme::parse_tool_number(good, 100, &parsed) && parsed == 40, "a volume record was rejected");
    good.output = "40 extra\n";
    expect(!zlyme::parse_tool_number(good, 100, &parsed), "a prefix of a record was accepted");
    good.output = "101\n";
    expect(!zlyme::parse_tool_number(good, 100, &parsed), "a volume above 100 was accepted");
    good.output = "5\n";
    expect(zlyme::parse_tool_number(good, 10, &parsed) && parsed == 5, "a brightness record was rejected");
    good.truncated = true;
    expect(!zlyme::parse_tool_number(good, 10, &parsed), "a truncated number was accepted");
    good.truncated = false;
    good.status = 1;
    expect(!zlyme::parse_tool_number(good, 10, &parsed), "a failing command parsed as a number");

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

    // A boot writer's accepted operation must finish rather than be killed
    // because an observer deadline elapsed. These are harmless mock commands.
    const zlyme::CommandResult bounded_slow = zlyme::run_bounded(slow_args, 50, 8);
    expect(bounded_slow.killed, "the ordinary deadline did not kill a slow command");
    const zlyme::CommandResult completed_slow = zlyme::run_to_completion(slow_args, 8);
    expect(completed_slow.started && completed_slow.finished && !completed_slow.killed &&
               !completed_slow.wait_failed && completed_slow.status == 0,
           "completion mode did not wait for the slow command");
    const zlyme::CommandResult completed_fail = zlyme::run_to_completion(fail_args, 8);
    expect(completed_fail.started && completed_fail.finished && !completed_fail.killed &&
               completed_fail.status != 0, "completion mode concealed a command failure");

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

    // A helper that answers SIGTERM with its result and exits keeps that result.
    std::atomic<bool> ask{false};
    std::thread asker([&ask] {
        SDL_Delay(200);
        ask.store(true);
    });
    const char* answer_args[] = {
        "/bin/sh", "-c",
        "trap 'i=0; while [ $i -lt 40 ]; do echo line$i; i=$((i+1)); done; echo last=1; exit 0' TERM;"
        "while :; do sleep 0.02; done", nullptr};
    const zlyme::CommandResult answered = zlyme::run_bounded(answer_args, 10000, 4096, &ask, nullptr, true);
    asker.join();
    expect(!answered.killed && answered.status == 0 &&
               answered.output.find("last=1") != std::string::npos, "output written after a cancel was lost");

    SDL_Quit();
    if (fails)
        return 1;
    std::printf("process bounds ok\n");
    return 0;
}
