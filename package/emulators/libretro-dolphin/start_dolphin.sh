#!/bin/sh
# Dolphin libretro. RetroArch owns KMS and the virtual pad.
# GameCube buttons are RetroPad A/B/X/Y. Z is RetroPad R. Full L/R are
# the analog triggers or L2/R2. Soft L/R also accept L3/R3. The sticks
# are the left and right analogs, and the D-pad is the RetroPad hat.
# A Wii Classic Controller uses the same RetroPad faces. An emulated
# Wiimote is the core's other device type. dolphin_save_load_settings
# is disabled upstream, so a launch writes those mappings over
# GCPadNew.ini and WiimoteNew.ini. A file that still names an SDL
# device is copied aside once and is not treated as the libretro map.
ROM="$1"
SDCARD="${SDCARD_PATH:-/storage}"
BIOS="${BIOS_PATH:-$SDCARD/Bios}"
SAVES="${SAVES_PATH:-$SDCARD/Saves}"
USERDATA="${USERDATA_PATH:-$SDCARD/.config/nextui/${PLATFORM:-my355}}"

if [ -z "$ROM" ] || [ ! -e "$ROM" ]; then
	echo "dolphin: missing ROM" >&2
	exit 1
fi

export BIOS_PATH="$BIOS"
export SAVES_PATH="$SAVES"
export EMU_TAG="${EMU_TAG:-}"
export HOME="$USERDATA"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$SDCARD/.config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$USERDATA/.local/share}"
export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
if [ -r /usr/share/zlyme/pak-input.sh ]; then
	# shellcheck disable=SC1091
	. /usr/share/zlyme/pak-input.sh
fi
export EGL_PLATFORM="${EGL_PLATFORM:-drm}"
# RetroArch owns the KMS context. This does not write a mode index.
mkdir -p "$XDG_DATA_HOME/dolphin-emu" "$XDG_CONFIG_HOME/dolphin-emu" \
	"$XDG_DATA_HOME/dolphin-emu/GC" "$XDG_DATA_HOME/dolphin-emu/Wii" \
	"$SAVES/GC" "$SAVES/WII"

# Keep a standalone controller file. The core replaces the live ini.
# Dolphin trims space around the key and the value. A symlink is not
# followed and is not a backup. A failed copy stops the launch.
dolphin_fail() {
	echo "dolphin: $*" >&2
	exit 1
}

dolphin_is_sdl_pad() {
	grep -Eq '^[[:space:]]*Device[[:space:]]*=[[:space:]]*SDL/' "$1"
}

dolphin_keep_standalone() {
	src=$1
	side=$src.standalone
	if [ -L "$src" ]; then
		dolphin_fail "refusing to follow a controller configuration symlink"
	fi
	[ -e "$src" ] || return 0
	[ -f "$src" ] || dolphin_fail "controller configuration is not a regular file"
	dolphin_is_sdl_pad "$src"
	st=$?
	if [ "$st" -gt 1 ]; then
		dolphin_fail "controller configuration could not be read"
	fi
	[ "$st" -eq 0 ] || return 0
	if [ -L "$side" ] || [ -d "$side" ]; then
		dolphin_fail "controller backup is not a regular file"
	fi
	if [ -e "$side" ]; then
		[ -f "$side" ] && [ -s "$side" ] || dolphin_fail "controller backup is incomplete"
		return 0
	fi
	if ! cp -p "$src" "$side"; then
		[ -f "$side" ] && [ ! -L "$side" ] && rm -f "$side"
		dolphin_fail "controller backup failed"
	fi
	if [ -L "$side" ] || [ ! -f "$side" ] || [ ! -s "$side" ] || ! cmp -s "$src" "$side"; then
		[ -f "$side" ] && [ ! -L "$side" ] && rm -f "$side"
		dolphin_fail "controller backup is incomplete"
	fi
}
cfgdir=$XDG_CONFIG_HOME/dolphin-emu
dolphin_keep_standalone "$cfgdir/GCPadNew.ini"
dolphin_keep_standalone "$cfgdir/WiimoteNew.ini"

# exec replaces this shell. pak-launch releases the recorded mount
# ids outside this process group, including after MENU+START.
_dolphin_binds=${ZLYME_DOLPHIN_BINDS_SH:-/usr/share/zlyme/dolphin-binds.sh}
if [ ! -r "$_dolphin_binds" ]; then
	echo "dolphin: bind helper is missing" >&2
	exit 1
fi
# shellcheck disable=SC1090
. "$_dolphin_binds"
if ! dolphin_prepare \
	"$SAVES/GC" \
	"$XDG_DATA_HOME/dolphin-emu/GC" \
	"$SAVES/WII" \
	"$XDG_DATA_HOME/dolphin-emu/Wii"
then
	echo "dolphin: save binds are not ready" >&2
	exit 1
fi
unset _dolphin_binds

# The core leaves its user directory unset, so Dolphin's XDG split applies.
# Config stays in $XDG_CONFIG_HOME/dolphin-emu. GC and Wii stay on the binds.
# DOLPHIN_EMU_USERPATH would replace that split with one directory.
# BIOS_PATH is the library union. The core reads IPL from it. Sys is the
# installed tree, not a symlink under Bios.
exec ra-run -L "${CORES_PATH:-/usr/lib/libretro}/dolphin_libretro.so" "$ROM"
