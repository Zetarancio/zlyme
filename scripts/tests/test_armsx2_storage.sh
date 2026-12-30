#!/bin/sh
# ARMSX2 path contract. Does not launch RetroArch or touch a real card.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
START="$ROOT/package/emulators/libretro-armsx2/start_armsx2.sh"
CLEAN="$ROOT/package/system/zlyme-session/zlyme-game-cleanup.sh"
fail() { echo "armsx2-storage: $*" >&2; exit 1; }

grep -q 'BR2_PACKAGE_LIBRETRO_ARMSX2=y' "$ROOT/configs/zlyme_my355_defconfig" \
	|| fail "product defconfig does not select the core"
if grep -q '^BR2_PACKAGE_AETHERSX2=y' "$ROOT/configs/zlyme_my355_defconfig"; then
	fail "product defconfig still selects AetherSX2"
fi
grep -q 'exec start_armsx2' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PS2.pak/launch.sh" \
	|| fail "PS2 pak does not own the session"
if grep -q 'BIOS_PATH' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PS2.pak/launch.sh"; then
	fail "PS2 pak still creates a BIOS directory"
fi
grep -q 'PS2	start_armsx2	bin' "$ROOT/package/system/zlyme-systems/emu-paks.txt" \
	|| fail "PS2 pak entry changed"
grep -q 'PS2 start_armsx2' "$ROOT/package/system/zlyme-systems/emu-defaults.txt" \
	|| fail "PS2 default changed"
grep -q 'PS2: iso mdf nrg bin img dump gz cso chd m3u elf' \
	"$ROOT/package/system/zlyme-systems/rom-exts.txt" \
	|| fail "PS2 extensions changed"
# One system line. The count stays the curated set.
systems=$(grep -c . "$ROOT/package/system/zlyme-systems/rom-dirs.txt")
[ "$systems" = 54 ] || fail "system count is $systems"

if grep -q 'patches.zip' "$START"; then
	fail "launcher still copies a patch archive"
fi
grep -q 'ZLYME_PS2_RESOURCES=/usr/share/armsx2/resources' "$START" \
	|| fail "resources are not the firmware path"
grep -q '/storage/.config' "$START" || fail "configuration default is not the OS card"
grep -q 'OS_CONFIG/armsx2' "$START" || fail "configuration is not under .config"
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
		XDG_CONFIG_HOME="$work/os-config" \
		sh "$START" "$rom") || fail "launcher failed for $lib"
	printf '%s\n' "$out" | grep -qx "bios=$lib/Bios/PS2" || fail "bios path: $out"
	printf '%s\n' "$out" | grep -qx "saves=$lib/Saves/PS2" || fail "card path: $out"
	printf '%s\n' "$out" | grep -qx "states=$lib/Saves/PS2/armsx2" || fail "state path: $out"
	printf '%s\n' "$out" | grep -qx "config=$work/os-config/armsx2" || fail "config path: $out"
	[ ! -d "$lib/.config/armsx2" ] || fail "configuration followed the content card"
	printf '%s\n' "$out" | grep -qx "resources=/usr/share/armsx2/resources" || fail "resource path: $out"
	[ "$(cksum "$lib/Saves/PS2/Mcd001.ps2")" = "$card_before" ] || fail "memory card was rewritten"
	[ ! -e "$lib/Bios/PS2/patches.zip" ] || fail "a patch archive was created"
	# A missing BIOS file is not created and does not fail the path setup.
	rm -f "$lib/Bios/PS2/scph10000.bin"
	ZLYME_ARMSX2_DRY=1 \
		SDCARD_PATH="$lib" \
		BIOS_PATH="$lib/Bios" \
		SAVES_PATH="$lib/Saves" \
		XDG_CONFIG_HOME="$work/os-config" \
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

