#!/bin/sh
# Session start seeds stock emulator files once and leaves the older
# frontend's files alone. Scratch trees only.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-persist: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/share/emu-defaults/flycast" "$work/share/retroarch/config/GB"
for file in emu-defaults/flycast/emu.cfg emu-defaults/ppsspp.ini emu-defaults/controls.ini \
	retroarch/retroarch.cfg retroarch/config/GB/GB.opt; do
	printf 'stock %s\n' "$file" > "$work/share/$file"
done
seed() {
	ZLYME_STOCK_ROOT=$work/card ZLYME_STOCK_SHARE=$work/share \
		sh "$ROOT/package/system/zlyme-session/zlyme-stock-seed" seed
}

old=$work/card/.config/nextui/shared
mkdir -p "$old"
printf 'screentimeout=9\n' > "$old/minuisettings.txt"
seed
for file in flycast/emu.cfg ppsspp/PSP/SYSTEM/ppsspp.ini ppsspp/PSP/SYSTEM/controls.ini \
	retroarch/retroarch.cfg retroarch/config/GB/GB.opt; do
	[ -s "$work/card/.config/$file" ] || fail "$file was not seeded"
done
printf 'mine\n' > "$work/card/.config/flycast/emu.cfg"
seed
[ "$(cat "$work/card/.config/flycast/emu.cfg")" = mine ] || fail "a second start replaced a user file"
[ "$(cat "$old/minuisettings.txt")" = screentimeout=9 ] || fail "the seed changed an older setting"
[ "$(find "$work/card/.config/nextui" -type f | wc -l)" = 1 ] || fail "the seed wrote to the older tree"
echo "native persist ok"
