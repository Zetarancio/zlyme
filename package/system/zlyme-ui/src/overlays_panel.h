#pragma once

#include "shell_model.h"

#include <atomic>
#include <cstdint>
#include <functional>
#include <string>
#include <thread>
#include <vector>

namespace zlyme {

class OverlaysPanel {
public:
    ~OverlaysPanel();
    void open(const std::function<void()>& wake);
    bool pump(const std::function<void()>& wake);
    void input(Action action, const std::function<void()>& wake);
    std::string markup() const;
    std::string preview_path() const { return preview_ok_ ? preview_ : std::string(); }
    bool done() const { return exit_; }
    bool busy() const { return busy_; }
    int row() const { return row_; }
#ifdef ZLYME_UI_HOST_TEST
    std::string host_state() const;
#endif

private:
    enum class Page { Systems, Overlays, Preview, Folders, Message };
    void start(const std::function<void()>& wake, const std::vector<std::string>& args);
    std::vector<std::string> rows_;
    std::vector<std::string> paths_;
    std::string system_;
    std::string chosen_;
    std::string preview_;
    std::string message_;
    std::string pending_;
    Page page_ = Page::Systems;
    Page pending_page_ = Page::Systems;
    int row_ = 0;
    std::thread thread_;
    std::atomic<bool> complete_{false};
    std::atomic<bool> cancel_{false};
    bool busy_ = false;
    bool exit_ = false;
    bool preview_ok_ = false;
    bool failed_ = false;
    bool killed_ = false;
    bool leave_on_cancel_ = false;
};

}  // namespace zlyme