# The BIOS union is not a place to create a BIOS. A missing directory stays missing.
empty=$work/empty-bios
mkdir -p "$empty" "$work/saves-only/PS2"
ZLYME_ARMSX2_DRY=1 \
	BIOS_PATH="$empty" \
	SAVES_PATH="$work/saves-only" \
	XDG_CONFIG_HOME="$work/os-config" \
	sh "$START" "$rom" >/dev/null || fail "missing BIOS directory aborted the launcher"
[ ! -e "$empty/PS2" ] || fail "launcher created a BIOS directory"

# A save directory that cannot be created stops the launch.
blocked=$work/blocked-saves
mkdir -p "$blocked"
printf 'not a directory\n' >"$blocked/PS2"
if ZLYME_ARMSX2_DRY=1 \
	BIOS_PATH="$work/storage/Bios" \
	SAVES_PATH="$blocked" \
	XDG_CONFIG_HOME="$work/os-config" \
	sh "$START" "$rom" >/dev/null 2>"$work/blocked.err"
then
	fail "blocked save directory was accepted"
fi
grep -q 'could not create' "$work/blocked.err" || fail "blocked save directory had no error"

# Two libraries. The ROM card wins a BIOS collision. An existing save
# folder on the other card wins when the ROM card has none. Configuration
# stays on the OS card, including when the path contains a space.
card_a=$work/cardA
card_b=$work/"SD Card"
mkdir -p "$card_a/Bios/PS2" "$card_a/Saves/PS2" \
	"$card_b/Bios/PS2" "$card_b/Roms/Sony PlayStation 2 (PS2)"
printf 'bios-a\n' >"$card_a/Bios/PS2/scph10000.bin"
printf 'bios-b\n' >"$card_b/Bios/PS2/scph10000.bin"
printf 'card\n' >"$card_a/Saves/PS2/Mcd001.ps2"
spaced=$card_b/Roms/"Sony PlayStation 2 (PS2)"/"My Game.iso"
printf 'rom\n' >"$spaced"
printf '%s\n%s\n' "$card_a" "$card_b" >"$work/libraries"
run=$work/run
mkdir -p "$run"
out=$(ZLYME_ARMSX2_DRY=1 \
	ZLYME_LIBRARY_SH="$ROOT/package/system/zlyme-session/zlyme-library.sh" \
	ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_RUN_DIR="$run" \
	ZLYME_BIOS_PY="$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py" \
	ZLYME_PREFS=/dev/null \
	SDCARD_PATH="$card_b" \
	XDG_CONFIG_HOME="$work/os-config" \
	sh "$START" "$spaced") || fail "two-library launch failed: $out"
bios_line=$(printf '%s\n' "$out" | awk -F= '/^bios=/{print substr($0, 6)}')
saves_line=$(printf '%s\n' "$out" | awk -F= '/^saves=/{print substr($0, 7)}')
config_line=$(printf '%s\n' "$out" | awk -F= '/^config=/{print substr($0, 8)}')
[ "$config_line" = "$work/os-config/armsx2" ] || fail "config left the OS card: $config_line"
[ "$saves_line" = "$card_a/Saves/PS2" ] || fail "save root ignored the existing card: $saves_line"
cmp -s "$bios_line/scph10000.bin" "$card_b/Bios/PS2/scph10000.bin" \
	|| fail "BIOS collision did not prefer the ROM library"
[ ! -d "$card_b/.config" ] || fail "SD card received OS configuration"
[ -f "$card_a/Saves/PS2/Mcd001.ps2" ] || fail "existing memory card disappeared"

# RetroArch's session file, not the core environment, chooses its state directory.
RA="$ROOT/package/system/zlyme-session/ra-run.sh"
export ZLYME_RA_POLICY=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ra-policy
sys=$work/sys
mkdir -p "$sys" "$work/ra-cfg/retroarch" "$work/ra-bios" "$work/Game Saves/PS2" \
	"$work/Game Saves/GBA"
