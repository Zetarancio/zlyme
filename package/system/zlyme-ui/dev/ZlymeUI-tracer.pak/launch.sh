#!/bin/sh
# Development tracer. This directory is not installed and not seeded.
# For one hardware test, copy it to the card's Tools folder, run it from
# NextUI, then remove it. MENU+START uses the normal pak cleanup.
#
# ./mode is one line: interactive or screenshot. The default is interactive.
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh

mode=interactive
if [ -r ./mode ]; then
	mode=$(head -n 1 ./mode)
fi
case "$mode" in
	interactive)
		exec /usr/bin/zlyme-ui
		;;
	screenshot)
		exec /usr/bin/zlyme-ui --frames 1 --screenshot /tmp/zlyme-ui-tracer.png
		;;
	*)
		echo "zlyme-ui tracer: mode must be interactive or screenshot" >&2
		exit 1
		;;
esac
