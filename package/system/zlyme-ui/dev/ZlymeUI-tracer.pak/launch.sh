#!/bin/sh
# Development tracer. This directory is not installed and not seeded.
# Copy it to the card's Tools folder for one test, run it from NextUI,
# then remove it. MENU+START uses the normal pak cleanup.
#
# mode is one line: interactive, screenshot, or shell. The default is
# interactive. shell is the native foundation and is not the product frontend.
# The session starts this script with the working directory on /storage,
# so the mode file is read from this pak directory, not from ".".
PAK_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
cd "$PAK_DIR" || exit 1

# Library preparation is not logging. A missing log script must not skip it.
if [ -n "${ROM:-}" ]; then
	_prep=${ZLYME_LAUNCH_PREP_SH:-/usr/share/zlyme/launch-prep.sh}
	# shellcheck disable=SC1090
	. "$_prep" || exit 1
fi
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh

UI=${ZLYME_UI_TRACER:-/usr/bin/zlyme-ui}
mode=interactive
if [ -r "$PAK_DIR/mode" ]; then
	mode=$(head -n 1 "$PAK_DIR/mode")
fi
case "$mode" in
	interactive|screenshot|shell) ;;
	*)
		echo "zlyme-ui tracer: mode must be interactive, screenshot, or shell" >&2
		exit 1
		;;
esac

run=$(mktemp -d /tmp/zlyme-ui-tracer.XXXXXX) || exit 1
shot=$run/frame.png
log=$run/tracer.log
printf '%s\n' "$run" > /tmp/zlyme-ui-tracer-latest
echo "zlyme-ui tracer directory $run" >&2

case "$mode" in
	interactive)
		# One capture, then the frame stays until Escape or a later button.
		exec "$UI" --screenshot "$shot" >"$log" 2>&1
		;;
	screenshot)
		exec "$UI" --frames 1 --screenshot "$shot" >"$log" 2>&1
		;;
	shell)
		exec "$UI" --shell >"$log" 2>&1
		;;
esac
