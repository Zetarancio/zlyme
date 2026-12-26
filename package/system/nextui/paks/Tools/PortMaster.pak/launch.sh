#!/bin/sh
# Comment out to skip this pak's log (About → System logs).
# Library preparation is not logging. A missing log script must not skip it.
if [ -n "${ROM:-}" ]; then
	_prep=${ZLYME_LAUNCH_PREP_SH:-/usr/share/zlyme/launch-prep.sh}
	# shellcheck disable=SC1090
	. "$_prep" || exit 1
fi
if [ -r /usr/share/zlyme/pak-log.sh ]; then
	. /usr/share/zlyme/pak-log.sh
elif [ -r /usr/share/nextui/bin/pak-log.sh ]; then
	. /usr/share/nextui/bin/pak-log.sh
fi
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh
native_frontend() {
	if [ -n "${ZLYME_SESSION_FRONTEND:-}" ]; then
		[ "$ZLYME_SESSION_FRONTEND" = zlyme-ui ]
		return
	fi
	_marker=${ZLYME_FRONTEND_MARKER:-/usr/share/zlyme/frontend}
	[ -r "$_marker" ] && grep -qx 'name=zlyme-ui' "$_marker"
}
msg() {
	echo "$1"
	# Native launches use the session ui-error contract.
	if native_frontend; then
		return 0
	fi
	if command -v show.elf >/dev/null 2>&1; then
		show.elf "$1" 3
	else
		sleep 2
	fi
}
if [ ! -x /usr/bin/portmaster ]; then
	msg "PortMaster is not installed"
	exit 1
fi
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true
exec /usr/bin/portmaster
