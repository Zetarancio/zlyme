#!/bin/sh
# ARMSX2 libretro. RetroArch owns KMS and the virtual pad.
# The core maps RetroPad B to Cross, A to Circle, Y to Square, and X
# to Triangle. BIOS is the runtime union. Saves follow the save-root
# policy. Configuration stays on the OS card. This script does not
# copy memory cards or a patch archive, and it does not create a BIOS.
ROM="$1"
OS_CONFIG="${XDG_CONFIG_HOME:-${ZLYME_OS_CONFIG:-/storage/.config}}"
CFG="$OS_CONFIG/armsx2"

if [ -z "$ROM" ] || [ ! -e "$ROM" ]; then
	echo "armsx2: missing ROM" >&2
	exit 1
fi

_lib=${ZLYME_LIBRARY_SH:-/usr/share/nextui/bin/zlyme-library.sh}
if [ -r "$_lib" ]; then
	# shellcheck disable=SC1090
	. "$_lib"
	if [ "${ZLYME_RESOLVED_ROM:-}" != "$ROM" ] || [ -z "${BIOS_PATH:-}" ] \
		|| [ -z "${SAVES_PATH:-}" ]; then
		zlyme_library_for "$ROM" || exit 1
	fi
fi
unset _lib

if [ -z "${BIOS_PATH:-}" ] || [ -z "${SAVES_PATH:-}" ]; then
	echo "armsx2: BIOS and save paths are not resolved" >&2
	exit 1
fi

armsx2_need_dir() {
	if ! mkdir -p "$1"; then
		echo "armsx2: could not create $1" >&2
		exit 1
	fi
}

armsx2_need_dir "$SAVES_PATH/PS2"
armsx2_need_dir "$SAVES_PATH/PS2/armsx2"
armsx2_need_dir "$CFG/inis"
armsx2_need_dir "$CFG/cache"

export EMU_TAG="${EMU_TAG:-PS2}"
export ZLYME_PS2_BIOS="$BIOS_PATH/PS2"
export ZLYME_PS2_SAVES="$SAVES_PATH/PS2"
export ZLYME_PS2_STATES="$SAVES_PATH/PS2/armsx2"
export ZLYME_PS2_CONFIG="$CFG"
export ZLYME_PS2_RESOURCES=/usr/share/armsx2/resources
export HOME="${USERDATA_PATH:-$OS_CONFIG/nextui/${PLATFORM:-my355}}"
export XDG_CONFIG_HOME="$OS_CONFIG"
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
