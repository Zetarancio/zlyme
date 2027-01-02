#include "tool_menu.h"
#include "launch_record.h"
#include "os_status.h"
#include "present.h"
#include "shell_tools.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <dirent.h>
#include <fstream>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

constexpr char kOverlays[] = "Overlays";

struct Row {
    std::string name;
    std::string pak;
    bool available;
    bool illustrated = false;
};

bool launcher_ok(const std::string& pak) {
    struct stat st {};
    return lstat(pak.c_str(), &st) == 0 && S_ISREG(st.st_mode);
}

std::vector<Row> rows() {
    const auto* env = std::getenv("ZLYME_TOOLS_ROOT");
    const std::string root = env && *env ? env : "/storage/Tools/my355";
    const auto executable = [](const std::string& path) { return access(path.c_str(), X_OK) == 0; };
    const std::pair<const char*, bool> tools[] = {
        {"RetroArch", executable("/usr/bin/ra-run")},
        {"PortMaster", executable("/usr/bin/portmaster")},
        {"USB Transfer", usb_transfer_available()},
        {kOverlays, executable(status_tool("zlyme-overlays")) && executable(status_tool("zlyme-overlay"))},
        {"ZcrapeGoat", executable("/usr/lib/zlyme/zcrapegoat/zcrapegoat") ||
                           executable(status_tool("zcrapegoat"))},
        {"Moonlight", (executable("/usr/bin/moonlight") &&
                       executable("/usr/lib/zlyme/moonlight/zlyme-moonlight-ui")) ||
                          executable(status_tool("zlyme-moonlight-ui"))},
        {"Music Player", executable("/usr/lib/zlyme/music-player/musicplayer.elf") ||
                             executable(status_tool("musicplayer.elf"))},
        {"Files", executable("/usr/bin/vtree") || executable("/usr/share/vtree/vtree")}
    };
    std::vector<Row> result;
    for (const auto& tool : tools) {
        auto pak = root + "/" + tool.first + ".pak/launch.sh";
        // Overlays is a page of this shell. The others are programs.
        const bool available = tool.second && (std::strcmp(tool.first, kOverlays) == 0 || launcher_ok(pak));
        result.push_back({tool.first, std::move(pak), available, std::strcmp(tool.first, kOverlays) != 0});
    }
    // PAKs a person put on the card follow the bundled ones. An upgraded
    // card may still hold the Settings PAK of the previous frontend.
    const std::size_t bundled = result.size();
    if (DIR* dir = opendir(root.c_str())) {
        while (const dirent* entry = readdir(dir)) {
            const std::string file = entry->d_name;
            if (file.size() <= 4 || file[0] == '.' || file.compare(file.size() - 4, 4, ".pak") != 0)
                continue;
            const std::string name = file.substr(0, file.size() - 4);
            const bool known = name == "Settings" ||
                               std::any_of(result.begin(), result.begin() + static_cast<std::ptrdiff_t>(bundled),
                                           [&](const Row& row) { return row.name == name; });
            auto pak = root + "/" + file + "/launch.sh";
            if (!known && launcher_ok(pak))
                result.push_back({name, std::move(pak), true});
        }
        closedir(dir);
    }
    std::sort(result.begin() + static_cast<std::ptrdiff_t>(bundled), result.end(),
              [](const Row& a, const Row& b) { return strcasecmp(a.name.c_str(), b.name.c_str()) < 0; });
    return result;
}

const Row* row_at(const std::vector<Row>& rows, int index) {
    return index >= 0 && static_cast<std::size_t>(index) < rows.size() ? &rows[static_cast<std::size_t>(index)]
                                                                       : nullptr;
}

} // namespace

std::string tool_menu(Model& model, std::string& pending_return, std::string& artwork_name) {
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
    const auto& selected = available[static_cast<std::size_t>(model.row)];
    artwork_name = selected.illustrated ? selected.name : std::string();
    reveal_selection(&model);
    std::vector<PresentItem> rows;
    for (int i = model.window; i < model.list_count && i < model.window + visible_rows(Screen::Tools); ++i) {
        const auto& row = available[static_cast<std::size_t>(i)];
        PresentItem item;
        item.title = row.name + (row.available ? "" : " · unavailable");
        item.role = PresentRole::Nav;
        item.selected = i == model.row;
        item.unavailable = !row.available;
        rows.push_back(item);
    }
    return present_value_list(rows, "");
}

bool tool_available(int index) {
    const auto all = rows();
    const Row* row = row_at(all, index);
    return row != nullptr && row->available;
}

bool tool_is_overlays(int index) {
    const auto all = rows();
    const Row* row = row_at(all, index);
    return row != nullptr && row->name == kOverlays;
}

std::string tool_title(int index) {
    const auto all = rows();
    const Row* row = row_at(all, index);
    return row != nullptr ? row->name : "Tool";
}

std::string tool_name(const std::string& launcher) {
    const std::string tail = ".pak/launch.sh";
    if (launcher.size() <= tail.size() || launcher.compare(launcher.size() - tail.size(), tail.size(), tail) != 0)
        return "Tool";
    const std::string stem = launcher.substr(0, launcher.size() - tail.size());
    return stem.substr(stem.rfind('/') + 1);
}

bool launch_tool(int index) {
    const auto all = rows();
    const Row* found = row_at(all, index);
    if (found == nullptr || !found->available || !launcher_ok(found->pak))
        return false;
    const Row& row = *found;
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
