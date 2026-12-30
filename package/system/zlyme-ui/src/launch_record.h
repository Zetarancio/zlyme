#pragma once

#include <string>

namespace zlyme {

// Atomic ZLYME1 record. pak-launch.sh reads it. A rejected record does not replace dest.
bool write_launch_record(const std::string& dest, const std::string& exe, const std::string& rom,
                         std::string* error);

}  // namespace zlyme
