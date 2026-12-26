#!/bin/sh
# Host fault injection for zlyme-bluetooth status. No adapter and no store writes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
fail() { echo "bluetooth-status-states: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/hci0" "$work/bin" "$work/no-hci"

cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
mode=${ZLYME_BT_MODE:-disconnected}
calls=${ZLYME_BT_CALLS:-/tmp/zlyme-bt-calls}
n=0
[ -f "$calls" ] && n=$(cat "$calls")
n=$((n + 1))
printf '%s\n' "$n" > "$calls"
if [ "$n" -eq 1 ]; then
	case "$mode" in
		off) printf 'variant boolean false\n' ;;
		unknown) exit 1 ;;
		*) printf 'variant boolean true\n' ;;
	esac
	exit 0
fi
if [ "$mode" = connected ]; then
	printf '%s\n' 'object path "/org/bluez/hci0/dev_11_22_33_44_55_66"' \
		'string "org.bluez.Device1"' 'string "Connected"' 'variant boolean true'
fi
exit 0
EOF
chmod 0755 "$work/bin/dbus-send"

status() {
	rm -f "$work/calls"
	PATH="$work/bin:$PATH" ZLYME_BT_HCI="$1" ZLYME_BT_DBUS="$work/bin/dbus-send" \
		ZLYME_BT_CALLS="$work/calls" ZLYME_BT_MODE="$2" "$BT" status
}

out=$(status "$work/no-hci/hci0" disconnected) || fail "missing adapter failed the status command"
printf '%s\n' "$out" | grep -qx 'bluetooth=unavailable' || fail "missing adapter was not unavailable ($out)"

out=$(status "$work/hci0" unknown) || fail "unanswered BlueZ failed the status command"
printf '%s\n' "$out" | grep -qx 'bluetooth=unknown' || fail "unanswered BlueZ was not unknown ($out)"

out=$(status "$work/hci0" off) || fail "powered-off adapter failed"
printf '%s\n' "$out" | grep -qx 'bluetooth=off' || fail "powered-off adapter was not off ($out)"

out=$(status "$work/hci0" disconnected) || fail "powered adapter with no device failed"
printf '%s\n' "$out" | grep -qx 'bluetooth=disconnected' || fail "idle adapter was not disconnected ($out)"

out=$(status "$work/hci0" connected) || fail "connected device failed"
printf '%s\n' "$out" | grep -qx 'bluetooth=connected' || fail "connected device was not connected ($out)"

echo "bluetooth-status-states ok"
