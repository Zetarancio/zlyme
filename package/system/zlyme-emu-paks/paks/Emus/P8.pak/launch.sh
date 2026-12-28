#!/bin/sh
EMU_EXE=fake08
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
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG"
HOME="$USERDATA_PATH"
cd "$HOME"
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
if [ "${ZLYME_EMU_CORE:-}" = native ]; then
	# pico8 is the start_pico8.sh wrapper. Naming that script closes the
	# acknowledgement before pico8_64 can be named. The wrapper execs the
	# binary through exec-emulator.sh.
	exec pico8 "$ROM"
fi
exec ra-run -L "$CORES_PATH/${EMU_EXE}_libretro.so" "$ROM"
