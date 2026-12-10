#!/bin/sh
# The selected PortMaster tree supplies the engine. The launched game's
# library supplies /roms/ports, independently of the install destination.
ROM="${1:-}"
if [ -z "$ROM" ] || [ ! -f "$ROM" ]; then
	echo "no port" >&2
	exit 1
fi
# Comment out to skip this pak's log (About → System logs).
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh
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

lib=${ZLYME_LIBRARY_SH:-/usr/share/nextui/bin/zlyme-library.sh}
[ -r "$lib" ] || exit 1
. "$lib"
# exec below replaces this shell, so the EXIT trap does not run then.
# nextui-session unbinds /roms/ports after the port exits or is killed.
trap zlyme_ports_unbind EXIT
if ! zlyme_ports_bind "$ROM"; then
	echo "Port library is not available" >&2
	exit 1
fi
# The bind exports the actual port library AFTER the selected engine
# export above. Both game paths must agree with the bind.
export HM_SCRIPTS_DIR="$HM_PORTS_DIR"
command -v zlyme-drm-release >/dev/null 2>&1 && zlyme-drm-release >/dev/null 2>&1 || true
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu PORTS >/dev/null 2>&1 || true
command -v zlyme-bcsh >/dev/null 2>&1 && zlyme-bcsh >/dev/null 2>&1 || true
case "$ROM" in
	*.sh)
		if command -v bash >/dev/null 2>&1; then
			exec bash "$ROM"
		fi
		exec sh "$ROM"
		;;
	*) exec "$ROM" ;;
esac
