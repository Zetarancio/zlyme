#include "tool_menu.h"
#include "launch_record.h"
#include "os_status.h"
#include "present.h"
#include "shell_tools.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

struct Row {
    const char* name;
    std::string pak;
    bool available;
};

std::vector<Row> rows() {
    const auto* env = std::getenv("ZLYME_TOOLS_ROOT");
    const std::string root = env && *env ? env : "/storage/Tools/my355";
    const auto executable = [](const char* path) { return access(path, X_OK) == 0; };
    const std::pair<const char*, bool> tools[] = {
        {"RetroArch", executable("/usr/bin/ra-run")},
        {"PortMaster", executable("/usr/bin/portmaster")},
        {"USB Transfer", usb_transfer_available()},
        {"Overlays", executable(status_tool("zlyme-overlays").c_str()) &&
                         executable(status_tool("zlyme-overlay").c_str())},
        {"ZcrapeGoat", executable("/usr/lib/zlyme/zcrapegoat/zcrapegoat") ||
                           executable(status_tool("zcrapegoat").c_str())},
        {"Moonlight", (executable("/usr/bin/moonlight") &&
                       executable("/usr/lib/zlyme/moonlight/zlyme-moonlight-ui")) ||
                          executable(status_tool("zlyme-moonlight-ui").c_str())},
        {"Music Player", executable("/usr/lib/zlyme/music-player/musicplayer.elf") ||
                             executable("/usr/lib/zlyme/music-player/zlyme-music") ||
                             executable(status_tool("musicplayer.elf").c_str()) ||
                             executable(status_tool("zlyme-music").c_str())},
        {"Files", executable("/usr/bin/vtree") || executable("/usr/share/vtree/vtree")}
    };
    std::vector<Row> result;
    for (const auto& tool : tools) {
        auto pak = root + "/" + tool.first + ".pak/launch.sh";
        struct stat st{};
        const bool native_overlays = std::strcmp(tool.first, "Overlays") == 0 ||
                                     std::strcmp(tool.first, "ZcrapeGoat") == 0 ||
                                     std::strcmp(tool.first, "Moonlight") == 0 ||
                                     std::strcmp(tool.first, "Music Player") == 0;
        const bool available = tool.second &&
                               (native_overlays || (lstat(pak.c_str(), &st) == 0 && S_ISREG(st.st_mode)));
        result.push_back({tool.first, std::move(pak), available});
    }
    return result;
}

} // namespace

std::string tool_menu(Model& model, std::string& pending_return) {
    const auto available = rows();
    model.list_count = static_cast<int>(available.size());
    if (!pending_return.empty()) {
        const auto it = std::find_if(available.begin(), available.end(),
                                    [&](const Row& row) { return row.pak == pending_return; });
        if (it != available.end())
            model.row = static_cast<int>(it - available.begin());
        pending_return.clear();
    }
    model.row = std::clamp(model.row, 0, model.list_count - 1);
    model.tools_row = model.row;
    reveal_selection(&model);
    std::vector<PresentItem> rows;
    for (int i = model.window; i < model.list_count && i < model.window + visible_rows(Screen::Tools); ++i) {
        const auto& row = available[static_cast<std::size_t>(i)];
        PresentItem item;
        item.title = std::string(row.name) + (row.available ? "" : " · unavailable");
        item.role = PresentRole::Nav;
        item.selected = i == model.row;
        item.unavailable = !row.available;
        rows.push_back(item);
    }
    return present_value_list(rows, "");
}

bool tool_available(int index) {
    const auto available = rows();
    if (index < 0 || static_cast<std::size_t>(index) >= available.size())
        return false;
    return available[static_cast<std::size_t>(index)].available;
}

bool launch_tool(int index) {
    const auto available = rows();
    if (index < 0 || static_cast<std::size_t>(index) >= available.size())
        return false;
    const auto& row = available[static_cast<std::size_t>(index)];
    if (!row.available)
        return false;
    struct stat pak {};
    if (lstat(row.pak.c_str(), &pak) != 0 || !S_ISREG(pak.st_mode) || S_ISLNK(pak.st_mode))
        return false;
    const char* token = std::getenv("ZLYME_UI_LAUNCH_TOKEN");
    const char* token_file = std::getenv("ZLYME_UI_LAUNCH_TOKEN_FILE");
    if (!token || !*token || !token_file || !*token_file)
        return false;
    std::ifstream token_in(token_file);
    std::string token_line;
    if (!std::getline(token_in, token_line) || token_line != token)
        return false;
#ifdef ZLYME_UI_HOST_TEST
    const auto* env = std::getenv("ZLYME_LAUNCH_FILE");
    const std::string dest = env && *env ? env : "/tmp/next";
#else
    const std::string dest = "/tmp/next";
#endif
    std::string error;
    if (!write_launch_record(dest, row.pak, "", &error))
        return false;
    const std::string path = dest + ".meta";
    std::string tmp = path + ".XXXXXX";
    const int fd = mkstemp(tmp.data());
    if (fd >= 0) {
        const std::string body = std::string("token=") + token + "\nkind=tool\nexe=" + row.pak + "\n";
        const bool written = write(fd, body.data(), body.size()) == static_cast<ssize_t>(body.size());
        const bool closed = close(fd) == 0;
        if (written && closed && rename(tmp.c_str(), path.c_str()) == 0)
            return true;
        unlink(tmp.c_str());
    }
    unlink(dest.c_str());
    return false;
}

} // namespace zlyme
