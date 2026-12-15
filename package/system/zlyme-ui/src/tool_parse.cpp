#include "os_status.h"

namespace zlyme {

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

}  // namespace zlyme
