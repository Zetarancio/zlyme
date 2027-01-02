#include "collection_store.h"

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef ZLYME_UI_HOST_TEST
#include <chrono>
#include <cstdlib>
#include <thread>
#endif

namespace zlyme {
namespace {

#ifdef ZLYME_UI_HOST_TEST
void collection_hold_for_test() {
    const char* hold = std::getenv("ZLYME_UI_COLLECTION_HOLD");
    if (hold == nullptr || hold[0] == '\0')
        return;
    const int fd = open(hold, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0)
        close(fd);
    for (int i = 0; i < 200; ++i) {
        if (access(hold, F_OK) != 0)
            return;
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
}
#endif

constexpr std::size_t kMaxBytes = 64 * 1024;
constexpr std::size_t kMaxLine = 1024;

bool real_dir(const std::string& path) {
    struct stat st {};
    return lstat(path.c_str(), &st) == 0 && S_ISDIR(st.st_mode);
}

std::string file_for(const std::string& owner, const std::string& name) {
    return owner + "/Collections/" + name + ".txt";
}

bool line_matches(const std::string& line, const GameRow& game, const std::string& owner) {
    if (!line.empty() && line.front() == '/')
        return game.path == line;
    return game.library == owner && game.relative == line;
}

bool volumes_match(const std::string& volumes_file, const std::string& owner,
                   const std::string& game_library, const std::string& expected_owner,
                   const std::string& expected_game) {
    if (volumes_file.empty())
        return true;
    const std::string live_owner = volume_id_of(volumes_file, owner);
    if (!durable_volume(live_owner) || live_owner != expected_owner)
        return false;
    if (expected_game.empty())
        return true;
    const std::string live_game = volume_id_of(volumes_file, game_library.empty() ? owner : game_library);
    return durable_volume(live_game) && live_game == expected_game;
}

}  // namespace

bool collection_name_ok(const std::string& name) {
    if (name.empty() || name.size() > 64 || name.front() == '.' || name.front() == '_')
        return false;
    return name.find('/') == std::string::npos && name.find('\n') == std::string::npos &&
           text_utf8_ok(name);
}

std::string collection_line_for(const GameRow& game, const std::string& owner) {
    if (game.library == owner)
        return game.relative;
    return game.path;
}

bool collection_contains(const LibraryView& view, const std::string& owner, const std::string& name,
                         const GameRow& game) {
    for (const auto& entry : view.collections) {
        if (entry.owner != owner || entry.collection != name || entry.missing || entry.ambiguous)
            continue;
        if (entry.library == game.library && entry.relative == game.relative &&
            entry.volume_id == game.volume_id)
            return true;
    }
    return false;
}

TextResult collection_add(const std::string& owner, const std::string& name, const GameRow& game,
                          std::string* error, const std::string& volumes_file,
                          const std::string& expected_owner_volume,
                          const std::string& expected_game_volume) {
    if (!collection_name_ok(name) || owner.empty() || owner.front() != '/' || game.relative.empty()) {
        if (error)
            *error = "invalid collection";
        return TextResult::Rejected;
    }
    if (!real_dir(owner)) {
        if (error)
            *error = "library unavailable";
        return TextResult::Rejected;
    }
    const std::string folder = owner + "/Collections";
    if (!real_dir(folder) && mkdir(folder.c_str(), 0755) != 0) {
        if (error)
            *error = "collection folder unavailable";
        return TextResult::IoError;
    }
    const std::string path = file_for(owner, name);
    std::string body;
    const auto read = read_regular(path, &body, kMaxBytes);
    if (read == TextRead::Unreadable || read == TextRead::Invalid) {
        if (error)
            *error = "collection unreadable";
        return TextResult::Rejected;
    }
    const std::string line = collection_line_for(game, owner);
    if (line.empty() || line.size() > kMaxLine || line.find('\n') != std::string::npos) {
        if (error)
            *error = "invalid collection line";
        return TextResult::Rejected;
    }
    if (read == TextRead::Ok) {
        std::string current;
        for (char ch : body) {
            if (ch == '\n') {
                if (!current.empty() && current.back() == '\r')
                    current.pop_back();
                if (line_matches(current, game, owner))
                    return TextResult::Published;
                current.clear();
            } else
                current.push_back(ch);
        }
        if (!current.empty() && current.back() == '\r')
            current.pop_back();
        if (line_matches(current, game, owner))
            return TextResult::Published;
    }
    if (body.size() + line.size() + 1 > kMaxBytes) {
        if (error)
            *error = "collection is full";
        return TextResult::Rejected;
    }
    const std::string original = body;
    if (!body.empty() && body.back() != '\n')
        body.push_back('\n');
    body += line;
    body.push_back('\n');
#ifdef ZLYME_UI_HOST_TEST
    collection_hold_for_test();
#endif
    std::string live;
    const auto again = read_regular(path, &live, kMaxBytes);
    if (read == TextRead::Ok) {
        if (again != TextRead::Ok || live != original) {
            if (error)
                *error = "collection file changed";
            return TextResult::Rejected;
        }
    } else if (again != TextRead::Absent) {
        if (error)
            *error = "collection file changed";
        return TextResult::Rejected;
    }
    if (!volumes_match(volumes_file, owner, game.library, expected_owner_volume, expected_game_volume)) {
        if (error)
            *error = "collection volume unavailable";
        return TextResult::Rejected;
    }
    return publish_bytes(path, body, ".collection.XXXXXX", true, false, false, nullptr, error);
}

TextResult collection_add_checked(const std::string& owner, const std::string& name, const GameRow& game,
                                  const std::string& expected_owner_volume,
                                  const std::string& expected_game_volume, std::string* error,
                                  const std::string& volumes_file) {
    if (!durable_volume(expected_owner_volume) || !durable_volume(expected_game_volume) ||
        expected_game_volume != game.volume_id) {
        if (error)
            *error = "collection volume unavailable";
        return TextResult::Rejected;
    }
    if (!volumes_match(volumes_file, owner, game.library, expected_owner_volume, expected_game_volume)) {
        if (error)
            *error = "collection volume unavailable";
        return TextResult::Rejected;
    }
    const auto added = collection_add(owner, name, game, error, volumes_file, expected_owner_volume,
                                      expected_game_volume);
    if (added != TextResult::Published && added != TextResult::Uncertain)
        return added;
    if (!volumes_match(volumes_file, owner, game.library, expected_owner_volume, expected_game_volume)) {
        if (error)
            *error = "collection volume unavailable";
        return TextResult::Uncertain;
    }
    return added;
}

bool collection_line_at(const std::string& owner, const std::string& name, int index, std::string* line) {
    if (!collection_name_ok(name) || index < 0 || line == nullptr)
        return false;
    std::string body;
    if (read_regular(file_for(owner, name), &body, kMaxBytes) != TextRead::Ok)
        return false;
    int row = 0;
    std::string current;
    auto take = [&](bool last) {
        if (!current.empty() && current.back() == '\r')
            current.pop_back();
        if (current.empty() && !last)
            return false;
        if (current.empty())
            return false;
        if (row == index) {
            *line = current;
            return true;
        }
        ++row;
        current.clear();
        return false;
    };
    for (char ch : body) {
        if (ch == '\n') {
            if (take(false))
                return true;
        } else
            current.push_back(ch);
    }
    return take(true);
}

TextResult collection_remove_at(const std::string& owner, const std::string& name, int index,
                                const std::string& expected_line, std::string* error,
                                const std::string& volumes_file, const std::string& expected_owner_volume,
                                const std::string& expected_game_volume, const std::string& game_library) {
    if (!collection_name_ok(name) || index < 0 || expected_line.empty()) {
        if (error)
            *error = "invalid collection";
        return TextResult::Rejected;
    }
    const std::string path = file_for(owner, name);
    std::string body;
    if (read_regular(path, &body, kMaxBytes) != TextRead::Ok) {
        if (error)
            *error = "collection unreadable";
        return TextResult::Rejected;
    }
    std::string next;
    int row = 0;
    std::string current;
    bool removed = false;
    bool changed = false;
    auto flush = [&](bool last) {
        if (changed)
            return;
        if (!current.empty() && current.back() == '\r')
            current.pop_back();
        if (current.empty() && !last) {
            next.push_back('\n');
            return;
        }
        if (!removed && row == index) {
            if (current != expected_line) {
                changed = true;
                current.clear();
                return;
            }
            removed = true;
            ++row;
            current.clear();
            return;
        }
        if (!current.empty() || !last) {
            next += current;
            next.push_back('\n');
            ++row;
        }
        current.clear();
    };
    for (char ch : body) {
        if (ch == '\n')
            flush(false);
        else
            current.push_back(ch);
    }
    if (!current.empty())
        flush(true);
    if (changed || !removed) {
        if (error)
            *error = changed ? "collection row changed" : "collection row missing";
        return TextResult::Rejected;
    }
#ifdef ZLYME_UI_HOST_TEST
    collection_hold_for_test();
#endif
    std::string live;
    if (read_regular(path, &live, kMaxBytes) != TextRead::Ok || live != body) {
        if (error)
            *error = "collection file changed";
        return TextResult::Rejected;
    }
    if (!volumes_match(volumes_file, owner, game_library, expected_owner_volume, expected_game_volume)) {
        if (error)
            *error = "collection volume unavailable";
        return TextResult::Rejected;
    }
    const auto published = publish_bytes(path, next, ".collection.XXXXXX", true, false, false, nullptr, error);
    if (published != TextResult::Published && published != TextResult::Uncertain)
        return published;
    if (!volumes_match(volumes_file, owner, game_library, expected_owner_volume, expected_game_volume)) {
        if (error)
            *error = "collection volume unavailable";
        return TextResult::Uncertain;
    }
    return published;
}

}  // namespace zlyme
