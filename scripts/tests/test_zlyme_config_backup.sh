#!/bin/sh
# Isolated directory-based configuration backup and staged restore.
# Synthetic configuration and credentials only.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
TOOL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-config-backup"
fail() { echo "config-backup: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc -Wall -Wextra -Werror -std=c11 -o "$work/zlyme-tar-inspect" \
	"$ROOT/package/system/zlyme-config/zlyme-tar-inspect.c"
src=$ROOT/package/system/zlyme-ui/src
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/zlyme-config-check" \
	"$src/config_check.cpp" "$src/shell_prefs.cpp" "$src/prefs.cpp" "$src/recents.cpp" \
	"$src/text_store.cpp" "$src/shell_appearance.cpp" "$src/theme_ids.cpp"

mkdir -p "$work/cfg/zlyme-ui" "$work/cfg/zlyme" "$work/cfg/vtree" \
	"$work/cfg/app dir" "$work/cfg/.hidden" "$work/cfg/empty-dir" "$work/cfg/.meta"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'zlyme-appearance 1\ntheme\tdefault\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/cfg/zlyme-ui/appearance.tsv"
printf 'raUsername=fixture\nraPassword=synthetic\n' > "$work/cfg/zlyme/ra-policy"
printf 'theme=dark\n' > "$work/cfg/vtree/config.ini"
printf 'keep-me\n' > "$work/cfg/app dir/file name.txt"
printf 'hidden\n' > "$work/cfg/.hidden/value"
printf 'malformed-but-valuable\n' > "$work/cfg/zlyme-ui/unknown.cfg"
printf 'unicode\n' > "$work/cfg/café.txt"
printf 'top-level names file\n' > "$work/cfg/names"
printf 'user meta\n' > "$work/cfg/.meta/keep"
printf 'dots-ok\n' > "$work/cfg/file..name"

export ZLYME_CONFIG_ROOT="$work/cfg"
export ZLYME_BACKUP_ROOT="$work/cfg/zlyme/backup"
export ZLYME_RESTORE_STAGE="$work/cfg/zlyme/restore-stage"
export ZLYME_RESTORE_META="$work/cfg/zlyme/restore-meta"
export ZLYME_BACKUP_ARCHIVE="$work/cfg/zlyme/backup/config.tar"
export ZLYME_RUN_DIR="$work/run"
export ZLYME_TAR_INSPECT="$work/zlyme-tar-inspect"
export ZLYME_CONFIG_CHECK="$work/zlyme-config-check"
mkdir -p "$ZLYME_RUN_DIR" "$ZLYME_BACKUP_ROOT"
"$work/zlyme-config-check" appearance "$work/cfg/zlyme-ui/appearance.tsv" || fail "valid appearance.tsv was rejected"

sh "$TOOL" backup > "$work/backup.out"
grep -qx 'credentials=included' "$work/backup.out" || fail "backup did not warn about credentials"
"$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' zlyme/ra-policy$' || fail "credential file missing"
"$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' app dir/file name.txt$' || fail "spaced filename missing"
"$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' .hidden/value$' || fail "hidden file missing"
"$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' empty-dir$' || fail "empty directory missing"
"$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' .meta/keep$' || fail "user .meta directory missing"
"$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' file..name$' || fail "filename containing two dots was rejected"
if "$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' zlyme/backup/'; then
	fail "backup archive included itself"
fi

printf 'changed\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'newer-live\n' > "$work/cfg/zlyme-ui/later.cfg"
sh "$TOOL" stage-restore > "$work/stage.out"
grep -qx 'committed=no' "$work/stage.out" || fail "stage claimed a commit"
grep -qx 'changed' "$work/cfg/zlyme-ui/shell.conf" || fail "stage unpacked over live state"
[ -d "$ZLYME_RESTORE_STAGE" ] && [ -d "$ZLYME_RESTORE_META" ] || fail "payload and metadata were not separated"
sh "$TOOL" commit-restore > "$work/commit.out"
grep -qx 'restore=committed' "$work/commit.out" || fail "commit did not report restoration"
grep -qx 'zlyme-shell 1' "$work/cfg/zlyme-ui/shell.conf" || fail "commit did not publish staged shell.conf"
grep -qx 'user meta' "$work/cfg/.meta/keep" || fail "restore omitted a user .meta file"
grep -qx 'newer-live' "$work/cfg/zlyme-ui/later.cfg" || fail "restore deleted a file absent from the archive"
[ -d "$work/cfg/empty-dir" ] || fail "empty directory was not restored"
quar=$(find "$ZLYME_BACKUP_ROOT" -maxdepth 1 -type d -name 'restore-quarantine.*' | head -n 1)
[ -n "$quar" ] && [ -f "$quar/zlyme-ui/shell.conf" ] || fail "quarantine did not keep the relative hierarchy"
printf 'zlyme-shell 1\nclock=0\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
if sh "$TOOL" commit-restore >/dev/null 2>&1; then
	fail "second commit overwrote a later live edit"
fi

# Symlink members are refused before extraction.
mkdir -p "$work/dup/zlyme-ui"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/dup/zlyme-ui/shell.conf"
ln -s shell.conf "$work/dup/zlyme-ui/appearance.tsv"
tar -C "$work/dup" -cf "$ZLYME_BACKUP_ARCHIVE" zlyme-ui/appearance.tsv
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "symlink archive member was accepted"
fi

# BusyBox tar continues after one empty header. Inspection must too.
mkdir -p "$work/gap/zlyme-ui"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/gap/zlyme-ui/shell.conf"
ln -s shell.conf "$work/gap/zlyme-ui/appearance.tsv"
tar -C "$work/gap" -cf "$work/gap/plain.tar" zlyme-ui/shell.conf zlyme-ui/appearance.tsv
python3 - << PY
from pathlib import Path
plain = Path("$work/gap/plain.tar").read_bytes()
Path("$ZLYME_BACKUP_ARCHIVE").write_bytes((b"\0" * 512) + plain)
PY
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "symlink after one empty tar header was accepted"
fi

# Duplicate members are refused before extraction.
tar -C "$work/dup" -cf "$ZLYME_BACKUP_ARCHIVE" zlyme-ui/shell.conf zlyme-ui/shell.conf
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "duplicate archive member was accepted"
fi

# Truncated archives and incomplete payloads are refused.
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" backup >/dev/null
python3 - << PY
from pathlib import Path
p = Path("$ZLYME_BACKUP_ARCHIVE")
data = p.read_bytes()
p.write_bytes(data[:600])
PY
if "$ZLYME_TAR_INSPECT" "$ZLYME_BACKUP_ARCHIVE" >/dev/null 2>&1; then
	fail "truncated archive was accepted"
fi
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "truncated archive was staged"
fi

# A changed live archive after staging must not replace the sealed candidate.
sh "$TOOL" backup >/dev/null
sh "$TOOL" stage-restore >/dev/null
printf 'changed-after-stage\n' >> "$ZLYME_BACKUP_ARCHIVE"
if sh "$TOOL" commit-restore >/dev/null 2>&1; then
	fail "changed archive was committed"
fi

# An interrupted journal is not replaced by a retry.
printf 'status=committing\n' > "$ZLYME_BACKUP_ROOT/restore.partial"
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "stage erased interrupted restore evidence"
fi
[ -f "$ZLYME_BACKUP_ROOT/restore.partial" ] || fail "interrupted journal was removed"
rm -f "$ZLYME_BACKUP_ROOT/restore.partial"

# The same backup can finish an interrupted restore. What the first run saved
# from the live files is kept.
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'one\n' > "$work/cfg/aaa-first"
printf 'two\n' > "$work/cfg/zzz-last"
sh "$TOOL" backup >/dev/null
printf 'live one\n' > "$work/cfg/aaa-first"
printf 'live two\n' > "$work/cfg/zzz-last"
sh "$TOOL" stage-restore >/dev/null
rm -f "$work/cfg/zzz-last"
mkdir "$work/cfg/zzz-last"
if sh "$TOOL" commit-restore >/dev/null 2>&1; then
	fail "a restore over a directory succeeded"
fi
rmdir "$work/cfg/zzz-last"
printf 'live two\n' > "$work/cfg/zzz-last"
gen=$(sha256sum "$ZLYME_BACKUP_ARCHIVE" | cut -d' ' -f1)
quar=$ZLYME_BACKUP_ROOT/restore-quarantine.interrupted
mkdir -p "$quar"
printf 'live one\n' > "$quar/aaa-first"
printf 'one\n' > "$work/cfg/aaa-first"
printf 'status=committing\ngeneration=%s\nquarantine=%s\npublished=aaa-first\n' "$gen" "$quar" \
	> "$ZLYME_BACKUP_ROOT/restore.partial"
sh "$TOOL" stage-restore | grep -qx 'restore=staged' || fail "an interrupted restore could not be continued"
sh "$TOOL" commit-restore >/dev/null || fail "an interrupted restore did not finish"
grep -qx two "$work/cfg/zzz-last" || fail "the rest of the backup was not restored"
grep -qx 'live one' "$quar/aaa-first" || fail "the first run's saved file was replaced"
grep -qx 'live two' "$quar/zzz-last" || fail "a replaced live file was not saved"
[ ! -e "$ZLYME_BACKUP_ROOT/restore.partial" ] || fail "a finished restore left its journal"

# A restore that is cut off at any rename or removal can be finished, and a
# backup is possible after it.
mkdir "$work/cutbin"
for tool in mv rm; do
	cat > "$work/cutbin/$tool" << EOF
#!/bin/sh
n=\$(cat "$work/cut")
echo \$((n - 1)) > "$work/cut"
[ "\$n" -gt 0 ] || { kill -9 \$PPID; exit 1; }
exec $(command -v $tool) "\$@"
EOF
	chmod +x "$work/cutbin/$tool"
done
sh "$TOOL" stage-restore >/dev/null
sh "$TOOL" commit-restore >/dev/null
cut=0
while :; do
	printf 'live one\n' > "$work/cfg/aaa-first"
	sh "$TOOL" stage-restore >/dev/null || fail "stage before cut $cut"
	echo "$cut" > "$work/cut"
	st=0
	PATH="$work/cutbin:$PATH" sh "$TOOL" commit-restore >/dev/null 2>&1 || st=$?
	if [ "$st" != 0 ]; then
		sh "$TOOL" stage-restore >/dev/null || fail "a restore cut at step $cut cannot be continued"
		sh "$TOOL" commit-restore >/dev/null || fail "a restore cut at step $cut does not finish"
	fi
	grep -qx one "$work/cfg/aaa-first" || fail "cut $cut lost a file of the backup"
	sh "$TOOL" backup >/dev/null || fail "no backup is possible after cut $cut"
	[ "$st" != 0 ] || break
	cut=$((cut + 1))
done
[ "$cut" -gt 5 ] || fail "only $cut cuts were tried"
: > "$ZLYME_BACKUP_ROOT/restore.partial"
sh "$TOOL" stage-restore >/dev/null || fail "an empty journal blocked the restore"

# Zlyme can start between the two runs and write a restored file, and a power
# cut can leave one empty. A backup in between does not replace the one that is
# still needed, and the staged copy is enough to finish.
printf 'live one\n' > "$work/cfg/aaa-first"
sh "$TOOL" stage-restore >/dev/null
gen=$(sha256sum "$ZLYME_BACKUP_ARCHIVE" | cut -d' ' -f1)
quar=$ZLYME_BACKUP_ROOT/restore-quarantine.written
mkdir -p "$quar"
printf 'live one\n' > "$quar/aaa-first"
printf 'written after the start\n' > "$work/cfg/aaa-first"
: > "$work/cfg/zzz-last"
printf 'status=committing\ngeneration=%s\nquarantine=%s\npublished=aaa-first\npublished=zzz-last\n' "$gen" "$quar" \
	> "$ZLYME_BACKUP_ROOT/restore.partial"
if sh "$TOOL" backup >/dev/null 2>&1; then
	fail "a half restored configuration replaced the backup"
fi
[ "$(sha256sum "$ZLYME_BACKUP_ARCHIVE" | cut -d' ' -f1)" = "$gen" ] || fail "a refused backup changed the archive"
mv "$ZLYME_BACKUP_ARCHIVE" "$work/archive.away"
printf 'other\n' > "$ZLYME_BACKUP_ARCHIVE"
sh "$TOOL" stage-restore | grep -qx 'restore=staged' || fail "the staged copy was not enough to continue"
sh "$TOOL" commit-restore >/dev/null || fail "the staged copy did not finish the restore"
grep -qx one "$work/cfg/aaa-first" || fail "a file written after the interruption was reported as restored"
grep -qx two "$work/cfg/zzz-last" || fail "an empty file was reported as restored"
grep -qx 'live one' "$quar/aaa-first" || fail "the saved file from before the restore was replaced"
mv "$work/archive.away" "$ZLYME_BACKUP_ARCHIVE"
rm -f "$work/cfg/aaa-first" "$work/cfg/zzz-last"

# Malformed configuration can be preserved. Restore of invalid critical data is refused.
printf 'zlyme-shell 1\nclock=maybe\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" backup >/dev/null || fail "owner-invalid shell.conf could not be preserved"
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "owner-invalid shell.conf was staged for restore"
fi

# The live-restore bypass cannot apply to the real configuration directory.
if ZLYME_CONFIG_ROOT=/storage/.config ZLYME_RESTORE_ALLOW_LIVE=1 sh "$TOOL" commit-restore >"$work/live.out" 2>"$work/live.err"; then
	fail "live restore bypass was accepted for /storage/.config"
fi
grep -q 'live restore bypass is refused for /storage/.config' "$work/live.err" ||
	fail "live restore refusal did not name the real configuration directory ($(cat "$work/live.err"))"

echo "config-backup ok"
