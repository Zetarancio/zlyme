#!/bin/sh
# Isolated directory-based configuration backup and staged restore.
# Synthetic configuration and credentials only.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
TOOL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-config-backup"

cc -Wall -Wextra -Werror -std=c11 -o "$work/zlyme-tar-inspect" \
	"$ROOT/package/system/zlyme-config/zlyme-tar-inspect.c"
src=$ROOT/package/system/zlyme-ui/src
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/zlyme-config-check" \
	"$src/config_check.cpp" "$src/shell_prefs.cpp" "$src/prefs.cpp" "$src/recents.cpp" \
	"$src/text_store.cpp" "$src/shell_appearance.cpp" "$src/theme_ids.cpp"

# The restore asks whether the frontend runs. The answer belongs to the suite and
# not to this host, where another suite may run the shell.
mkdir -p "$work/idle"
printf '#!/bin/sh\n[ -e "%s/frontend-runs" ]\n' "$work" > "$work/idle/pidof"
chmod 0755 "$work/idle/pidof"
PATH=$work/idle:$PATH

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
touch "$work/frontend-runs"
if sh "$TOOL" commit-restore > /dev/null 2> "$work/running.err"; then
	fail "a restore was committed under a running frontend"
fi
grep -q 'frontend is still running' "$work/running.err" || fail "the refusal under a running frontend has another reason"
grep -qx 'changed' "$work/cfg/zlyme-ui/shell.conf" || fail "a refused commit changed live state"
rm "$work/frontend-runs"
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

# A name that leaves the configuration, or one that starts at the root.
python3 - "$ZLYME_BACKUP_ARCHIVE" "$work" << 'PY'
import io, sys, tarfile
for index, name in enumerate(("zlyme-ui/../../escaped", "/escaped", "./zlyme-ui/./a")):
    with tarfile.open("%s/unsafe.%d" % (sys.argv[2], index), "w", format=tarfile.USTAR_FORMAT) as tar:
        member = tarfile.TarInfo("placeholder")
        member.name = name
        member.size = 1
        tar.addfile(member, io.BytesIO(b"x"))
PY
for unsafe in "$work"/unsafe.*; do
	cp "$unsafe" "$ZLYME_BACKUP_ARCHIVE"
	if sh "$TOOL" stage-restore >/dev/null 2>"$work/unsafe-reason"; then
		fail "an unsafe archive member was accepted: $(tar -tf "$unsafe" 2>/dev/null)"
	fi
	grep -q 'unsafe archive member' "$work/unsafe-reason" || fail "an unsafe member has another reason: $(cat "$work/unsafe-reason")"
done
[ ! -e "$work/escaped" ] && [ ! -e "$work/cfg/escaped" ] || fail "an unsafe member was unpacked"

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
sh "$TOOL" stage-restore | grep -qx 'restore=staged' || fail "the staged copy was not enough to continue"
sh "$TOOL" commit-restore >/dev/null || fail "the staged copy did not finish the restore"
grep -qx one "$work/cfg/aaa-first" || fail "a file written after the interruption was reported as restored"
grep -qx two "$work/cfg/zzz-last" || fail "an empty file was reported as restored"
grep -qx 'live one' "$quar/aaa-first" || fail "the saved file from before the restore was replaced"
mv "$work/archive.away" "$ZLYME_BACKUP_ARCHIVE"

# The card lost the unpacked files, or the whole stage, before the restore was
# finished. The sealed copy or the archive brings them back.
for lost in "$ZLYME_RESTORE_STAGE" "$ZLYME_RESTORE_STAGE/aaa-first" "$ZLYME_RESTORE_META"; do
	sh "$TOOL" stage-restore >/dev/null
	printf 'half\n' > "$work/cfg/aaa-first"
	printf 'status=committing\ngeneration=%s\nquarantine=%s\n' "$gen" "$quar" > "$ZLYME_BACKUP_ROOT/restore.partial"
	rm -rf "$lost"
	sh "$TOOL" stage-restore | grep -qx 'restore=staged' || fail "a restore without ${lost##*/} could not be continued"
	sh "$TOOL" commit-restore >/dev/null || fail "a restore without ${lost##*/} did not finish"
	grep -qx one "$work/cfg/aaa-first" || fail "a restore without ${lost##*/} lost a file"
