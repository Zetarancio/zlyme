#pragma once

#include "shell_model.h"
#include "shell_tools.h"

#include <cstdint>
#include <functional>
#include <optional>
#include <thread>

namespace zlyme {

class UsbPanel {
public:
    ~UsbPanel();
    void start(UsbAction action, const std::function<void()>& wake);
    bool pump(std::uint64_t now, const std::function<void()>& wake);
    void input(Action action, const std::function<void()>& wake);
    std::string markup() const;
    void prompts(std::string* primary_key, std::string* primary, std::string* back) const;
    std::optional<std::uint64_t> deadline() const;
    bool done() const { return exit_; }
    const UsbTransferResult& status() const { return view_; }

private:
    UsbTransferSession session_;
    UsbTransferResult next_, view_;
    UsbAction action_ = UsbAction::Status;
    std::thread thread_;
    std::atomic<bool> complete_{false};
    std::uint64_t refresh_ = 0;
    bool exit_ = false, first_ = true, exit_after_stop_ = false, back_pending_ = false, stop_pending_ = false;
};

} // namespace zlyme
