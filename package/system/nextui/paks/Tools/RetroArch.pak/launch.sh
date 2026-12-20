#!/bin/sh
# Tools → RetroArch with no ROM. ra-run keeps the SDL mapping, the GPU
# environment, DRM release, audio, and the system log. Quitting
# RetroArch returns to NextUI the same way a game launch does.
# Comment out to skip this pak's log (About → System logs).
# shellcheck disable=SC1091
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
if command -v zlyme-governor >/dev/null 2>&1; then
	zlyme-governor play >/dev/null 2>&1 || true
fi
exec ra-run
