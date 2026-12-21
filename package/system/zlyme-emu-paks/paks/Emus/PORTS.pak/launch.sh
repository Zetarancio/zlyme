#!/bin/sh
# The selected PortMaster tree supplies the engine. The launched game's
# library supplies /roms/ports, independently of the install destination.
ROM="${1:-}"
if [ -z "$ROM" ] || [ ! -f "$ROM" ]; then
	echo "no port" >&2
	exit 1
fi
# Comment out to skip this pak's log (About → System logs).
# Library preparation is not logging. A missing log script must not skip it.
if [ -n "${ROM:-}" ]; then
	_prep=${ZLYME_LAUNCH_PREP_SH:-/usr/share/zlyme/launch-prep.sh}
	# shellcheck disable=SC1090
	. "$_prep" || exit 1
fi
[ -r /usr/share/zlyme/pak-log.sh ] && . /usr/share/zlyme/pak-log.sh
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh

export CFW_NAME=Zlyme
export DEVICE_NAME="${DEVICE_NAME:-Miyoo Flip}"
prepare=${ZLYME_PM_PREPARE:-/usr/sbin/zlyme-portmaster-prepare}
rootbin=${ZLYME_PM_ROOT_BIN:-/usr/sbin/zlyme-portmaster-root}
if [ -x "$prepare" ]; then
	"$prepare" || exit 1
	# Check the command status before eval; an empty eval can succeed.
	hm=$("$rootbin" export) || exit 1
	eval "$hm" || exit 1
	export HM_TOOLS_DIR
	# Stable, space-free alias to the selected live tree.
	export controlfolder=/opt/system/Tools/PortMaster
fi

lib=${ZLYME_LIBRARY_SH:-}
if [ -z "$lib" ]; then
	if [ -r /usr/share/zlyme/zlyme-library.sh ]; then
		lib=/usr/share/zlyme/zlyme-library.sh
	else
		lib=/usr/share/nextui/bin/zlyme-library.sh
	fi
fi
[ -r "$lib" ] || exit 1
. "$lib"
# This shell has to stay so it can drop /roms/ports after the game.
# Replacing it with the game would leave that bind mounted.
# Unbind is called directly. An EXIT trap would replace the game's
# status under BusyBox ash.
if ! zlyme_ports_bind "$ROM"; then
	echo "Port library is not available" >&2
	exit 1
fi
# The bind exports the actual port library AFTER the selected engine
# export above. Both game paths must agree with the bind.
export HM_SCRIPTS_DIR="$HM_PORTS_DIR"
command -v zlyme-drm-release >/dev/null 2>&1 && zlyme-drm-release >/dev/null 2>&1 || true
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu PORTS >/dev/null 2>&1 || true
[ "${ZLYME_SESSION_FRONTEND:-}" != zlyme-ui ] && command -v zlyme-bcsh >/dev/null 2>&1 && zlyme-bcsh >/dev/null 2>&1 || true
status=0
case "$ROM" in
	*.sh)
		if command -v bash >/dev/null 2>&1; then
			bash "$ROM" || status=$?
		else
			sh "$ROM" || status=$?
		fi
		;;
	*)
		"$ROM" || status=$?
		;;
esac
zlyme_ports_unbind || true
exit "$status"
