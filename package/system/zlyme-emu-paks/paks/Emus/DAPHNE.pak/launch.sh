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
export HYPSEUS_SINGE="${HYPSEUS_SINGE:-/usr/share/hypseus-singe}"
if [ -d "$HYPSEUS_SINGE" ]; then
	cd "$HYPSEUS_SINGE" || cd "$HOME"
else
	cd "$HOME"
fi
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
dir=$(dirname "$ROM")
base=$(basename "$ROM")
name=${base%.*}
_zlyme_exec=${ZLYME_EXEC_EMULATOR_SH:-/usr/share/zlyme/exec-emulator.sh}
# shellcheck disable=SC1090
[ -r "$_zlyme_exec" ] && . "$_zlyme_exec"
unset _zlyme_exec
zlyme_daphne_exec() {
	if command -v zlyme_exec_emulator >/dev/null 2>&1; then
		zlyme_exec_emulator "$@"
	fi
	exec "$@"
}
case "$ROM" in
	*.txt|*.TXT|*.daphne|*.DAPHNE|*.singe|*.SINGE)
		zlyme_daphne_exec hypseus "$name" vldp -framefile "$ROM" -fullscreen -gamepad
		;;
esac
if [ -f "$dir/$name.txt" ]; then
	zlyme_daphne_exec hypseus "$name" vldp -framefile "$dir/$name.txt" -fullscreen -gamepad
fi
zlyme_daphne_exec hypseus "$name" vldp -framefile "$ROM" -fullscreen -gamepad
