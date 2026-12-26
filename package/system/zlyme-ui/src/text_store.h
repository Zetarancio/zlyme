#pragma once

#include <cstddef>
#include <string>
#include <vector>

// Shared bounded read and atomic replace for one text table.
// The caller owns the grammar. A temporary name is never a live file.

namespace zlyme {

enum class TextRead { Ok, Absent, Unreadable, Invalid };
enum class TextResult { Published, Uncertain, Rejected, IoError };
enum class TextFault { None, ZeroWrite, Fsync, Rename, DirOpen, DirSync };

bool text_utf8_ok(const std::string& text);
bool text_unescape(const std::string& in, std::string* out);
std::string text_escape(const std::string& in);
bool text_split_fields(const std::string& line, std::vector<std::string>* fields);

// Decimal schema after prefix, or -1. The caller keeps its own prefix and maximum.
int text_schema_of(const std::string& line, const char* prefix);

TextRead read_regular(const std::string& path, std::string* body, std::size_t max_bytes);

// live_ready is true when the current file may be replaced.
// live_unreadable refuses before the rename and leaves the previous bytes.
// live_blocked refuses because the live file is not a writable schema.
TextResult publish_bytes(const std::string& path, const std::string& body, const std::string& temp_prefix,
                         bool live_ready, bool live_unreadable, bool live_blocked, TextFault* fault,
                         std::string* error);

}  // namespace zlyme
