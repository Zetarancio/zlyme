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
HOME="$USERDATA_PATH"
cd "$HOME"
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
# dosdevices cleanup belongs to nextui-session. This script is replaced
# by exec, and MENU+START can kill the group before an EXIT trap runs.
# winebus.so dlopens SDL2 (SDL_GameControllerOpen). The pak hint hides
# the physical pad. The uinput xb360 node is what that SDL backend
# exposes as XInput and DirectInput. hidraw does not see it.
prefix=$(zlyme-wine-prefix prepare) || exit $?
export WINEPREFIX="$prefix"
unset DISPLAY
# zlyme-weston-run stays the session leader and starts wine as a child.
# Naming that shell cannot confirm Recents.
exec zlyme-weston-run wine "$ROM"
