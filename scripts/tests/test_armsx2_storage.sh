#!/bin/sh
# ARMSX2 path contract. Does not launch RetroArch or touch a real card.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
START="$ROOT/package/emulators/libretro-armsx2/start_armsx2.sh"
CLEAN="$ROOT/package/system/nextui/zlyme/zlyme-game-cleanup.sh"
fail() { echo "armsx2-storage: $*" >&2; exit 1; }

grep -q 'BR2_PACKAGE_LIBRETRO_ARMSX2=y' "$ROOT/configs/zlyme_my355_defconfig" \
	|| fail "product defconfig does not select the core"
if grep -q '^BR2_PACKAGE_AETHERSX2=y' "$ROOT/configs/zlyme_my355_defconfig"; then
	fail "product defconfig still selects AetherSX2"
fi
grep -q 'exec start_armsx2' "$ROOT/package/system/nextui/paks/Emus/PS2.pak/launch.sh" \
	|| fail "PS2 pak does not own the session"
grep -q 'PS2	start_armsx2	bin' "$ROOT/package/system/nextui/emu-paks.txt" \
	|| fail "PS2 pak entry changed"
grep -q 'PS2 start_armsx2' "$ROOT/package/system/nextui/emu-defaults.txt" \
	|| fail "PS2 default changed"
grep -q 'PS2: iso mdf nrg bin img dump gz cso chd m3u elf' \
	"$ROOT/package/system/nextui/rom-exts.txt" \
	|| fail "PS2 extensions changed"
# One system line. The count stays the curated set.
systems=$(grep -c . "$ROOT/package/system/nextui/rom-dirs.txt")
[ "$systems" = 54 ] || fail "system count is $systems"

if grep -q 'patches.zip' "$START"; then
	fail "launcher still copies a patch archive"
fi
grep -q 'ZLYME_PS2_RESOURCES=/usr/share/armsx2/resources' "$START" \
	|| fail "resources are not the firmware path"
grep -q 'config/armsx2' "$START" || fail "configuration is not under .config"
grep -q 'JOYPAD_B, PadDualshock2::Inputs::PAD_CROSS' \
	"$ROOT/package/emulators/libretro-armsx2/0001-zlyme-storage.patch" \
	&& fail "storage patch rewrites the pad map"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
rom=$work/game.iso
printf 'rom\n' >"$rom"

run_lib() {
	lib=$1
	mkdir -p "$lib/Bios/PS2" "$lib/Saves/PS2"
	printf 'bios\n' >"$lib/Bios/PS2/scph10000.bin"
	printf 'card\n' >"$lib/Saves/PS2/Mcd001.ps2"
	card_before=$(cksum "$lib/Saves/PS2/Mcd001.ps2")
	out=$(ZLYME_ARMSX2_DRY=1 \
		SDCARD_PATH="$lib" \
		BIOS_PATH="$lib/Bios" \
		SAVES_PATH="$lib/Saves" \
		USERDATA_PATH="$lib/.config/nextui/my355" \
		sh "$START" "$rom") || fail "launcher failed for $lib"
	printf '%s\n' "$out" | grep -qx "bios=$lib/Bios/PS2" || fail "bios path: $out"
	printf '%s\n' "$out" | grep -qx "saves=$lib/Saves/PS2" || fail "card path: $out"
	printf '%s\n' "$out" | grep -qx "states=$lib/Saves/PS2/armsx2" || fail "state path: $out"
	printf '%s\n' "$out" | grep -qx "config=$lib/.config/armsx2" || fail "config path: $out"
	printf '%s\n' "$out" | grep -qx "resources=/usr/share/armsx2/resources" || fail "resource path: $out"
	[ "$(cksum "$lib/Saves/PS2/Mcd001.ps2")" = "$card_before" ] || fail "memory card was rewritten"
	[ ! -e "$lib/Bios/PS2/patches.zip" ] || fail "a patch archive was created"
	# A missing BIOS file is not created and does not fail the path setup.
	rm -f "$lib/Bios/PS2/scph10000.bin"
	ZLYME_ARMSX2_DRY=1 \
		SDCARD_PATH="$lib" \
		BIOS_PATH="$lib/Bios" \
		SAVES_PATH="$lib/Saves" \
		sh "$START" "$rom" >/dev/null || fail "missing bios file aborted the launcher"
	[ ! -e "$lib/Bios/PS2/scph10000.bin" ] || fail "launcher invented a BIOS"
}

run_lib "$work/storage"
run_lib "$work/sd2"

# Reset removes settings and leaves cards, cache, and the other library.
os=$work/os
mkdir -p "$os/.config/armsx2/inis" "$os/.config/armsx2/cache" "$os/Saves/PS2" \
	"$os/.config/aethersx2/inis" "$os/.config/aethersx2/cache"
printf 'ini\n' >"$os/.config/armsx2/inis/armsx2-libretro.ini"
printf 'cache\n' >"$os/.config/armsx2/cache/keep"
printf 'old\n' >"$os/.config/aethersx2/inis/PCSX2.ini"
printf 'card\n' >"$os/Saves/PS2/Mcd001.ps2"
mkdir -p "$os/Saves/PS2/armsx2"
printf 'state\n' >"$os/Saves/PS2/armsx2/slot.p2s"
ZLYME_CLEANUP_ROOT="$os" ZLYME_DEVICE_CONF= "$CLEAN" standalones >/dev/null
[ ! -e "$os/.config/armsx2/inis" ] || fail "armsx2 settings survived reset"
[ -f "$os/.config/armsx2/cache/keep" ] || fail "armsx2 cache was deleted"
[ ! -e "$os/.config/aethersx2/inis" ] || fail "old settings survived reset"
[ -f "$os/Saves/PS2/Mcd001.ps2" ] || fail "memory card was deleted"
[ -f "$os/Saves/PS2/armsx2/slot.p2s" ] || fail "savestate was deleted"

# A missing ROM fails before any directory is created.
missing=$work/absent
if ZLYME_ARMSX2_DRY=1 SDCARD_PATH="$missing" sh "$START" "$missing/no-game.iso" >/dev/null 2>&1; then
	fail "missing ROM was accepted"
fi
[ ! -d "$missing/Bios" ] || fail "missing ROM created a BIOS directory"

echo "armsx2-storage: ok"
