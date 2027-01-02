#pragma once

#include "text_store.h"

#include <string>
#include <vector>

// Per-game emulator preferences. One file, no second store.
//
// Grammar, schema 1:
//   zlyme-prefs 1\n
//   <volume> \t <relative> \t <emulator> [\t <field> ...]\n
//   end\n
// UTF-8, LF, no NUL, no raw CR. A line is at most 1024 bytes without its
// LF. The file is at most 64 KiB. Fields escape \\, \t, \n, and \r.
// The key is volume + relative. A duplicate key, a missing end line, or a
// broken escape is invalid. Extra fields are kept. Schema 2 or higher is
// read-only when the same grammar still parses. A symlink is not a file.
//
// Publication:
//   Published  — the candidate replaced the live file. Directory sync
//                succeeded, or this filesystem does not support it.
//   Uncertain  — the rename succeeded and a later directory sync failed.
//                The new bytes are the live file. Durability is not claimed.
//   Rejected   — the candidate or the live file was not publishable.
//                The previous live bytes stay.
//   IoError    — a write failed before rename. The previous live bytes stay.
// Power loss on exFAT is not established.

namespace zlyme {

enum class PrefsStatus { Absent, Ready, Invalid, Newer, Unreadable };

struct PrefsRow {
    std::string volume;
    std::string relative;
    std::string emulator;
    std::vector<std::string> extra;
};

struct PrefsFile {
    PrefsStatus status = PrefsStatus::Absent;
    std::vector<PrefsRow> rows;
};

enum class PublishResult { Published, Uncertain, Rejected, IoError };

PublishResult as_publish_result(TextResult result);

PrefsFile load_prefs(const std::string& path);
PublishResult publish_prefs(const std::string& path, const std::vector<PrefsRow>& rows, std::string* error);
// Exclusive lock beside the live table. The caller holds it across a
// read-modify-write. fd is -1 when locking fails.
bool lock_prefs_table(const std::string& path, int* fd);
void unlock_prefs_table(int fd);
// Native keys win. A malformed or newer live table is refused.
bool merge_prefs_files(const std::string& live, const std::string& recovered, const std::string& out,
                       std::string* error);

// A unique volume id and a relative path with no empty, "." or ".." segment.
bool preference_key_ok(const std::string& volume, const std::string& relative);

const PrefsRow* find_pref(const PrefsFile& file, const std::string& volume, const std::string& relative);
// ROM, then nearest folder, then the system folder. Empty when none apply.
const PrefsRow* resolve_pref(const PrefsFile& file, const std::string& volume, const std::string& relative,
                             const std::string& system_relative);
// Emulator and governor inherit independently. An inherit or empty field
// does not hide a parent value for that field.
std::string resolve_emulator(const PrefsFile& file, const std::string& volume, const std::string& relative,
                             const std::string& system_relative);
std::string resolve_governor(const PrefsFile& file, const std::string& volume, const std::string& relative,
                             const std::string& system_relative);
std::string pref_governor(const PrefsRow& row);
bool governor_ok(const std::string& id);

#ifdef ZLYME_UI_HOST_TEST
enum class PrefsFault { None, ZeroWrite, Fsync, Rename, DirOpen, DirSync };
TextFault text_fault_of(PrefsFault fault);
void prefs_set_fault(PrefsFault fault);
#endif

}  // namespace zlyme
