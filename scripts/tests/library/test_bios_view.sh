#!/bin/bash
# The BIOS files of all cards as one view for a launch.
# Bash, because dash has no descriptor above 9.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# The card of the game wins, and the cards are not changed
(
fresh
LIB="$ROOT/package/system/zlyme-session/zlyme-library.sh"
td=$work
main=$td/main
sd2="$td/sd two"
usb=$td/usb
mkdir -p "$main/Bios/GB" "$sd2/Bios/GB" "$usb/Bios/PS" \
	"$main/Bios/Nested Dir" "$sd2/Roms/Game Boy (GB)"
printf 'main-gb' > "$main/Bios/GB/gb_bios.bin"
printf 'sd-gb' > "$sd2/Bios/GB/gb_bios.bin"
printf 'usb-only' > "$usb/Bios/PS/scph1001.bin"
printf 'space' > "$main/Bios/Nested Dir/file name.bin"
printf 'rom' > "$sd2/Roms/Game Boy (GB)/game.gb"
printf '%s\n' "$main" "$sd2" "$usb" > "$td/libs"
sum_before=$(find "$main/Bios" "$sd2/Bios" "$usb/Bios" -type f -exec sha256sum {} \; | sort)
# shellcheck disable=SC1090
. "$LIB"
export ZLYME_LIBRARIES_FILE=$td/libs
export ZLYME_RUN_DIR=$td/run
export ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py
printf 'keep-fd10\n' > "$td/fd10-marker"
exec 10>>"$td/fd10-marker"
zlyme_library_for "$sd2/Roms/Game Boy (GB)/game.gb"
test "$(readlink /proc/self/fd/10)" = "$td/fd10-marker"
test ! -e /proc/self/fd/9
grep -F keep-fd10 "$td/fd10-marker" >/dev/null
exec 10>&-
test "${ZLYME_BIOS_SCANS:-0}" = 1
zlyme_library_for "$sd2/Roms/Game Boy (GB)/game.gb"
test "${ZLYME_RESOLVE_COUNT:-0}" = 1
test "${ZLYME_BIOS_SCANS:-0}" = 1
test -L "$td/run/bios/GB/gb_bios.bin"
test "$(cat "$td/run/bios/GB/gb_bios.bin")" = sd-gb
test "$(cat "$td/run/bios/PS/scph1001.bin")" = usb-only
test "$(cat "$td/run/bios/Nested Dir/file name.bin")" = space
sum_after=$(find "$main/Bios" "$sd2/Bios" "$usb/Bios" -type f -exec sha256sum {} \; | sort)
test "$sum_before" = "$sum_after"
mkdir -p "$main/Roms/Game Boy (GB)"
printf 'rom' > "$main/Roms/Game Boy (GB)/game.gb"
zlyme_library_for "$main/Roms/Game Boy (GB)/game.gb"
test "$(cat "$td/run/bios/GB/gb_bios.bin")" = main-gb
mkdir -p "$usb/Roms/Game Boy (GB)" "$usb/Bios/GB"
printf 'usb-gb' > "$usb/Bios/GB/gb_bios.bin"
printf 'rom' > "$usb/Roms/Game Boy (GB)/game.gb"
zlyme_library_for "$usb/Roms/Game Boy (GB)/game.gb"
test "$(cat "$td/run/bios/GB/gb_bios.bin")" = usb-gb
test -f "$td/run/bios/PS/scph1001.bin"
)

