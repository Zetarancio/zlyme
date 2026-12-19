#pragma once

#include <string>

namespace zlyme {

// Reads one session error record and removes it. Only the two fixed
// kinds are accepted. Any other body is discarded and returns empty.
std::string take_session_error(const std::string& path);

}  // namespace zlyme
