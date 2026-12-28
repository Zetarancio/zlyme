#!/bin/sh
EMU_TAG=$(basename "$(dirname "$0")" .pak)
ROM="$1"
# Comment out to skip this pak's log (About → System logs).
# Library preparation is not logging. A missing log script must not skip it.
if [ -n "${ROM:-}" ]; then
	_prep=${ZLYME_LAUNCH_PREP_SH:-/usr/share/zlyme/launch-prep.sh}
	# shellcheck disable=SC1090
	. "$_prep" || exit 1
fi
[ -r /usr/share/zlyme/pak-log.sh ] && . /usr/share/zlyme/pak-log.sh
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG"

root=${ZLYME_STATE_ROOT:-/storage}
cfg=$root/.config/gzdoom

if [ "${ZLYME_DOOM_DRY:-}" = 1 ]; then
	printf 'home=%s\n' "$root"
	printf 'config=%s\n' "$cfg"
	exit 0
fi

mkdir -p "$cfg/cache" "$cfg/soundfonts" "$cfg/fm_banks" "$cfg/screenshots" \
	"$SAVES_PATH/DOOM"
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
HOME=$root
export HOME
cd "$HOME" || exit 1
_zlyme_exec=${ZLYME_EXEC_EMULATOR_SH:-/usr/share/zlyme/exec-emulator.sh}
# shellcheck disable=SC1090
[ -r "$_zlyme_exec" ] && . "$_zlyme_exec"
unset _zlyme_exec
case "$ROM" in
	*.wad|*.WAD|*.pk3|*.PK3)
		if command -v zlyme_exec_emulator >/dev/null 2>&1; then
			zlyme_exec_emulator gzdoom +set use_joystick true \
				-savedir "$SAVES_PATH/DOOM" -iwad "$ROM"
		fi
		exec gzdoom +set use_joystick true \
			-savedir "$SAVES_PATH/DOOM" -iwad "$ROM"
		;;
	*)
		if command -v zlyme_exec_emulator >/dev/null 2>&1; then
			zlyme_exec_emulator gzdoom +set use_joystick true \
				-savedir "$SAVES_PATH/DOOM" "$ROM"
		fi
		exec gzdoom +set use_joystick true \
			-savedir "$SAVES_PATH/DOOM" "$ROM"
		;;
esac
