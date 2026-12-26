#!/bin/sh
# Moonlight launcher.
# Native Zlyme sessions run the source-built SDL2 UI (/usr/lib/zlyme/moonlight/zlyme-moonlight-ui)
# storing UI preferences under /storage/.config/moonlight/ui.conf.
# Retained NextUI coexistence sessions keep the legacy moonlight-pak fallback.
# Both stream with this image's /usr/bin/moonlight (moonlight-embedded), whose
# pairing keys remain in /storage/.config/moonlight/keydir.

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

is_native_session() {
	if [ -n "${ZLYME_SESSION_FRONTEND:-}" ]; then
		[ "$ZLYME_SESSION_FRONTEND" = zlyme-ui ]
		return
	fi
	_marker=${ZLYME_FRONTEND_MARKER:-/usr/share/zlyme/frontend}
	[ -r "$_marker" ] && grep -qx 'name=zlyme-ui' "$_marker"
}

cd "$PAK_DIR" || exit 1

export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
if [ -r /usr/share/zlyme/pak-input.sh ]; then
	# shellcheck disable=SC1091
	. /usr/share/zlyme/pak-input.sh
fi
export SDL_GAMECONTROLLERCONFIG_FILE="${SDL_GAMECONTROLLERCONFIG_FILE:-/usr/lib/gamecontrollerdb.txt}"
export PATH="/usr/bin:/usr/sbin:/bin:/sbin:${PATH:-}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/storage/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/storage/.config}"

MOONLIGHT_BIN="${ZLYME_MOONLIGHT_BIN:-/usr/bin/moonlight}"
if is_native_session; then
	if [ ! -e "$MOONLIGHT_BIN" ]; then
		echo "missing $MOONLIGHT_BIN" >&2
		exit 1
	fi
	NATIVE_UI="${ZLYME_MOONLIGHT_UI_BIN:-/usr/lib/zlyme/moonlight/zlyme-moonlight-ui}"
	if [ ! -x "$NATIVE_UI" ]; then
		echo "missing $NATIVE_UI" >&2
		exit 1
	fi
	echo "=== Launching $PAK_NAME ($NATIVE_UI) at $(date) ==="
	echo 1 >/tmp/stay_awake 2>/dev/null || true
	command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true
	_stream=${ZLYME_MOONLIGHT_STREAM:-/tmp/zlyme-moonlight-stream}
	if [ -r "$_stream" ]; then
		_host=$(sed -n 's/^host=//p' "$_stream")
		_app=$(sed -n 's/^app=//p' "$_stream")
		rm -f "$_stream"
		if [ -n "$_host" ] && [ -n "$_app" ]; then
			exec "$NATIVE_UI" --stream "$_host" "$_app"
		fi
	fi
	exec "$NATIVE_UI" "$@"
fi

APP_BIN="moonlight-pak"
chmod +x "$PAK_DIR/$APP_BIN" 2>/dev/null || true
echo "=== Launching $PAK_NAME ($APP_BIN) at $(date) ==="
echo "platform=${PLATFORM:-unknown} device=${DEVICE:-unknown}"

if [ ! -e "./$APP_BIN" ]; then
	echo "missing $APP_BIN" >&2
	command -v show.elf >/dev/null 2>&1 && show.elf "Moonlight UI missing" 3
	exit 1
fi

if [ ! -e "$MOONLIGHT_BIN" ]; then
	echo "missing $MOONLIGHT_BIN" >&2
	command -v show.elf >/dev/null 2>&1 && show.elf "Moonlight is not installed" 3
	exit 1
fi

# Retained NextUI coexistence fallback: prebuilt Apostrophe expects ./font.ttf.
if [ -f /usr/share/nextui/res/font1.ttf ]; then
	mkdir -p "$PAK_DIR/res"
	cp -f /usr/share/nextui/res/font1.ttf "$PAK_DIR/font.ttf"
	cp -f /usr/share/nextui/res/font1.ttf "$PAK_DIR/res/font.ttf"
fi

echo 1 >/tmp/stay_awake 2>/dev/null || true
sleep 0.4
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true
command -v zlyme-bcsh >/dev/null 2>&1 && zlyme-bcsh >/dev/null 2>&1 || true
exec "./$APP_BIN" "$@"
