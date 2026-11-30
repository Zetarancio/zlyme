#!/bin/sh
# Explicit WHDLoad install. A confirms. B cancels. Game launches do not come here.
# Comment out to skip this pak's log (About → System logs).
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh

LIB=${ZLYME_AMIBERRY_WHDBOOT_LIB:-/usr/share/zlyme/amiberry-whdboot.sh}
PRESENTER=${ZLYME_AMIBERRY_PRESENTER:-minui-presenter}
# shellcheck disable=SC1090
. "$LIB"

if [ -n "${USERDATA_PATH:-}" ]; then
	HOME=$USERDATA_PATH
	export HOME
fi

present() {
	_msg=$1
	_confirm=$2
	_cancel=$3
	if [ ! -x "$PRESENTER" ] && ! command -v "$PRESENTER" >/dev/null 2>&1; then
		printf '%s\n' "$_msg" >&2
		return 1
	fi
	"$PRESENTER" \
		--message "$_msg" \
		--message-alignment top \
		--confirm-button A --confirm-text "$_confirm" --confirm-show \
		--cancel-button B --cancel-text "$_cancel" --cancel-show \
		--timeout 0
}

ask='WHDLoad is not included.
A downloads it from whdload.de.
B leaves it uninstalled.'

if [ "${ZLYME_AMIBERRY_WHDBOOT_CONFIRM:-}" = "yes" ]; then
	confirmed=0
elif [ "${ZLYME_AMIBERRY_WHDBOOT_CONFIRM:-}" = "no" ]; then
	confirmed=1
else
	present "$ask" "Download" "Back"
	confirmed=$?
fi
if [ "$confirmed" -ne 0 ]; then
	exit 0
fi

amiberry_whdboot_fetch
status=$?
case "$status" in
	0)
		present "WHDLoad is installed.
.lha games can use it." "OK" "Back" || true
		;;
	2)
		present "WHDLoad setup is incomplete.
Downloaded files were kept.
Check Wi-Fi and run this again." "OK" "Back" || true
		;;
	*)
		present "WHDLoad setup failed.
Downloaded files were kept.
Check Wi-Fi and run this again." "OK" "Back" || true
		;;
esac
exit "$status"
