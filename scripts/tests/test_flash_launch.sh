#!/bin/sh
# Flash is a stock emulator. The SWF's library is the data root.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "flash-launch: $*" >&2; exit 1; }
dirs=$ROOT/package/system/nextui/rom-dirs.txt
exts=$ROOT/package/system/nextui/rom-exts.txt
pak=$ROOT/package/system/zlyme-emu-paks/paks/Emus/FLASH.pak/launch.sh
grep -F -q 'Flash (FLASH)' "$dirs"
grep -F -q 'FLASH: swf' "$exts"
test -f "$pak"
test ! -d "$ROOT/package/system/zlyme-emu-paks/paks/Emus/RUFFLE.pak"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for root in "$work/storage" "$work/sd2" "$work/media/OTG"; do
	mkdir -p "$root/Roms/Flash (FLASH)"
	printf 'swf' > "$root/Roms/Flash (FLASH)/Game.swf"
	printf '%s\n' "$root" >> "$work/libs"
done
libsh=$ROOT/package/system/zlyme-session/zlyme-library.sh
mkdir -p "$work/os"
launch() {
	rom=$1
	ZLYME_RUFFLE_DRY=1 ZLYME_STATE_ROOT=$work/os \
		ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
		ZLYME_LIBRARY_SH=$libsh ZLYME_LIBRARIES_FILE=$work/libs \
		ZLYME_RUN_DIR=$work/run \
		ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
		ROM=$rom "$pak" "$rom"
}
check() {
	root=$1
	out=$2
	printf '%s\n' "$out" | grep -F -q "library=$root"
	printf '%s\n' "$out" | grep -F -q "romroot=$root"
	printf '%s\n' "$out" | grep -F -q "flash=$root/Roms/Flash (FLASH)"
	printf '%s\n' "$out" | grep -F -q "rom=$root/Roms/Flash (FLASH)/Game.swf"
	printf '%s\n' "$out" | grep -F -q "data=$root/Saves/FLASH/flash_data"
	test -f "$root/Roms/Flash (FLASH)/Game.swf"
	test ! -e "$root/Saves/FLASH/flash"
	test ! -d "$work/os/.config/ruffle/logs"
}
out=$(launch "$work/storage/Roms/Flash (FLASH)/Game.swf")
check "$work/storage" "$out"
out=$(launch "$work/sd2/Roms/Flash (FLASH)/Game.swf")
check "$work/sd2" "$out"
out=$(launch "$work/media/OTG/Roms/Flash (FLASH)/Game.swf")
check "$work/media/OTG" "$out"
grep -q '/tmp/zlyme-ruffle/logs' "$pak"
grep -q 'RUFFLE_AUX_LOG_DIR=$cfg/logs' "$pak"
grep -q 'mkdir -p "$data" "$cfg/logs" "$RUFFLE_AUX_LOG_DIR"' "$pak"

# A missing library helper must not invent a card.
rc=0
ZLYME_RUFFLE_DRY=1 ZLYME_STATE_ROOT=$work/os \
	ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$work/missing-lib ZLYME_LIBRARIES_FILE=$work/libs \
	ROM="$work/storage/Roms/Flash (FLASH)/Game.swf" \
	"$pak" "$work/storage/Roms/Flash (FLASH)/Game.swf" >/dev/null 2>"$work/missing.err" || rc=$?
[ "$rc" -ne 0 ] || fail "FLASH continued without a library helper"

# An existing SWF outside the listed libraries is not the OS card.
mkdir -p "$work/unknown"
printf 'swf' > "$work/unknown/Game.swf"
rc=0
ZLYME_RUFFLE_DRY=1 ZLYME_STATE_ROOT=$work/os \
	ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$libsh ZLYME_LIBRARIES_FILE=$work/libs \
	ZLYME_RUN_DIR=$work/run \
	ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
	ROM="$work/unknown/Game.swf" \
	"$pak" "$work/unknown/Game.swf" >"$work/unknown.out" 2>"$work/unknown.err" || rc=$?
[ "$rc" -ne 0 ] || fail "FLASH accepted a SWF outside the listed libraries"
grep -q 'library is unknown' "$work/unknown.err" || fail "FLASH did not reject the unknown library ($(cat "$work/unknown.err"))"
grep -q '^library=' "$work/unknown.out" && fail "FLASH invented a library for an unknown SWF"

# Native frontend must not call show.elf for a missing SWF.
mkdir -p "$work/bin" "$work/frontend"
printf 'name=zlyme-ui\n' > "$work/frontend/frontend"
cat > "$work/bin/show.elf" <<'EOF'
#!/bin/sh
printf 'show\n' > "$SHOW_CALLED"
EOF
chmod +x "$work/bin/show.elf"
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-called ZLYME_RUFFLE_DRY=0 \
	ZLYME_FRONTEND_MARKER=$work/frontend/frontend \
	ZLYME_STATE_ROOT=$work/os ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$libsh ZLYME_LIBRARIES_FILE=$work/libs \
	"$pak" >/dev/null 2>"$work/noswf.err" || rc=$?
[ "$rc" -ne 0 ] || fail "FLASH accepted a missing SWF"
[ ! -e "$work/show-called" ] || fail "native FLASH called show.elf"
# NextUI keeps the toast when the native marker is absent.
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-called-nextui ZLYME_RUFFLE_DRY=0 \
	ZLYME_FRONTEND_MARKER=$work/frontend/missing \
	ZLYME_STATE_ROOT=$work/os ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$libsh ZLYME_LIBRARIES_FILE=$work/libs \
	"$pak" >/dev/null 2>"$work/noswf-nextui.err" || rc=$?
[ "$rc" -ne 0 ] || fail "FLASH accepted a missing SWF on NextUI"
[ -e "$work/show-called-nextui" ] || fail "NextUI FLASH skipped show.elf"
# Session selection wins over the image marker.
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-override-nextui ZLYME_RUFFLE_DRY=0 \
	ZLYME_SESSION_FRONTEND=nextui.elf ZLYME_FRONTEND_MARKER=$work/frontend/frontend \
	ZLYME_STATE_ROOT=$work/os ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$libsh ZLYME_LIBRARIES_FILE=$work/libs \
	"$pak" >/dev/null 2>"$work/noswf-override.err" || rc=$?
[ "$rc" -ne 0 ] || fail "FLASH accepted a missing SWF under NextUI override"
[ -e "$work/show-override-nextui" ] || fail "NextUI override on a native marker skipped show.elf"
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-override-native ZLYME_RUFFLE_DRY=0 \
	ZLYME_SESSION_FRONTEND=zlyme-ui ZLYME_FRONTEND_MARKER=$work/frontend/missing \
	ZLYME_STATE_ROOT=$work/os ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$libsh ZLYME_LIBRARIES_FILE=$work/libs \
	"$pak" >/dev/null 2>"$work/noswf-native-override.err" || rc=$?
[ "$rc" -ne 0 ] || fail "FLASH accepted a missing SWF under native override"
[ ! -e "$work/show-override-native" ] || fail "native override on a product marker called show.elf"

echo "flash launch ok"
