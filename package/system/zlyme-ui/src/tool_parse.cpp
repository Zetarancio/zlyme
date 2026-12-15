#include "os_status.h"

#include <string>

namespace zlyme {
namespace {

std::string line_value(const std::string& line, const char* key) {
    const std::string prefix = std::string(key) + "=";
    if (line.size() < prefix.size() || line.compare(0, prefix.size(), prefix) != 0)
        return {};
    return line.substr(prefix.size());
}

}  // namespace

bool parse_tool_number(const CommandResult& result, int max_value, int* value) {
    if (value == nullptr)
        return false;
    *value = -1;
    if (!result.finished || result.killed || result.truncated || result.io_error ||
        result.kill_failed || result.wait_failed || result.status != 0)
        return false;
    std::string text = result.output;
    if (!text.empty() && text.back() == '\n')
        text.pop_back();
    if (!text.empty() && text.back() == '\r')
        text.pop_back();
    if (text.empty())
        return false;
    std::int64_t parsed = 0;
    for (char ch : text) {
        if (ch < '0' || ch > '9')
            return false;
        parsed = parsed * 10 + (ch - '0');
        if (parsed > max_value)
            return false;
    }
    *value = static_cast<int>(parsed);
    return true;
}

LinkState parse_link_line(const std::string& text, const char* key) {
    if (key == nullptr || key[0] == '\0')
        return LinkState::Unknown;
    std::string line;
    int count = 0;
    std::string current;
    auto flush = [&] {
        if (current.empty())
            return;
        count += 1;
        line = current;
        current.clear();
    };
    for (char ch : text) {
        if (ch == '\n' || ch == '\r')
            flush();
        else
            current.push_back(ch);
    }
    flush();
    if (count != 1)
        return LinkState::Unknown;
    const std::string value = line_value(line, key);
    if (value == "connected")
        return LinkState::Connected;
    if (value == "disconnected")
        return LinkState::Disconnected;
    if (value == "off")
        return LinkState::Off;
    if (value == "unavailable")
        return LinkState::Unavailable;
    return LinkState::Unknown;
}

void parse_power_status(const std::string& text, bool* known, int* capacity, int* charging) {
    if (known == nullptr || capacity == nullptr || charging == nullptr)
        return;
    *known = false;
    *capacity = -1;
    *charging = -1;
    bool saw_capacity = false;
    bool saw_charging = false;
    std::string current;
    auto flush = [&] {
        if (current.empty())
            return;
        if (current.compare(0, 9, "capacity=") == 0) {
            if (saw_capacity) {
                *known = false;
                *capacity = -1;
                current.clear();
                return;
            }
            saw_capacity = true;
            const std::string value = current.substr(9);
            if (value == "unknown") {
                *known = false;
                *capacity = -1;
            } else {
                int parsed = 0;
                bool ok = !value.empty() && value.size() <= 3;
                for (char ch : value) {
                    if (!ok)
                        break;
                    if (ch < '0' || ch > '9') {
                        ok = false;
                        break;
                    }
                    parsed = parsed * 10 + (ch - '0');
                    if (parsed > 100)
                        ok = false;
                }
                if (ok) {
                    *known = true;
                    *capacity = parsed;
                } else {
                    *known = false;
                    *capacity = -1;
                }
            }
        } else if (current.compare(0, 9, "charging=") == 0) {
            if (saw_charging) {
                *charging = -1;
                current.clear();
                return;
            }
            saw_charging = true;
            const std::string value = current.substr(9);
            if (value == "0")
                *charging = 0;
            else if (value == "1")
                *charging = 1;
            else
                *charging = -1;
        }
        current.clear();
    };
    for (char ch : text) {
        if (ch == '\n' || ch == '\r')
            flush();
        else
            current.push_back(ch);
    }
    flush();
}

bool clock_text_ok(const std::string& text) {
    if (text.size() != 5 || text[2] != ':')
        return false;
    for (int i = 0; i < 5; ++i) {
        if (i == 2)
            continue;
        if (text[static_cast<size_t>(i)] < '0' || text[static_cast<size_t>(i)] > '9')
            return false;
    }
    const int hour = (text[0] - '0') * 10 + (text[1] - '0');
    const int minute = (text[3] - '0') * 10 + (text[4] - '0');
    return hour <= 23 && minute <= 59;
}

}  // namespace zlyme
