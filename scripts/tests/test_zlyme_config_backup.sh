#!/bin/sh
# Isolated directory-based configuration backup and staged restore.
# Synthetic configuration and credentials only.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
TOOL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-config-backup"
fail() { echo "config-backup: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/cfg/zlyme-ui" "$work/cfg/zlyme" "$work/cfg/vtree" \
	"$work/cfg/app dir" "$work/cfg/.hidden"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'raUsername=fixture\nraPassword=synthetic\n' > "$work/cfg/zlyme/ra-policy"
printf 'theme=dark\n' > "$work/cfg/vtree/config.ini"
printf 'keep-me\n' > "$work/cfg/app dir/file name.txt"
printf 'hidden\n' > "$work/cfg/.hidden/value"
printf 'malformed-but-valuable\n' > "$work/cfg/zlyme-ui/unknown.cfg"
printf 'unicode\n' > "$work/cfg/café.txt"
printf 'top-level names file\n' > "$work/cfg/names"

export ZLYME_CONFIG_ROOT="$work/cfg"
export ZLYME_BACKUP_ROOT="$work/cfg/zlyme/backup"
export ZLYME_RESTORE_STAGE="$work/cfg/zlyme/restore-stage"
export ZLYME_BACKUP_ARCHIVE="$work/cfg/zlyme/backup/config.tar"
export ZLYME_RUN_DIR="$work/run"
mkdir -p "$ZLYME_RUN_DIR" "$ZLYME_BACKUP_ROOT"

sh "$TOOL" backup > "$work/backup.out"
grep -qx 'credentials=included' "$work/backup.out" || fail "backup did not warn about credentials"
grep -qx 'warning=backup contains sensitive information' "$work/backup.out" || fail "confidentiality warning missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx 'zlyme/ra-policy' || fail "credential file missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx 'app dir/file name.txt' || fail "spaced filename missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx '.hidden/value' || fail "hidden file missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx 'zlyme-ui/unknown.cfg' || fail "unknown file missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx 'café.txt' || fail "non-ASCII filename missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx 'names' || fail "top-level names file missing"
if tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -q 'zlyme/backup/'; then
	fail "backup archive included itself"
fi

printf 'changed\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'newer-live\n' > "$work/cfg/zlyme-ui/later.cfg"
sh "$TOOL" stage-restore > "$work/stage.out"
grep -qx 'committed=no' "$work/stage.out" || fail "stage claimed a commit"
grep -qx 'changed' "$work/cfg/zlyme-ui/shell.conf" || fail "stage unpacked over live state"
sh "$TOOL" commit-restore > "$work/commit.out"
grep -qx 'restore=committed' "$work/commit.out" || fail "commit did not report restoration"
grep -qx 'zlyme-shell 1' "$work/cfg/zlyme-ui/shell.conf" || fail "commit did not publish staged shell.conf"
grep -qx 'top-level names file' "$work/cfg/names" || fail "restore omitted a file named names"
grep -qx 'newer-live' "$work/cfg/zlyme-ui/later.cfg" || fail "restore deleted a file absent from the archive"
printf 'zlyme-shell 1\nclock=0\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
if sh "$TOOL" commit-restore >/dev/null 2>&1; then
	fail "second commit overwrote a later live edit"
fi
grep -qx 'clock=0' "$work/cfg/zlyme-ui/shell.conf" || fail "second commit changed live shell.conf"

# Traversal and unexpected members are refused.
mkdir -p "$work/bad"
printf 'nope\n' > "$work/bad/evil"
tar -C "$work/bad" -cf "$ZLYME_BACKUP_ARCHIVE" ../evil 2>/dev/null || tar -C "$work" -cf "$ZLYME_BACKUP_ARCHIVE" bad/../cfg/zlyme-ui/shell.conf
# Recreate a traversal name explicitly.
mkdir -p "$work/trav"
printf 'nope\n' > "$work/trav/file"
tar -C "$work/trav" -cf "$ZLYME_BACKUP_ARCHIVE" --transform 's,^,../,' file 2>/dev/null || true
if tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -q '\.\.'; then
	if sh "$TOOL" stage-restore >/dev/null 2>&1; then
		fail "traversal archive member was accepted"
	fi
fi

# Duplicate members are refused.
mkdir -p "$work/dup/zlyme-ui"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/dup/zlyme-ui/shell.conf"
tar -C "$work/dup" -cf "$ZLYME_BACKUP_ARCHIVE" zlyme-ui/shell.conf zlyme-ui/shell.conf
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "duplicate archive member was accepted"
fi

# A symlink member is refused.
ln -s shell.conf "$work/dup/zlyme-ui/appearance.tsv"
tar -C "$work/dup" -cf "$ZLYME_BACKUP_ARCHIVE" zlyme-ui/appearance.tsv
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "symlink archive member was accepted"
fi

# Malformed configuration can be preserved. Restore of invalid critical data is refused.
printf 'not-a-shell-file\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" backup > "$work/malformed.out" || fail "malformed shell.conf could not be preserved"
sh "$TOOL" stage-restore >/dev/null 2>&1 && fail "invalid critical restore data was staged" || true
printf 'zlyme-shell 1\nclock=maybe\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" backup >/dev/null || fail "owner-invalid shell.conf could not be preserved"
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "owner-invalid shell.conf was staged for restore"
fi

# A symlink in the live tree refuses backup.
ln -s ra-policy "$work/cfg/zlyme/link-policy"
if sh "$TOOL" backup >/dev/null 2>&1; then
	fail "live symlink was archived"
fi

echo "config-backup ok"
