#pragma once

#include <string>

namespace zlyme {

// Reads one bounded regular-file session error record and removes it
// only from a trusted parent directory. Only the two fixed kinds are
// accepted. Any other body is discarded and returns empty.
std::string take_session_error(const std::string& path);

}  // namespace zlyme
