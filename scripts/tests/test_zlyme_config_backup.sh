#!/bin/sh
# Isolated configuration backup and staged restore. Synthetic credentials only.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
TOOL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-config-backup"
fail() { echo "config-backup: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/cfg/zlyme-ui" "$work/cfg/zlyme" "$work/cfg/vtree"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'raUsername=fixture\nraPassword=synthetic\n' > "$work/cfg/zlyme/ra-policy"
printf 'theme=dark\n' > "$work/cfg/vtree/config.ini"

export ZLYME_CONFIG_ROOT="$work/cfg"
export ZLYME_BACKUP_ROOT="$work/cfg/zlyme/backup"
export ZLYME_RESTORE_STAGE="$work/cfg/zlyme/restore-stage"
export ZLYME_BACKUP_ARCHIVE="$work/cfg/zlyme/backup/config.tar"
export ZLYME_RUN_DIR="$work/run"
mkdir -p "$ZLYME_RUN_DIR"

sh "$TOOL" backup > "$work/backup.out"
grep -qx 'credentials=included' "$work/backup.out" || fail "backup did not warn about credentials"
grep -qx 'warning=backup contains sensitive information' "$work/backup.out" || fail "confidentiality warning missing"
tar -tf "$ZLYME_BACKUP_ARCHIVE" | grep -qx 'zlyme/ra-policy' || fail "allowlisted credential file missing"

printf 'changed\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" stage-restore > "$work/stage.out"
grep -qx 'committed=no' "$work/stage.out" || fail "stage claimed a commit"
grep -qx 'changed' "$work/cfg/zlyme-ui/shell.conf" || fail "stage unpacked over live state"
sh "$TOOL" commit-restore > "$work/commit.out"
grep -qx 'restore=committed' "$work/commit.out" || fail "commit did not report restoration"
grep -qx 'zlyme-shell 1' "$work/cfg/zlyme-ui/shell.conf" || fail "commit did not publish staged shell.conf"
printf 'zlyme-shell 1\nclock=0\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
if sh "$TOOL" commit-restore >/dev/null 2>&1; then
	fail "second commit overwrote a later live edit"
fi
grep -qx 'clock=0' "$work/cfg/zlyme-ui/shell.conf" || fail "second commit changed live shell.conf"

# Traversal and unexpected members are refused.
mkdir -p "$work/bad"
printf 'nope\n' > "$work/bad/evil"
tar -C "$work/bad" -cf "$ZLYME_BACKUP_ARCHIVE" evil
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "unsafe archive member was accepted"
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

# Malformed owner data is refused before publication.
printf 'not-a-shell-file\n' > "$work/cfg/zlyme-ui/shell.conf"
if sh "$TOOL" backup >/dev/null 2>&1; then
	fail "malformed shell.conf was archived"
fi
printf 'zlyme-shell 1\nclock=maybe\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
if sh "$TOOL" backup >/dev/null 2>&1; then
	fail "owner-invalid shell.conf was archived"
fi

echo "config-backup ok"
