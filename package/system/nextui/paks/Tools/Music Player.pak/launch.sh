#!/bin/sh
# Music Player v1.17.0. The binary stays on the read-only image.
# Application state is /storage/.config/music-player. Music and podcasts
# stay user media. Clocks belong to zlyme-governor. The in-app updater
# stays off; Zlyme OTA owns this binary.
PAK_DIR="$(dirname "$0")"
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

APP=/usr/lib/zlyme/music-player/musicplayer.elf
root=${ZLYME_STATE_ROOT:-${SDCARD_PATH:-/storage}}
SDCARD_PATH=$root
state=$root/.config/music-player

if [ "${ZLYME_MUSIC_DRY:-}" != 1 ] && [ ! -x "$APP" ]; then
	echo "music-player: missing" >&2
	_native=0
	if [ -n "${ZLYME_SESSION_FRONTEND:-}" ]; then
		[ "$ZLYME_SESSION_FRONTEND" = zlyme-ui ] && _native=1
	else
		_marker=${ZLYME_FRONTEND_MARKER:-/usr/share/zlyme/frontend}
		[ -r "$_marker" ] && grep -qx 'name=zlyme-ui' "$_marker" && _native=1
	fi
	if [ "$_native" != 1 ]; then
		command -v show.elf >/dev/null 2>&1 && show.elf "Music Player is not installed" 3
	fi
	exit 1
fi

command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true

mkdir -p "$state" "$root/Music" "$root/Podcasts" "$state/helpers"
cfg=$state/settings.cfg
if [ -f "$cfg" ]; then
	grep -v '^auto_update=' "$cfg" > "$cfg.zlyme" || true
else
	: > "$cfg.zlyme"
fi
printf '%s\n' 'auto_update=0' >> "$cfg.zlyme"
mv -f "$cfg.zlyme" "$cfg"
rm -f /tmp/nextui-music-player.restart

if [ "${ZLYME_MUSIC_DRY:-}" = 1 ]; then
	printf 'state=%s\n' "$state"
	exit 0
fi

if [ ! -e /mnt/SDCARD ]; then
	mkdir -p /mnt
	ln -sfn "$SDCARD_PATH" /mnt/SDCARD
fi

export SDCARD_PATH
export SDL_AUDIODRIVER="${SDL_AUDIODRIVER:-alsa}"
exec "$APP"
