#!/bin/sh
# Which card holds the saves of a game.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
LIB="$ROOT/package/system/zlyme-session/zlyme-library.sh"
CLEAN="$ROOT/package/system/zlyme-session/zlyme-game-cleanup.sh"
td=$work
main=$td/main
sd2="$td/sd two"
usb=$td/usb
mkdir -p "$main/Roms/Game Boy (GB)" "$sd2/Roms/Game Boy (GB)" "$usb/Roms/Game Boy (GB)"
printf '%s\n' "$main" "$sd2" "$usb" > "$td/libs"
# shellcheck disable=SC1090
. "$LIB"
export ZLYME_LIBRARIES_FILE=$td/libs
export ZLYME_RUN_DIR=$td/run
export ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py

mkdir -p "$main/Saves/GBA" "$sd2/Saves/GBA" "$usb/Saves/GBA" \
	"$main/Roms/Game Boy Advance (GBA)" \
	"$sd2/Roms/Game Boy Advance (GBA)" \
	"$usb/Roms/Game Boy Advance (GBA)"
rom=$sd2/Roms/Game\ Boy\ Advance\ \(GBA\)/Quest.gba
printf 'r' > "$rom"
# no saves -> ROM card
got=$(zlyme_save_root "$rom" GBA)
test "$got" = "$sd2"
# empty dir does not count
mkdir -p "$main/Saves/GBA"
got=$(zlyme_save_root "$rom" GBA)
test "$got" = "$sd2"
# save only on another card
printf 's' > "$main/Saves/GBA/Quest.sav"
got=$(zlyme_save_root "$rom" GBA)
test "$got" = "$main"
# ROM card plus another card -> ROM card
printf 's' > "$sd2/Saves/GBA/Quest.sav"
got=$(zlyme_save_root "$rom" GBA)
test "$got" = "$sd2"
# unrelated files on the ROM card, exact save on USB
rm -f "$sd2/Saves/GBA/Quest.sav" "$main/Saves/GBA/Quest.sav"
printf 'other' > "$sd2/Saves/GBA/Other.sav"
printf 'exact' > "$usb/Saves/GBA/Quest.srm"
got=$(zlyme_save_root "$rom" GBA)
test "$got" = "$usb"
# standalone-style directory with no ROM-named file
rm -f "$usb/Saves/GBA/Quest.srm" "$sd2/Saves/GBA/Other.sav"
mkdir -p "$usb/Saves/PSP/SAVEDATA"
printf 'mem' > "$usb/Saves/PSP/SAVEDATA/ULUS.ppst"
psp=$sd2/Roms/Sony\ PlayStation\ Portable\ \(PSP\)/Game.iso
mkdir -p "$(dirname "$psp")"
printf 'i' > "$psp"
got=$(zlyme_save_root "$psp" PSP)
test "$got" = "$usb"

# per-ROM delete follows the selected root only
export ZLYME_LIBRARY_SH="$LIB"
export ZLYME_CLEANUP_ROOT=$main
export ZLYME_RECENT_FILE=$td/recent.txt
: > "$ZLYME_RECENT_FILE"
printf 'only' > "$main/Saves/GBA/Quest.sav"
rm -rf "$sd2/Saves/GBA" "$usb/Saves/GBA"
dry=$("$CLEAN" rom "$rom" --dry-run)
printf '%s\n' "$dry" | grep -q '^COUNT='
printf '%s\n' "$dry" | grep -Fq "$main/Saves/GBA/Quest.sav"
if printf '%s\n' "$dry" | grep -q "$sd2/Saves"; then
	echo "delete planned the ROM card save dir" >&2
	exit 1
fi
test -f "$rom"
test -f "$main/Saves/GBA/Quest.sav"
# both copies: only the ROM card
mkdir -p "$sd2/Saves/GBA" "$usb/Saves/GBA"
printf 'romcard' > "$sd2/Saves/GBA/Quest.sav"
printf 'other' > "$usb/Saves/GBA/Quest.sav"
dry=$("$CLEAN" rom "$rom" --dry-run)
printf '%s\n' "$dry" | grep -q '^COUNT='
printf '%s\n' "$dry" | grep -Fq "$sd2/Saves/GBA/Quest.sav"
if printf '%s\n' "$dry" | grep -Fq "$usb/Saves/GBA/Quest.sav"; then
	echo "delete planned a non-selected card" >&2
	exit 1
fi
if printf '%s\n' "$dry" | grep -Fq "$main/Saves/GBA/Quest.sav"; then
	echo "delete planned the losing copy" >&2
	exit 1
fi
test -f "$rom"
test -f "$sd2/Saves/GBA/Quest.sav"
test -f "$usb/Saves/GBA/Quest.sav"
test -f "$main/Saves/GBA/Quest.sav"

echo "$suite ok"
