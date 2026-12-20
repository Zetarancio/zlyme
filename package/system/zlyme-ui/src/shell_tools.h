#pragma once

#include "os_status.h"

#include <atomic>
#include <string>
#include <vector>

namespace zlyme {

enum class UsbAction { Status, Start, Stop };
enum class UsbState { Unknown, Off, Waiting, Bound, Partial };
enum class UsbHost { Unknown, Unbound, NotConfigured, Configured, Suspended };
enum class UsbAccess { ReadOnly, ReadWrite };
enum class UsbOutcome { Read, Verified, Failed, Cancelled };

struct UsbExport {
    std::string name;
    UsbAccess access = UsbAccess::ReadOnly;
};

struct UsbTransferResult {
    UsbState state = UsbState::Unknown;
    UsbHost host = UsbHost::Unknown;
    std::vector<UsbExport> exports;
    bool exports_truncated = false;
    bool volumes_skipped = false;
    // Keep this PAK screen open on normal Back/quit until Stop is verified.
    bool requires_stop = false;
    UsbOutcome outcome = UsbOutcome::Read;
    std::string message;
};

UsbTransferResult parse_usb_transfer_status(const CommandResult& status);
bool usb_transfer_available();

// Use one instance on one serialized worker for the dedicated USB Transfer
// PAK, whose launcher execs the native UI as the session/process-group leader.
// The board reaper watches that leader, including on SIGKILL or a UI crash.
class UsbTransferSession {
public:
    UsbTransferResult run(UsbAction action, std::atomic<bool>* cancel = nullptr);

private:
    bool requires_stop_ = false;
};

}  // namespace zlyme