printf 'core\n' >"$sys/armsx2_libretro.so"
printf 'core\n' >"$sys/mgba_libretro.so"
: >"$work/ra-bios/.zlyme-ready"
printf 'video_fullscreen_x = "1920"\nkeep\n' >"$work/ra-cfg/retroarch/retroarch.cfg"
user_before=$(cksum "$work/ra-cfg/retroarch/retroarch.cfg")
ra_out=$(
	XDG_CONFIG_HOME=$work/ra-cfg \
	BIOS_PATH=$work/ra-bios \
	SAVES_PATH="$work/Game Saves" \
	EMU_TAG=PS2 \
	ZLYME_RA_DRY_RUN=1 \
	ZLYME_RA_SYSTEM_CORES=$sys \
	ZLYME_RA_USER_CORES=$sys \
	ZLYME_RA_POLICY_CFG=$work/policy.cfg \
	ZLYME_RA_SAVES=$work/ps2-saves.cfg \
	ZLYME_EMU_CORE=aethersx2 \
	sh "$RA" -L "$sys/armsx2_libretro.so" "$rom"
) || fail "PS2 RetroArch dry run failed"
grep -q 'savefile_directory = "'"$work/Game Saves"'/PS2"' "$work/ps2-saves.cfg" \
	|| fail "PS2 savefile directory moved"
grep -q 'savestate_directory = "'"$work/Game Saves"'/PS2/armsx2"' "$work/ps2-saves.cfg" \
	|| fail "PS2 RetroArch states are not isolated"
printf '%s\n' "$ra_out" | grep -q 'CORE='"$sys/armsx2_libretro.so" \
	|| fail "a saved AetherSX2 core name replaced ARMSX2: $ra_out"
# The retired name still loses when that file is actually present.
printf 'stale\n' >"$sys/aethersx2_libretro.so"
ra_out=$(
	XDG_CONFIG_HOME=$work/ra-cfg \
	BIOS_PATH=$work/ra-bios \
	SAVES_PATH="$work/Game Saves" \
	EMU_TAG=PS2 \
	ZLYME_RA_DRY_RUN=1 \
	ZLYME_RA_SYSTEM_CORES=$sys \
	ZLYME_RA_USER_CORES=$sys \
	ZLYME_RA_POLICY_CFG=$work/policy.cfg \
	ZLYME_RA_SAVES=$work/ps2-saves.cfg \
	ZLYME_EMU_CORE=aethersx2 \
	sh "$RA" -L "$sys/armsx2_libretro.so" "$rom"
) || fail "present AetherSX2 core was not ignored"
printf '%s\n' "$ra_out" | grep -q 'CORE='"$sys/armsx2_libretro.so" \
	|| fail "a present AetherSX2 core replaced ARMSX2: $ra_out"
printf 'custom\n' >"$sys/custom_libretro.so"
ra_out=$(
	XDG_CONFIG_HOME=$work/ra-cfg \
	BIOS_PATH=$work/ra-bios \
	SAVES_PATH="$work/Game Saves" \
	EMU_TAG=PS2 \
	ZLYME_RA_DRY_RUN=1 \
	ZLYME_RA_SYSTEM_CORES=$sys \
	ZLYME_RA_USER_CORES=$sys \
	ZLYME_RA_POLICY_CFG=$work/policy.cfg \
	ZLYME_RA_SAVES=$work/ps2-saves.cfg \
	ZLYME_EMU_CORE=custom \
	sh "$RA" -L "$sys/armsx2_libretro.so" "$rom"
) || fail "custom core dry run failed"
printf '%s\n' "$ra_out" | grep -q 'CORE='"$sys/custom_libretro.so" \
	|| fail "a supported custom core was ignored: $ra_out"
# An overlay that keeps storage keys must not move the PS2 directories.
ov=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay
ovcfg=$work/overlay.cfg
ovdb=$work/overlays.tsv
romdir=$(dirname "$rom")
ZLYME_OVERLAY_DB=$ovdb "$ov" write-cfg "$ovcfg" "$work/frame.png"
printf '%s\n' \
	'savestate_directory = "/tmp/wrong-states"' \
	'savefile_directory = "/tmp/wrong-saves"' \
	'system_directory = "/tmp/wrong-bios"' \
	'video_smooth = "false"' >> "$ovcfg"
