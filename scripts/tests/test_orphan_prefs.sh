#!/bin/sh
# Per-ROM preference cleanup. Does not touch /storage.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
CLEAN=$ROOT/package/system/zlyme-session/zlyme-game-cleanup.sh

fail() {
	echo "orphan prefs: $*" >&2
	exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$ROOT/package/system/zlyme-ui/src
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/zlyme-config-check" \
	"$src/config_check.cpp" "$src/shell_prefs.cpp" "$src/prefs.cpp" "$src/recents.cpp" \
	"$src/text_store.cpp" "$src/shell_appearance.cpp" "$src/theme_ids.cpp"
sd1=$work/sd1
sd2=$work/sd2
mkdir -p "$sd1/Roms/GB/nested" "$sd2/Roms/GB"
printf x > "$sd1/Roms/GB/nested/keep.gb"
printf x > "$sd2/Roms/GB/only.gb"
printf '%s\n' "$sd1" > "$work/libs"
printf '%s\tuuid-one\n%s\tuuid-two\n' "$sd1" "$sd2" > "$work/volumes"
prefs=$work/prefs.tsv
printf 'zlyme-prefs 1\nend\n' > "$prefs"
# $1 is the card and $2 the path below it.
add() {
	sed -i '$d' "$prefs"
	printf 'uuid-%s\t%s\tgambatte\nend\n' "$1" "$2" >> "$prefs"
}
add one Roms/GB/nested/keep.gb
add one Roms/GB/nested/gone.gb
add one Roms/GB/nested
add one Roms/GB
add two Roms/GB/only.gb
add two Roms/GB/missing.gb
add three Roms/GB/stick.gb

run() {
	ZLYME_CLEANUP_ROOT=$sd1 \
	ZLYME_LIBRARIES_FILE=$work/libs \
	ZLYME_LIBRARY_VOLUMES=$work/volumes \
	ZLYME_CONFIG_CHECK=$work/zlyme-config-check \
	ZLYME_UI_PREFS=$prefs \
	sh "$CLEAN" "$@"
}

# Only a game that is gone from a present card is an orphan.
out=$(run orphan-prefs --dry-run)
printf '%s\n' "$out" | head -n 1 | grep -qx 'COUNT=1' || fail "dry-run count: $out"
grep -q 'nested/gone.gb' "$prefs" || fail "dry-run rewrote the file"
run orphan-prefs >/dev/null
grep -q 'nested/gone.gb' "$prefs" && fail "an orphan row remained"
for row in 'uuid-one	Roms/GB/nested/keep.gb' 'uuid-one	Roms/GB/nested	' 'uuid-one	Roms/GB	' \
	'uuid-two	Roms/GB/only.gb' 'uuid-two	Roms/GB/missing.gb' 'uuid-three	Roms/GB/stick.gb'; do
	grep -qF "$row" "$prefs" || fail "a row that is not an orphan was removed: $row"
done

# The second card is inserted now.
printf '%s\n' "$sd1" "$sd2" > "$work/libs"
run orphan-prefs >/dev/null
grep -q 'only.gb' "$prefs" || fail "a present game on the second card was removed"
grep -q 'missing.gb' "$prefs" && fail "a missing game on the second card was kept"

# Repeated dry-run does not change a clean file.
stamp=$(stat -c %Y "$prefs")
run orphan-prefs --dry-run >/dev/null
[ "$(stat -c %Y "$prefs")" = "$stamp" ] || fail "dry-run touched a clean file"
run orphan-prefs >/dev/null
[ "$(stat -c %Y "$prefs")" = "$stamp" ] || fail "a clean cleanup rewrote the file"

# The replacement is created beside the preference file.
mkdir -p "$work/notmp"
add one Roms/GB/nested/also-gone.gb
TMPDIR=$work/notmp run orphan-prefs >/dev/null
grep -q 'also-gone.gb' "$prefs" && fail "cleanup depended on TMPDIR"
find "$work/notmp" -type f | grep -q . && fail "cleanup wrote through TMPDIR"

# A failed rename leaves the previous file in place.
add one Roms/GB/nested/later.gb
before=$(cat "$prefs")
cat > "$work/mv" <<'EOF'
#!/bin/sh
last=
for arg in "$@"; do
	last=$arg
done
if [ "${ZLYME_MV_FAIL:-0}" = 1 ] && [ "$last" = "${ZLYME_UI_PREFS:-}" ]; then
	exit 1
fi
exec /usr/bin/mv "$@"
EOF
chmod 755 "$work/mv"
if ZLYME_MV_FAIL=1 PATH="$work:$PATH" run orphan-prefs >/dev/null; then
	fail "preference rename failure was ignored"
fi
[ "$(cat "$prefs")" = "$before" ] || fail "failed rename replaced preferences"
grep -q 'later.gb' "$prefs" || fail "failed rename dropped the new row"

# A PATH that can run the cleanup, minus the tools a case is proving.
toolpath() {
	dest=$1
	shift
	mkdir -p "$dest"
	find "$dest" -mindepth 1 -exec rm -f {} +
	skip=" $* "
	for cmd in sh mkdir mktemp cat rm mv dirname basename grep find awk sed \
		cp ln ls stat readlink touch chmod tr wc head tail cmp env python3 flock; do
		case "$skip" in
			*" $cmd "*) continue ;;
		esac
		src=$(command -v "$cmd") || fail "host has no $cmd"
		ln -sf "$src" "$dest/$cmd"
	done
}

