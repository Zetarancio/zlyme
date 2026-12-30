#!/bin/sh
# Host fixture for native idle suspend. It never writes mem or calls
# the production suspend helper.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "idle-suspend: $*" >&2; exit 1; }
src=$ROOT/package/system/zlyme-keylidmon
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}

mkdir -p "$work/udc/dummy" "$work/run"
printf '0\n' > "$work/charger"
printf 'not attached\n' > "$work/udc/dummy/state"
printf 'zlyme-shell 1\nkeep_awake_usb=1\nend\n' > "$work/shell.conf"

"$cc" -Wall -Wextra -Werror -Wno-unused-function -DZLYME_KEYLIDMON_IDLE_TEST \
	-DZLYME_KEYLID_IDLE_REQ="\"$work/run/idle-suspend\"" \
	-DZLYME_KEYLID_CHARGER="\"$work/charger\"" \
	-DZLYME_KEYLID_SHELL_CONF="\"$work/shell.conf\"" \
	-DZLYME_KEYLID_UDC="\"$work/udc\"" \
	-I"$src" -I"$ROOT/package/system/zlyme-input" \
	-o "$work/idle" "$src/zlyme-keylidmon.c" -lrt

run_idle() {
	rm -f "$work/sleep.mark"
	ZLYME_IDLE_SLEEP_MARK="$work/sleep.mark" "$work/idle" "$@"
}

printf 'suspend\n' > "$work/run/idle-suspend"
run_idle
[ ! -e "$work/run/idle-suspend" ] || fail "idle request was kept after suspend"
[ -f "$work/sleep.mark" ] || fail "supported idle request did not enter the suspend owner"

printf 'suspend\n' > "$work/run/idle-suspend"
printf '1\n' > "$work/charger"
run_idle
[ -f "$work/run/idle-suspend" ] || fail "charging consumed the idle request"
[ ! -e "$work/sleep.mark" ] || fail "charging entered suspend"
printf '0\n' > "$work/charger"

printf 'suspend\n' > "$work/run/idle-suspend"
printf 'configured\n' > "$work/udc/dummy/state"
run_idle
[ -f "$work/run/idle-suspend" ] || fail "USB keep-awake consumed the idle request"
[ ! -e "$work/sleep.mark" ] || fail "USB keep-awake entered suspend"

printf 'zlyme-shell 1\nkeep_awake_usb=0\nend\n' > "$work/shell.conf"
run_idle
[ ! -e "$work/run/idle-suspend" ] || fail "USB keep-awake off left the request"
[ -f "$work/sleep.mark" ] || fail "USB keep-awake off did not enter the suspend owner"
printf 'not attached\n' > "$work/udc/dummy/state"
printf 'zlyme-shell 1\nkeep_awake_usb=1\nend\n' > "$work/shell.conf"

printf 'suspend\n' > "$work/run/idle-suspend"
run_idle pak
[ -f "$work/run/idle-suspend" ] || fail "a pak screen consumed the idle request"
[ ! -e "$work/sleep.mark" ] || fail "a pak screen entered idle suspend"

printf 'suspend\n' > "$work/run/idle-suspend"
run_idle lid
[ ! -e "$work/run/idle-suspend" ] || fail "lid sleep left the idle request"
[ -f "$work/sleep.mark" ] || fail "lid sleep did not enter the suspend owner"
rm -f "$work/sleep.mark"
run_idle
[ ! -e "$work/sleep.mark" ] || fail "lid wake immediately re-entered idle suspend"

mkfifo "$work/charger.fifo"
"$cc" -Wall -Wextra -Werror -Wno-unused-function -DZLYME_KEYLIDMON_IDLE_TEST \
	-DZLYME_KEYLID_IDLE_REQ="\"$work/run/idle-suspend\"" \
	-DZLYME_KEYLID_CHARGER="\"$work/charger.fifo\"" \
	-DZLYME_KEYLID_SHELL_CONF="\"$work/shell.conf\"" \
	-DZLYME_KEYLID_UDC="\"$work/udc\"" \
	-I"$src" -I"$ROOT/package/system/zlyme-input" \
	-o "$work/idle-race" "$src/zlyme-keylidmon.c" -lrt
printf 'suspend\n' > "$work/run/idle-suspend"
rm -f "$work/sleep.mark"
ZLYME_IDLE_SLEEP_MARK="$work/sleep.mark" "$work/idle-race" &
race_pid=$!
sleep 0.3
rm -f "$work/run/idle-suspend"
printf '0\n' > "$work/charger.fifo"
wait "$race_pid"
[ ! -e "$work/sleep.mark" ] || fail "wake unlink lost the race with idle suspend"

echo "idle suspend ok"
