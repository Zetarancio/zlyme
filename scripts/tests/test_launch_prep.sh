#!/bin/sh
# Library preparation runs when logging is off, missing, or unwritable.
# An unknown ROM is not the OS card. A second source does not prepare twice.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
PREP=$ROOT/package/system/zlyme-session/launch-prep.sh
LOG=$ROOT/package/system/nextui/zlyme/pak-log.sh
LIB=$ROOT/package/system/nextui/zlyme/zlyme-library.sh
GB=$ROOT/package/system/nextui/paks/Emus/GB.pak/launch.sh
fail() { echo "launch-prep: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/lib/Roms/GB" "$work/bin"
printf '%s\n' "$work/lib" > "$work/libs"
printf 'x' > "$work/lib/Roms/GB/game.gb"

# No ROM is a successful launch with nothing to resolve.
if ! ROM= ZLYME_LAUNCH_PREP_SH=$PREP sh -c '. "$1"' sh "$PREP"; then
	fail "a launch without a ROM failed preparation"
fi

# Missing library helper fails a ROM launch.
rc=0
ROM=/tmp/game.gb ZLYME_LIBRARY_SH=$work/missing-lib \
	sh -c '. "$1"' sh "$PREP" || rc=$?
[ "$rc" -ne 0 ] || fail "a missing library helper continued"

# Unknown path does not become /storage.
rc=0
out=$(ROM=/tmp/not-a-library/game.gb \
	ZLYME_LIBRARY_SH=$LIB \
	ZLYME_LIBRARIES_FILE=$work/libs \
	sh -c '. "$1"' sh "$PREP" 2>&1) || rc=$?
[ "$rc" -ne 0 ] || fail "an unknown library continued"
printf '%s\n' "$out" | grep -q '/storage' && fail "an unknown library selected the OS card" || true

# The registered library resolves, and a second source does not do it again.
cat > "$work/count-lib.sh" << EOF
zlyme_library_for() {
	n=\$(cat "$work/count" 2>/dev/null || printf 0)
	n=\$((n + 1))
	printf '%s\n' "\$n" > "$work/count"
	export BIOS_PATH=/b SAVES_PATH=/s
	return 0
}
EOF
ROM="$work/lib/Roms/GB/game.gb" \
	ZLYME_LIBRARY_SH=$work/count-lib.sh \
	sh -c '. "$1"; . "$1"' sh "$PREP"
[ "$(cat "$work/count")" = 1 ] || fail "preparation ran twice ($(cat "$work/count"))"

# Logging off still prepares. An unwritable log does not skip it.
mkdir -p "$work/logs"
printf '%s\n' x > "$work/notdir"
rc=0
ROM="$work/lib/Roms/GB/game.gb" \
	ZLYME_LAUNCH_PREP_SH=$PREP \
	ZLYME_LIBRARY_SH=$LIB \
	ZLYME_LIBRARIES_FILE=$work/libs \
	ZLYME_RUN_DIR=$work/run \
	ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
	ZLYME_LOG_ROOT=$work/notdir \
	sh -c '. "$1"; printf "%s\n" "$BIOS_PATH"' sh "$LOG" >"$work/bios.out" || rc=$?
[ "$rc" -eq 0 ] || fail "an unwritable log skipped preparation"
grep -q "$work/run/bios-cache" "$work/bios.out" || fail "preparation did not set the BIOS path ($(cat "$work/bios.out"))"

# The stock launcher calls preparation even when pak-log.sh is absent.
grep -q 'ZLYME_LAUNCH_PREP_SH' "$GB" || fail "GB does not call launch preparation"
rc=0
ROM="$work/lib/Roms/GB/game.gb" \
	ZLYME_LAUNCH_PREP_SH=$PREP \
	ZLYME_LIBRARY_SH=$work/missing-lib \
	sh "$GB" "$work/lib/Roms/GB/game.gb" || rc=$?
[ "$rc" -ne 0 ] || fail "GB continued when preparation failed"

echo "launch prep ok"