# Missing flock must not write. The row stays.
add one Roms/GB/nested/no-flock.gb
toolpath "$work/noflock" flock
if PATH="$work/noflock" run orphan-prefs >/dev/null; then
	fail "missing flock was accepted"
fi
grep -q 'no-flock.gb' "$prefs" || fail "missing flock still rewrote preferences"

# flock that cannot take the lock must not write.
add one Roms/GB/nested/bad-flock.gb
toolpath "$work/badflock"
rm -f "$work/badflock/flock"
cat > "$work/badflock/flock" << 'EOF'
#!/bin/sh
exit 1
EOF
chmod 755 "$work/badflock/flock"
if PATH="$work/badflock" run orphan-prefs >/dev/null; then
	fail "failed flock was accepted"
fi
grep -q 'bad-flock.gb' "$prefs" || fail "failed flock still rewrote preferences"

# Python is required for the file fsync. Do not rename without it.
add one Roms/GB/nested/no-py.gb
toolpath "$work/nopy" python3
if PATH="$work/nopy" run orphan-prefs >/dev/null; then
	fail "missing python3 was accepted"
fi
grep -q 'no-py.gb' "$prefs" || fail "missing python3 still rewrote preferences"
find "$(dirname "$prefs")" -name '.zlyme-prefs.*' ! -name '.zlyme-prefs.lock' | grep -q . && fail "missing python3 left a temporary preference"

# A file fsync error leaves the previous file and removes the temporary.
add one Roms/GB/nested/file-eio.gb
mkdir -p "$work/site"
cat > "$work/site/sitecustomize.py" << 'PY'
import os
import stat
import time

_real = os.fsync

def fsync(fd):
    mode = os.environ.get("ZLYME_TEST_FSYNC", "")
    isdir = stat.S_ISDIR(os.fstat(fd).st_mode)
    if mode == "slow-file" and not isdir:
        open(os.environ["ZLYME_FSYNC_MARK"], "w").close()
        time.sleep(0.8)
    if mode == "file-eio" and not isdir:
        raise OSError(5, "fsync")
    if mode == "dir-einval" and isdir:
        raise OSError(22, "fsync")
    if mode == "dir-eio" and isdir:
        raise OSError(5, "fsync")
    return _real(fd)

os.fsync = fsync
PY
if PYTHONPATH="$work/site" ZLYME_TEST_FSYNC=file-eio run orphan-prefs >/dev/null; then
	fail "file fsync error was accepted"
fi
grep -q 'file-eio.gb' "$prefs" || fail "file fsync error still rewrote preferences"
find "$(dirname "$prefs")" -name '.zlyme-prefs.*' ! -name '.zlyme-prefs.lock' | grep -q . && fail "file fsync error left a temporary preference"

# Linux 7.2 exFAT implements directory fsync. EINVAL is the VFS result
# when a filesystem has no fsync operation. The renamed file stays.
add one Roms/GB/nested/dir-einval.gb
PYTHONPATH="$work/site" ZLYME_TEST_FSYNC=dir-einval run orphan-prefs >/dev/null
grep -q 'dir-einval.gb' "$prefs" && fail "unsupported directory fsync rejected the write"

# A real directory fsync error is reported after the rename. The new file stays.
add one Roms/GB/nested/dir-eio.gb
if PYTHONPATH="$work/site" ZLYME_TEST_FSYNC=dir-eio run orphan-prefs >/dev/null; then
	fail "directory fsync EIO was ignored"
fi
grep -q 'dir-eio.gb' "$prefs" && fail "directory fsync EIO rolled back a completed rename"

# The lock is held across the file fsync, not only around the rename.
add one Roms/GB/nested/slow.gb
PYTHONPATH="$work/site" ZLYME_TEST_FSYNC=slow-file ZLYME_FSYNC_MARK="$work/mark" \
	run orphan-prefs >/dev/null &
held_pid=$!
i=0
while [ ! -f "$work/mark" ] && [ "$i" -lt 50 ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -f "$work/mark" ] || fail "slow fsync did not start"
if flock -n "$(dirname "$prefs")/.zlyme-prefs.lock" true; then
	fail "preference lock was not held during the write"
fi
wait "$held_pid"
grep -q 'slow.gb' "$prefs" && fail "locked write did not remove the orphan"

echo "orphan prefs ok"
