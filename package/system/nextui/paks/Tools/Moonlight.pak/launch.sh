#!/bin/sh
# UI from https://github.com/richieszemeredi/nextui-moonlight-pak (v0.1.0).
# Streams with this image's /usr/bin/moonlight (moonlight-embedded).

APP_BIN="moonlight-pak"
PAK_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PAK_NAME=$(basename "$PAK_DIR")
PAK_NAME=${PAK_NAME%.pak}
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

cd "$PAK_DIR" || exit 1
chmod +x "$PAK_DIR/$APP_BIN" 2>/dev/null || true

echo "=== Launching $PAK_NAME ($APP_BIN) at $(date) ==="
echo "platform=${PLATFORM:-unknown} device=${DEVICE:-unknown}"

export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
if [ -r /usr/share/zlyme/pak-input.sh ]; then
	# shellcheck disable=SC1091
	. /usr/share/zlyme/pak-input.sh
fi
export SDL_GAMECONTROLLERCONFIG_FILE="${SDL_GAMECONTROLLERCONFIG_FILE:-/usr/lib/gamecontrollerdb.txt}"
export PATH="/usr/bin:/usr/sbin:/bin:/sbin:${PATH:-}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/storage/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/storage/.config}"

if [ ! -e "./$APP_BIN" ]; then
	echo "missing $APP_BIN"
	_native=0
	if [ -n "${ZLYME_SESSION_FRONTEND:-}" ]; then
		[ "$ZLYME_SESSION_FRONTEND" = zlyme-ui ] && _native=1
	else
		_marker=${ZLYME_FRONTEND_MARKER:-/usr/share/zlyme/frontend}
		[ -r "$_marker" ] && grep -qx 'name=zlyme-ui' "$_marker" && _native=1
	fi
	if [ "$_native" != 1 ]; then
		command -v show.elf >/dev/null 2>&1 && show.elf "Moonlight UI missing" 3
	fi
	exit 1
fi

# Prebuilt Apostrophe still looks at ./font.ttf and .system, not /usr/share/nextui.
# Tools live on exFAT, so a symlink is not allowed — copy the file.
if [ -f /usr/share/nextui/res/font1.ttf ]; then
	mkdir -p "$PAK_DIR/res"
	cp -f /usr/share/nextui/res/font1.ttf "$PAK_DIR/font.ttf"
	cp -f /usr/share/nextui/res/font1.ttf "$PAK_DIR/res/font.ttf"
fi
if [ ! -e /usr/bin/moonlight ]; then
	echo "missing /usr/bin/moonlight"
	_native=0
	if [ -n "${ZLYME_SESSION_FRONTEND:-}" ]; then
		[ "$ZLYME_SESSION_FRONTEND" = zlyme-ui ] && _native=1
	else
		_marker=${ZLYME_FRONTEND_MARKER:-/usr/share/zlyme/frontend}
		[ -r "$_marker" ] && grep -qx 'name=zlyme-ui' "$_marker" && _native=1
	fi
	if [ "$_native" != 1 ]; then
		command -v show.elf >/dev/null 2>&1 && show.elf "Moonlight is not installed" 3
	fi
	exit 1
fi

echo 1 >/tmp/stay_awake
sleep 0.4
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true
command -v zlyme-bcsh >/dev/null 2>&1 && zlyme-bcsh >/dev/null 2>&1 || true
exec "./$APP_BIN" "$@"