done
rm -f "$work/cfg/aaa-first" "$work/cfg/zzz-last"

# An interrupted backup leaves its unfinished file, and the next one removes it.
: > "$ZLYME_BACKUP_ROOT/config.AbC123"
sh "$TOOL" backup >/dev/null
[ ! -e "$ZLYME_BACKUP_ROOT/config.AbC123" ] && [ -f "$ZLYME_BACKUP_ARCHIVE" ] || fail "an unfinished backup stayed"

# Malformed configuration can be preserved. Restore of invalid critical data is refused.
printf 'zlyme-shell 1\nclock=maybe\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" backup >/dev/null || fail "owner-invalid shell.conf could not be preserved"
if sh "$TOOL" stage-restore >/dev/null 2>&1; then
	fail "owner-invalid shell.conf was staged for restore"
fi

# The archive that zlyme44 wrote: .config packed with tar -acf. It is converted
# into a native one, and the ordinary restore does the rest.
# zlyme44 ran BusyBox "tar -acf", which writes a plain archive under this name.
old_tar() { tar -C "$1" -cf "$ZLYME_LEGACY_BACKUP" .config; }
old=$work/old/.config
new_old() {
	rm -rf "$work/old" "$ZLYME_BACKUP_ARCHIVE"
	mkdir -p "$old/nextui/shared/.minui" "$old/nextui/shared/Pico-8-native" "$old/zlyme" "$old/ssh" \
		"$old/nextui/my355/wine-prefix/drive_c" "$old/nextui/my355/wine-prefix/dosdevices"
	printf 'showclock=0\nraUsername=player\nraToken=secret\n' > "$old/nextui/shared/minuisettings.txt"
	printf 'pico\n' > "$old/nextui/shared/Pico-8-native/Game [!].p8"
	printf 'exe\n' > "$old/nextui/my355/wine-prefix/drive_c/a.exe"
	ln -s ../drive_c "$old/nextui/my355/wine-prefix/dosdevices/c:"
	printf 'network={}\n' > "$old/wpa_supplicant.conf"
	printf 'key\n' > "$old/ssh/host_key"
}
export ZLYME_LEGACY_BACKUP="$work/zlyme-backup.tar.gz"
printf '#!/bin/sh\nexec python3 "%s" "%s" "$@"\n' "$ROOT/scripts/tests/lib/migrate_45.py" \
	"$ROOT/package/system/zlyme-migrate-45/zlyme-migrate-45" > "$work/migrate"
chmod +x "$work/migrate"
export ZLYME_MIGRATE_BIN="$work/migrate"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'raUsername=live\n' > "$work/cfg/zlyme/ra-policy"
new_old
sh "$TOOL" status | grep -qx 'backup=absent' || fail "a missing backup was reported"
old_tar "$work/old"
sum=$(sha256sum < "$ZLYME_LEGACY_BACKUP")
sh "$TOOL" status | grep -qx 'backup=zlyme44' || fail "the zlyme44 backup is not reported"
sh "$TOOL" stage-restore 2>/dev/null | grep -qx 'restore=staged' || fail "the zlyme44 backup was not staged"
grep -qx 'clock=1' "$work/cfg/zlyme-ui/shell.conf" && grep -qx raUsername=live "$work/cfg/zlyme/ra-policy" ||
	fail "the conversion wrote over live state"
[ ! -e "$work/cfg/paks" ] || fail "the conversion moved live PAK folders"
sh "$TOOL" commit-restore >/dev/null || fail "the zlyme44 backup was not restored"
grep -qx 'clock=0' "$work/cfg/zlyme-ui/shell.conf" || fail "the zlyme44 settings were not converted"
grep -qx raUsername=player "$work/cfg/zlyme/ra-policy" && grep -qx raToken=secret "$work/cfg/zlyme/ra-policy" ||
	fail "the zlyme44 account was not converted"
grep -qx pico "$work/cfg/paks/shared/Pico-8-native/Game [!].p8" || fail "a PAK file was not restored"
grep -qx exe "$work/cfg/paks/home/wine-prefix/drive_c/a.exe" || fail "the Wine prefix was not restored"
[ ! -e "$work/cfg/paks/home/wine-prefix/dosdevices/c:" ] || fail "a link was restored"
grep -qx 'network={}' "$work/cfg/wpa_supplicant.conf" && grep -qx key "$work/cfg/ssh/host_key" ||
	fail "a file that did not need a conversion was lost"
