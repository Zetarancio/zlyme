#!/bin/sh
# ARMSX2 libretro. RetroArch owns KMS and the virtual pad.
# Cross is RetroPad B, Circle is A, Square is Y, Triangle is X.
# BIOS and memory cards follow the active library. Savestates are a
# separate directory under Saves/PS2 so an AetherSX2 state is not
# loaded. This script does not copy memory cards or a patch archive.
ROM="$1"
SDCARD="${SDCARD_PATH:-/storage}"
BIOS="${BIOS_PATH:-$SDCARD/Bios}"
SAVES="${SAVES_PATH:-$SDCARD/Saves}"
CFG="${SDCARD}/.config/armsx2"

if [ -z "$ROM" ] || [ ! -e "$ROM" ]; then
	echo "armsx2: missing ROM" >&2
	exit 1
fi

mkdir -p "$BIOS/PS2" "$SAVES/PS2/armsx2" "$CFG/inis" "$CFG/cache"

export ZLYME_PS2_BIOS="$BIOS/PS2"
export ZLYME_PS2_SAVES="$SAVES/PS2"
export ZLYME_PS2_STATES="$SAVES/PS2/armsx2"
export ZLYME_PS2_CONFIG="$CFG"
export ZLYME_PS2_RESOURCES=/usr/share/armsx2/resources
export HOME="${USERDATA_PATH:-$SDCARD/.config/nextui/${PLATFORM:-my355}}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$SDCARD/.config}"
export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
if [ -r /usr/share/zlyme/pak-input.sh ]; then
	# shellcheck disable=SC1091
	. /usr/share/zlyme/pak-input.sh
fi
export EGL_PLATFORM="${EGL_PLATFORM:-drm}"

if [ "${ZLYME_ARMSX2_DRY:-}" = 1 ]; then
	printf 'bios=%s\n' "$ZLYME_PS2_BIOS"
	printf 'saves=%s\n' "$ZLYME_PS2_SAVES"
	printf 'states=%s\n' "$ZLYME_PS2_STATES"
	printf 'config=%s\n' "$ZLYME_PS2_CONFIG"
	printf 'resources=%s\n' "$ZLYME_PS2_RESOURCES"
	exit 0
fi

exec ra-run -L "${CORES_PATH:-/usr/lib/libretro}/armsx2_libretro.so" "$ROM"
