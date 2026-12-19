#include "session_error.h"

#include <fstream>
#include <unistd.h>

namespace zlyme {

std::string take_session_error(const std::string& path) {
    std::ifstream in(path);
    if (!in)
        return {};
    std::string header;
    std::string kind;
    std::string end;
    std::string extra;
    const bool shaped = static_cast<bool>(std::getline(in, header)) &&
                        static_cast<bool>(std::getline(in, kind)) &&
                        static_cast<bool>(std::getline(in, end)) &&
                        !std::getline(in, extra);
    in.close();
    unlink(path.c_str());
    if (!shaped || header != "zlyme-ui-error 1" || end != "end")
        return {};
    if (kind == "kind=launch-rejected")
        return "Launch rejected";
    if (kind == "kind=pak-failed")
        return "Game could not start";
    return {};
}

}  // namespace zlyme