[ "$sum" = "$(sha256sum < "$ZLYME_LEGACY_BACKUP")" ] || fail "the zlyme44 backup was changed"
sh "$TOOL" status | grep -qx 'backup=present' || fail "the converted backup was not kept"
# Somebody who opened the file on a computer may have packed it again.
new_old
tar -C "$work/old" -cf - .config | gzip -c > "$ZLYME_LEGACY_BACKUP"
sh "$TOOL" stage-restore 2>/dev/null | grep -qx 'restore=staged' || fail "a compressed zlyme44 backup was not staged"
# A backup of a card that already had a finished conversion.
new_old
mkdir -p "$old/zlyme-ui"
printf 'schema_version=1\nsource_version=zlyme44\nstatus=committed\n' > "$old/zlyme-ui/migration"
old_tar "$work/old"
sh "$TOOL" stage-restore 2>/dev/null | grep -qx 'restore=staged' || fail "a backup with a finished record was not staged"

# Refusals leave no archive and touch nothing.
refused() {
	rm -f "$ZLYME_BACKUP_ARCHIVE"
	before=$(find "$work/cfg" -type f ! -path '*/zlyme/restore-*' -exec sha256sum {} + | sort)
	if sh "$TOOL" stage-restore >/dev/null 2>&1; then
		fail "$1 was accepted"
	fi
	[ ! -e "$ZLYME_BACKUP_ARCHIVE" ] || fail "$1 left an archive"
	[ "$before" = "$(find "$work/cfg" -type f ! -path '*/zlyme/restore-*' -exec sha256sum {} + | sort)" ] ||
		fail "$1 changed the live configuration"
}
new_old
ln -s /etc/passwd "$old/ssh/link"
old_tar "$work/old"
refused "a link outside dosdevices"
new_old
old_tar "$work/old"
cp "$ZLYME_LEGACY_BACKUP" "$work/whole"
gzip -c "$work/whole" | head -c 300 > "$ZLYME_LEGACY_BACKUP"
refused "a truncated compressed archive"
# Cut inside a file, and between two files.
for size in 1700 2048; do
	head -c "$size" "$work/whole" > "$ZLYME_LEGACY_BACKUP"
	refused "an archive that ends after $size bytes"
done
printf 'not an archive\n' > "$ZLYME_LEGACY_BACKUP"
refused "another file"
# The record of the backup would replace the good one of this card.
for record in 'schema_version=2\nstatus=committed\n' 'garbage\n' 'schema_version=1\nstatus=pending\n'; do
	new_old
	mkdir -p "$old/zlyme-ui"
	printf "$record" > "$old/zlyme-ui/migration"
	old_tar "$work/old"
	refused "a backup with the record $record"
done
python3 - "$ZLYME_LEGACY_BACKUP" << 'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz", format=tarfile.GNU_FORMAT) as tar:
    for name in (".config/ok", ".config/../../escaped"):
        info = tarfile.TarInfo(name)
        info.size = 2
        tar.addfile(info, io.BytesIO(b"x\n"))
PY
refused "a path that leaves the folder"
[ ! -e "$work/escaped" ] && [ ! -e "$work/cfg/zlyme/escaped" ] || fail "a file left the stage"
new_old
old_tar "$work/old"
ZLYME_BACKUP_MAX_BYTES=4096 refused "an archive over the limit"
printf '#!/bin/sh\nexit 1\n' > "$work/migrate"
refused "a backup that could not be converted"
rm -f "$ZLYME_LEGACY_BACKUP"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
sh "$TOOL" backup >/dev/null || fail "no backup is possible after the refusals"
sh "$TOOL" stage-restore >/dev/null || fail "the native backup was not staged"

# The live-restore bypass cannot apply to the real configuration directory.
if ZLYME_CONFIG_ROOT=/storage/.config ZLYME_RESTORE_ALLOW_LIVE=1 sh "$TOOL" commit-restore >"$work/live.out" 2>"$work/live.err"; then
	fail "live restore bypass was accepted for /storage/.config"
fi
grep -q 'live restore bypass is refused for /storage/.config' "$work/live.err" ||
	fail "live restore refusal did not name the real configuration directory ($(cat "$work/live.err"))"

echo "$suite ok"
