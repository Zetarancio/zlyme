#pragma once

#include "prefs.h"

#include <atomic>
#include <string>
#include <vector>

// Recently played games. Separate from prefs.tsv.
//
// Grammar, schema 1:
//   zlyme-recents 1\n
//   <volume> \t <relative> \t <attempt> [\t <field> ...]\n
//   end\n
// The first row is the newest confirmed launch. At most 20 rows.
// The attempt is the launch id, not a clock reading. A repeated attempt
// does not move a row. A missing, "-", or ambiguous volume is not a row.

namespace zlyme {

enum class RecentsStatus { Absent, Ready, Invalid, Newer, Unreadable };

struct RecentRow {
    std::string volume;
    std::string relative;
    std::string attempt;
    std::vector<std::string> extra;
};

struct RecentsFile {
    RecentsStatus status = RecentsStatus::Absent;
    std::vector<RecentRow> rows;
};

struct LaunchReceipt {
    bool ok = false;
    std::string attempt;
    std::string volume;
    std::string relative;
    std::string tag;
    std::string emulator;
};

RecentsFile load_recents(const std::string& path);
PublishResult publish_recents(const std::string& path, const std::vector<RecentRow>& rows, std::string* error);
// Identity is volume plus relative path. Native rows win. At most 20 rows.
bool merge_recents_files(const std::string& live, const std::string& recovered, const std::string& out,
                         std::string* error);
LaunchReceipt load_receipt(const std::string& path);

// Publish the confirmed launch, then remove the receipt. A failed publish
// leaves the receipt in place. An attempt already stored is removed
// without rewriting the order.
void consume_launch_receipt(const std::string& recents_path, const std::string& receipt_path);

std::string recents_live_path();
std::string receipt_live_path();
void load_recents_cache();
// Reload the live table without consuming a leftover receipt.
void reload_recents_cache();
// Drop a leftover native receipt so Clear Recents cannot restore the list.
bool discard_launch_receipt();
RecentsFile recents_snapshot();
int recents_count();

#ifdef ZLYME_UI_HOST_TEST
void recents_set_fault(PrefsFault fault);
#endif

}  // namespace zlyme
