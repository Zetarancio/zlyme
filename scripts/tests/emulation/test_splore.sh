#!/bin/sh
# The Splore entry of Pico-8.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# Splore belongs to the runtime owner
(
fresh
BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-pico-splore"
art=$work/art.png
printf 'png' > "$art"
export ZLYME_PICO_ART="$art"
export ZLYME_PICO_ROMDIR="$work/Pico-8 (PICO)"
export ZLYME_PICO_SHARED="$work/native"
export ZLYME_PICO_RUNTIME="$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh"
export ZLYME_PICO_LIBRARIES="$work/libs"
mkdir -p "$work/native/cdata" "$work/native/bbs" "$work/native/data" \
	"$work/storage/Bios/PICO"
printf 'bin' > "$work/storage/Bios/PICO/pico8_64"
printf 'dat' > "$work/storage/Bios/PICO/pico8.dat"
printf '%s\n' "$work/storage" > "$work/libs"
printf 'keep' > "$work/native/cdata/user"
"$BIN"
test -f "$work/Pico-8 (PICO)/000) Splore.p8"
test -f "$work/native/splore-installed"
printf 'changed' > "$work/Pico-8 (PICO)/000) Splore.p8"
"$BIN"
grep -q changed "$work/Pico-8 (PICO)/000) Splore.p8"
grep -q keep "$work/native/cdata/user"
if grep -q seed_splore "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PICO.pak/launch.sh"; then
	echo "PICO.pak still seeds Splore" >&2
	exit 1
fi
if grep -q zlyme-pico-splore "$ROOT/package/system/zlyme-session/zlyme-session"; then
	echo "session still owns Splore" >&2
	exit 1
fi
grep -q 'rescan_libraries' "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-storage"
grep -q 'fake08' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PICO.pak/launch.sh"
grep -q 'native' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/P8.pak/launch.sh"
grep -q -- '-root_path' "$ROOT/package/emulators/pico8/start_pico8.sh"
grep -q -- '-splore' "$ROOT/package/emulators/pico8/start_pico8.sh"
if grep -q 'rm .*cdata' "$ROOT/package/emulators/pico8/start_pico8.sh"; then
	echo "pico launcher deletes cdata" >&2
	exit 1
fi
)

# The entry follows the library that holds the runtime
(
fresh
BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-pico-splore"
RT="$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh"
art=$work/art.png
printf 'png' > "$art"
main=$work/storage
sd2=$work/sd2
export ZLYME_PICO_ART=$art
export ZLYME_PICO_RUNTIME=$RT
export ZLYME_PICO_LIBRARIES=$work/libs
export ZLYME_PICO_SHARED=$work/native
unset ZLYME_PICO_ROMDIR
mkdir -p "$work/native" "$main/Roms" "$sd2/Roms"

pair() {
	root=$1
	mkdir -p "$root/Bios/PICO"
	printf 'bin' > "$root/Bios/PICO/pico8_64"
	printf 'dat' > "$root/Bios/PICO/pico8.dat"
}
unpair() {
	rm -rf "$1/Bios/PICO"
}

# runtime only on the main card
pair "$main"
printf '%s\n' "$main" > "$work/libs"
"$BIN"
cmp -s "$art" "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
test ! -e "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"

# runtime only on SD2
unpair "$main"
rm -f "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
pair "$sd2"
printf '%s\n' "$main" "$sd2" > "$work/libs"
"$BIN"
cmp -s "$art" "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
test ! -e "$main/Roms/Pico-8 (PICO)/000) Splore.p8"

# both: the first library in the list owns the one row
pair "$main"
"$BIN"
cmp -s "$art" "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
test ! -e "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"

# SD2 arrives after a boot that only knew /storage
unpair "$main"
rm -f "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
printf '%s\n' "$main" > "$work/libs"
"$BIN"
test ! -e "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
test ! -e "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
printf '%s\n' "$main" "$sd2" > "$work/libs"
"$BIN"
cmp -s "$art" "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"

# card already listed at the first run
rm -f "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
"$BIN"
cmp -s "$art" "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"

# Runtime disappears while the card is still a library. Eject unmounts
# first, so the file leaves with the card; this is the still-mounted case.
unpair "$sd2"
printf '%s\n' "$main" "$sd2" > "$work/libs"
"$BIN"
test ! -e "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
test ! -e "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
# An owned copy of the old filename is replaced. A different file is not.
pair "$sd2"
printf 'png' > "$sd2/Roms/Pico-8 (PICO)/Splore.p8"
rm -f "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
"$BIN"
test ! -e "$sd2/Roms/Pico-8 (PICO)/Splore.p8"
cmp -s "$art" "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
printf 'user-cart' > "$sd2/Roms/Pico-8 (PICO)/My Splore Game.p8"
"$BIN"
grep -q user-cart "$sd2/Roms/Pico-8 (PICO)/My Splore Game.p8"
)

# The entry comes and goes with the runtime, and a user cart stays
(
fresh
SPLORE="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-pico-splore"
RT="$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh"
td=$work
main=$td/main
sd2="$td/sd two"
art=$td/art.p8
printf 'synthetic-splore' > "$art"
export ZLYME_PICO_ART=$art
export ZLYME_PICO_RUNTIME=$RT
export ZLYME_PICO_LIBRARIES=$td/pico-libs
unset ZLYME_PICO_ROMDIR
export ZLYME_PICO_SHARED=$td/native
mkdir -p "$td/native" "$main/Roms" "$sd2/Roms"
: > "$td/pico-libs"
"$SPLORE"
if [ -e "$main/Roms/Pico-8 (PICO)/000) Splore.p8" ]; then
	echo "splore seeded without a runtime" >&2
	exit 1
fi
mkdir -p "$sd2/Bios/PICO"
printf 'bin' > "$sd2/Bios/PICO/pico8_64"
printf 'dat' > "$sd2/Bios/PICO/pico8.dat"
printf '%s\n' "$main" "$sd2" > "$td/pico-libs"
"$SPLORE"
cmp -s "$art" "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8"
if [ -e "$main/Roms/Pico-8 (PICO)/000) Splore.p8" ]; then
	echo "splore seeded on a card with no runtime" >&2
	exit 1
fi
# user file is not deleted when the runtime goes away
mkdir -p "$main/Roms/Pico-8 (PICO)"
printf 'user-cart' > "$main/Roms/Pico-8 (PICO)/My Splore Game.p8"
rm -f "$sd2/Bios/PICO/pico8_64"
"$SPLORE"
if [ -e "$sd2/Roms/Pico-8 (PICO)/000) Splore.p8" ]; then
	echo "owned splore survived a missing runtime" >&2
	exit 1
fi
grep -q 'user-cart' "$main/Roms/Pico-8 (PICO)/My Splore Game.p8"
# runtime only on main, with no other splore-named file in the way
rm -f "$main/Roms/Pico-8 (PICO)/My Splore Game.p8"
mkdir -p "$main/Bios/PICO"
printf 'bin' > "$main/Bios/PICO/pico8_64"
printf 'dat' > "$main/Bios/PICO/pico8.dat"
printf '%s\n' "$main" > "$td/pico-libs"
"$SPLORE"
cmp -s "$art" "$main/Roms/Pico-8 (PICO)/000) Splore.p8"
)

echo "$suite ok"
