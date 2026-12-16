#pragma once

#include <cstddef>
#include <string>

// Shared bounded read and atomic replace for one text table.
// The caller owns the grammar. A temporary name is never a live file.

namespace zlyme {

enum class TextRead { Ok, Absent, Unreadable, Invalid };
enum class TextResult { Published, Uncertain, Rejected, IoError };
enum class TextFault { None, ZeroWrite, Fsync, Rename, DirOpen, DirSync };

TextRead read_regular(const std::string& path, std::string* body, std::size_t max_bytes);

// live_ready is true when the current file may be replaced.
// live_unreadable refuses before the rename and leaves the previous bytes.
// live_blocked refuses because the live file is not a writable schema.
TextResult publish_bytes(const std::string& path, const std::string& body, const std::string& temp_prefix,
                         bool live_ready, bool live_unreadable, bool live_blocked, TextFault* fault,
                         std::string* error);

}  // namespace zlyme
