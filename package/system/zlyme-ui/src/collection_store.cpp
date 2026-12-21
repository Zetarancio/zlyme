#include "collection_store.h"

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace zlyme {
namespace {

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
                          std::string* error) {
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
    if (!body.empty() && body.back() != '\n')
        body.push_back('\n');
    body += line;
    body.push_back('\n');
    return publish_bytes(path, body, ".collection.XXXXXX", true, false, false, nullptr, error);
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
                                const std::string& expected_line, std::string* error) {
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
    return publish_bytes(path, next, ".collection.XXXXXX", true, false, false, nullptr, error);
}

}  // namespace zlyme
