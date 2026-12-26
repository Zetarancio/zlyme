#include "shell_tools.h"

#include <algorithm>
#include <string_view>
#include <unistd.h>
#include <utility>

namespace zlyme {
namespace {

constexpr const char* kTransfer = "zlyme-usb-transfer";

bool command_ok(const CommandResult& result) {
    return result.started && result.finished && !result.killed && !result.truncated &&
           !result.io_error && !result.kill_failed && !result.wait_failed && result.status == 0;
}

bool cancelled(std::atomic<bool>* cancel) {
    return cancel != nullptr && cancel->load();
}

UsbHost host_state(std::string_view value) {
    if (value == "unbound")
        return UsbHost::Unbound;
    if (value == "configured")
        return UsbHost::Configured;
    if (value == "suspended")
        return UsbHost::Suspended;
    if (value == "not attached" || value == "attached" || value == "powered" ||
        value == "reconnecting" || value == "unauthenticated" || value == "default" || value == "addressed")
        return UsbHost::NotConfigured;
    return UsbHost::Unknown;
}

UsbState usb_state(std::string_view value) {
    if (value == "off")
        return UsbState::Off;
    if (value == "waiting")
        return UsbState::Waiting;
    if (value == "bound")
        return UsbState::Bound;
    if (value == "partial")
        return UsbState::Partial;
    return UsbState::Unknown;
}

bool clean_field(std::string_view text, size_t max_len) {
    return !text.empty() && text.size() <= max_len &&
           std::none_of(text.begin(), text.end(), [](unsigned char ch) {
               return ch < 0x20 || ch == 0x7f;
           });
}

UsbTransferResult status_failure() {
    UsbTransferResult result;
    result.outcome = UsbOutcome::Failed;
    result.message = "USB Transfer status unavailable";
    return result;
}

UsbTransferResult read_transfer(std::atomic<bool>* cancel) {
    const std::string bin = status_tool(kTransfer);
    const char* args[] = {bin.c_str(), "status", nullptr};
    return parse_usb_transfer_status(run_bounded(args, 1500, 16384, cancel));
}

CommandResult change_transfer(const char* verb) {
    const std::string bin = status_tool(kTransfer);
    // Keep diagnostic stderr out of the parent PAK log. Only known
    // owner reasons below are shown; raw paths and other text are not.
    const char* args[] = {"/bin/sh", "-c", "exec \"$1\" \"$2\" 2>&1",
                          "usb-transfer", bin.c_str(), verb, nullptr};
    return run_bounded(args, 12000, 2048);
}

bool native_pak_leader() {
    const pid_t self = getpid();
    return getpgrp() == self && getsid(0) == self;
}

}  // namespace

UsbTransferResult parse_usb_transfer_status(const CommandResult& response) {
    if (!command_ok(response))
        return status_failure();
    UsbTransferResult snapshot;
    std::string_view input(response.output);
    std::string name;
    int export_fields = 0;
    bool saw_state = false;
    bool saw_host = false;
    bool saw_responder = false;
    bool responder_running = false;
    while (!input.empty()) {
        const auto end = input.find('\n');
        const auto line = input.substr(0, end);
        input.remove_prefix(end == input.npos ? input.size() : end + 1);
        const auto separator = line.find('=');
        if (separator == line.npos)
            return status_failure();
        const auto key = line.substr(0, separator);
        const auto value = line.substr(separator + 1);
        if (key == "state") {
            if (saw_state)
                return status_failure();
            snapshot.state = usb_state(value);
            saw_state = true;
        } else if (key == "host") {
            if (saw_host)
                return status_failure();
            snapshot.host = host_state(value);
            saw_host = true;
        } else if (key == "responder") {
            if (saw_responder || (value != "running" && value != "stopped"))
                return status_failure();
            saw_responder = true;
            responder_running = value == "running";
        } else if (key == "export") {
            if (export_fields != 0 || !clean_field(value, 4096))
                return status_failure();
            export_fields = 1;
        } else if (key == "export_name") {
            if (export_fields != 1 || !clean_field(value, 128))
                return status_failure();
            name = value;
            export_fields = 2;
        } else if (key == "export_access") {
            if (export_fields != 2 || (value != "rw" && value != "ro") || snapshot.exports.size() >= 16)
                return status_failure();
            snapshot.exports.push_back({std::move(name), value == "rw" ? UsbAccess::ReadWrite : UsbAccess::ReadOnly});
            export_fields = 0;
        } else if (key == "skipped") {
            snapshot.volumes_skipped = true;
        } else if (key == "truncated" && value == "1") {
            snapshot.exports_truncated = true;
        }
    }
    if (!saw_state || snapshot.state == UsbState::Unknown || export_fields != 0)
        return status_failure();
    if (snapshot.state == UsbState::Off) {
        if (responder_running || !snapshot.exports.empty() ||
            (saw_host && snapshot.host != UsbHost::Unbound))
            return status_failure();
        snapshot.host = UsbHost::Unbound;
    } else if (!saw_host || !saw_responder ||
               (snapshot.state == UsbState::Waiting && (!responder_running || snapshot.host != UsbHost::Unbound)) ||
               (snapshot.state == UsbState::Bound && (!responder_running || snapshot.host == UsbHost::Unbound))) {
        // The link watcher can move Waiting to Bound between samples.
        // Report an inconsistent read as unknown; the next poll can settle it.
        return status_failure();
    }
    return snapshot;
}

bool usb_transfer_available() {
    return access(status_tool(kTransfer).c_str(), X_OK) == 0;
}

UsbTransferResult UsbTransferSession::run(UsbAction action, std::atomic<bool>* cancel) {
    UsbTransferResult result;
    auto publish = [&] {
        result.requires_stop = requires_stop_;
        return result;
    };
    if (cancelled(cancel)) {
        result.outcome = UsbOutcome::Cancelled;
        return publish();
    }
    if (action == UsbAction::Status) {
        result = read_transfer(cancel);
        if (cancelled(cancel))
            result.outcome = UsbOutcome::Cancelled;
        return publish();
    }
    if (!native_pak_leader()) {
        result.outcome = UsbOutcome::Failed;
        result.message = "USB Transfer must run in its own PAK session";
        return publish();
    }
    if (action == UsbAction::Start) {
        result = read_transfer(cancel);
        if (cancelled(cancel)) {
            result.outcome = UsbOutcome::Cancelled;
            return publish();
        }
        // An existing session is not ours to adopt or stop. A single
        // foreground PAK is the session's writer.
        if (requires_stop_ || result.state != UsbState::Off) {
            result.outcome = UsbOutcome::Failed;
            result.message = requires_stop_ ? "Stop the current attempt first" :
                             result.state == UsbState::Unknown ? "USB Transfer could not verify it was off" :
                             "USB Transfer is already active or needs cleanup";
            return publish();
        }
        // A failed / timed-out Start can still have created resources.
        // Arm teardown before invoking the owner and do not cancel the
        // operation on Back. The UI queues Stop on this same worker.
        requires_stop_ = true;
        const auto changed = change_transfer("start-owned");
        result = read_transfer(nullptr);
        if (changed.finished && !changed.killed && changed.status == 3) {
            requires_stop_ = false;
            result.outcome = UsbOutcome::Failed;
            result.message = "Another USB Transfer session is active";
            return publish();
        }
        if (command_ok(changed) && (result.state == UsbState::Waiting || result.state == UsbState::Bound)) {
            result.outcome = UsbOutcome::Verified;
        } else {
            result.outcome = UsbOutcome::Failed;
            if (changed.output.find("primary storage contains a nested mount") != changed.output.npos)
                result.message = "Another filesystem is mounted inside primary storage";
            else if (changed.output.find("an update is staged") != changed.output.npos)
                result.message = "An update is staged; USB Transfer cannot start";
            else if (changed.killed)
                result.message = "USB Transfer start timed out; stop to verify cleanup";
            else
                result.message = "USB Transfer start was not verified";
        }
        return publish();
    }
    if (!requires_stop_) {
        result = read_transfer(cancel);
        if (result.state == UsbState::Off) {
            result.outcome = UsbOutcome::Verified;
        } else {
            result.outcome = UsbOutcome::Failed;
            result.message = "This PAK does not own the USB Transfer session";
        }
        return publish();
    }
    const auto changed = change_transfer("stop-owned");
    result = read_transfer(nullptr);
    // The owner checks cleanup under its lock. A subsequent global
    // snapshot can describe another transfer that started after Stop.
    if (command_ok(changed)) {
        requires_stop_ = false;
        result.outcome = UsbOutcome::Verified;
    } else {
        if (changed.finished && !changed.killed && changed.status == 3)
            requires_stop_ = false;
        result.outcome = UsbOutcome::Failed;
        result.message = requires_stop_ ? "USB Transfer cleanup was not verified; retry Stop" :
                                          "Another session owns this transfer";
    }
    return publish();
}

}  // namespace zlyme