ZLYME_OVERLAY_DB=$ovdb "$ov" assign "$romdir" "$ovcfg"
ra_out=$(
	XDG_CONFIG_HOME=$work/ra-cfg \
	BIOS_PATH=$work/ra-bios \
	SAVES_PATH="$work/Game Saves" \
	EMU_TAG=PS2 \
	ZLYME_RA_DRY_RUN=1 \
	ZLYME_RA_SYSTEM_CORES=$sys \
	ZLYME_RA_USER_CORES=$sys \
	ZLYME_RA_POLICY_CFG=$work/policy.cfg \
	ZLYME_RA_SAVES=$work/ps2-saves.cfg \
	ZLYME_OVERLAY_BIN=$ov \
	ZLYME_OVERLAY_DB=$ovdb \
	sh "$RA" -L "$sys/armsx2_libretro.so" "$rom"
) || fail "overlay dry run failed"
# Last matching line in the appended files wins.
last_state=
last_save=
last_bios=
rest=${ra_out#APPEND=}
rest=${rest%%CORE=*}
oldifs=$IFS
IFS='|'
set -f
for piece in $rest; do
	set +f
	piece=${piece#"${piece%%[![:space:]]*}"}
	piece=${piece%"${piece##*[![:space:]]}"}
	[ -f "$piece" ] || continue
	while IFS= read -r line; do
		case "$line" in
			savestate_directory\ =*) last_state=$line ;;
			savefile_directory\ =*) last_save=$line ;;
			system_directory\ =*) last_bios=$line ;;
		esac
	done < "$piece"
done
set +f
IFS=$oldifs
[ "$last_state" = "savestate_directory = \"$work/Game Saves/PS2/armsx2\"" ] \
	|| fail "overlay moved PS2 states: $last_state"
[ "$last_save" = "savefile_directory = \"$work/Game Saves/PS2\"" ] \
	|| fail "overlay moved PS2 saves: $last_save"
[ "$last_bios" = "system_directory = \"$work/ra-bios\"" ] \
	|| fail "overlay moved the BIOS directory: $last_bios"
grep -q 'video_smooth = "false"' "$ovcfg" || fail "overlay lost an unrelated setting"
grep -q 'input_overlay ' "$ovcfg" || fail "overlay lost its picture"
[ "$(cksum "$work/ra-cfg/retroarch/retroarch.cfg")" = "$user_before" ] \
	|| fail "RetroArch user configuration was rewritten"
# The content overlay is appended after the save file, so a per-game
# file can replace the session directory. This checks that order.
awk '
	index($0, "APPEND=\"$APPEND|$RA_SAVES\"") {
		if (!first) first = NR
		last = NR
	}
	index($0, "for-rom") { overlay = NR }
	END { exit (first && overlay && last && first < overlay && overlay < last) ? 0 : 1 }
' "$RA" || fail "PS2 paths are not enforced after the content overlay"
ra_out=$(
	XDG_CONFIG_HOME=$work/ra-cfg \
	BIOS_PATH=$work/ra-bios \
	SAVES_PATH="$work/Game Saves" \
	EMU_TAG=GBA \
	ZLYME_RA_DRY_RUN=1 \
	ZLYME_RA_SYSTEM_CORES=$sys \
	ZLYME_RA_USER_CORES=$sys \
	ZLYME_RA_POLICY_CFG=$work/policy.cfg \
	ZLYME_RA_SAVES=$work/gba-saves.cfg \
	sh "$RA" -L "$sys/mgba_libretro.so" "$work/game.gb"
) || fail "GBA RetroArch dry run failed"
grep -q 'savestate_directory = "'"$work/Game Saves"'/GBA"' "$work/gba-saves.cfg" \
	|| fail "another system lost its savestate directory"
if grep -q '/armsx2' "$work/gba-saves.cfg"; then
	fail "the PS2 state directory leaked into another system"
fi

echo "armsx2-storage: ok"
