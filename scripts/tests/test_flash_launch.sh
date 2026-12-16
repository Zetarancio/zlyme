#!/bin/sh
# Flash is a stock emulator. The SWF's library is the data root.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
dirs=$ROOT/package/system/nextui/rom-dirs.txt
exts=$ROOT/package/system/nextui/rom-exts.txt
pak=$ROOT/package/system/nextui/paks/Emus/FLASH.pak/launch.sh
grep -F -q 'Flash (FLASH)' "$dirs"
grep -F -q 'FLASH: swf' "$exts"
test -f "$pak"
test ! -d "$ROOT/package/system/nextui/paks/Emus/RUFFLE.pak"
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
echo "flash launch ok"