# One resolve for a launch, and a scan only when the winner changes
(
fresh
LIB="$ROOT/package/system/zlyme-session/zlyme-library.sh"
PY="$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py"
td=$work
main=$td/main
sd=$td/sd
mkdir -p "$main/Bios/GB" "$sd/Bios/GB" "$sd/Roms/Game Boy (GB)" \
	"$main/Roms/Game Boy Advance (GBA)" "$sd/Saves/GBA"
i=0
while [ "$i" -lt 200 ]; do
	printf 'b\n' > "$sd/Bios/GB/file$i.bin"
	i=$((i + 1))
done
printf 'win\n' > "$sd/Bios/GB/gb_bios.bin"
printf 'lose\n' > "$main/Bios/GB/gb_bios.bin"
printf 'r\n' > "$sd/Roms/Game Boy (GB)/game.gb"
printf 's\n' > "$sd/Saves/GBA/Quest.sav"
gba_rom=$main/Roms/Game\ Boy\ Advance\ \(GBA\)/Quest.gba
mkdir -p "$(dirname "$gba_rom")"
printf 'r\n' > "$gba_rom"
printf '%s\n' "$main" "$sd" > "$td/libs"
# shellcheck disable=SC1090
. "$LIB"
export ZLYME_LIBRARIES_FILE=$td/libs
export ZLYME_RUN_DIR=$td/run
export ZLYME_BIOS_PY=$PY
export EMU_TAG=GBA
zlyme_library_for "$gba_rom"
test "$ZLYME_RESOLVE_COUNT" = 1
test "$ZLYME_BIOS_SCANS" = 1
test "$(cat "$td/run/bios/GB/gb_bios.bin")" = lose
zlyme_library_for "$gba_rom"
test "$ZLYME_RESOLVE_COUNT" = 1
test "$ZLYME_BIOS_SCANS" = 1
test "$SAVES_PATH" = "$sd/Saves"
# existing save is on the other card
unset ZLYME_RESOLVED_ROM
zlyme_library_for "$gba_rom"
# BIOS cache still valid
test "$ZLYME_BIOS_SCANS" = 1
got=$(zlyme_save_root "$gba_rom" GBA)
test "$got" = "$sd"
# A second winning card gets its own view. Returning does not rescan.
unset ZLYME_RESOLVED_ROM
zlyme_library_for "$sd/Roms/Game Boy (GB)/game.gb"
test "$ZLYME_BIOS_SCANS" = 2
test "$(cat "$td/run/bios/GB/gb_bios.bin")" = win
unset ZLYME_RESOLVED_ROM
zlyme_library_for "$gba_rom"
test "$ZLYME_BIOS_SCANS" = 2
test "$(cat "$td/run/bios/GB/gb_bios.bin")" = lose

# PAK sources must not resolve again after pak-log
if grep -n zlyme_library_for "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PICO.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/P8.pak/launch.sh"; then
	echo "PICO/P8 resolve after pak-log" >&2
	exit 1
fi
if ! grep -q 'ZLYME_RESOLVED_ROM' "$ROOT/package/system/zlyme-session/ra-run.sh"; then
	echo "ra-run always resolves" >&2
	exit 1
fi
)

# A rescan does not delete a view that a launch is publishing
(
fresh
libsh=$ROOT/package/system/zlyme-session/zlyme-library.sh
storage=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-storage
if grep -q 'rm -rf /run/zlyme/bios-cache' "$storage"; then
	echo "storage still deletes the BIOS cache" >&2
	exit 1
fi
grep -q 'bios-generation' "$storage"
grep -q 'bios-generation' "$libsh"

mkdir -p "$work/run" "$work/card/Bios" "$work/py"
printf '%s\n' "$work/card" > "$work/libs"
cat > "$work/py/slow.py" << 'EOF'
#!/usr/bin/env python3
import os, sys, time
stage = sys.argv[1]
os.makedirs(stage, exist_ok=True)
open(os.path.join(stage, "building"), "w").write("1")
time.sleep(1)
open(os.path.join(stage, ".zlyme-ready"), "w").write("ok")
EOF
chmod +x "$work/py/slow.py"

# shellcheck disable=SC1090
. "$libsh"
export ZLYME_RUN_DIR=$work/run
export ZLYME_LIBRARIES_FILE=$work/libs
export ZLYME_BIOS_PY=$work/py/slow.py

zlyme_bios_view "$work/card" &
pid=$!
sleep 0.2
# What a rescan does: bump the generation and drop only the symlink.
n=0
if [ -r "$work/run/bios-generation" ]; then
	n=$(tr -cd '0-9' < "$work/run/bios-generation")
fi
printf '%s\n' "$((n + 1))" > "$work/run/bios-generation"
rm -f "$work/run/bios"
wait "$pid"
# The in-flight view finished. Its staging directory was not removed.
ready=$(find "$work/run/bios-cache" -name .zlyme-ready | head -n 1)
test -n "$ready"
test -f "$(dirname "$ready")/building"

# A second resolve sees the new generation and builds another view.
zlyme_bios_view "$work/card"
nready=$(find "$work/run/bios-cache" -name .zlyme-ready | wc -l)
test "$nready" -ge 2
)

echo "$suite ok"
