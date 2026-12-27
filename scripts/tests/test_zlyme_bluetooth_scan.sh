#!/bin/sh
# Host checks for zlyme-bluetooth scan failure. No radio and no store writes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
fail() { echo "bluetooth-scan: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/hci0" "$work/bin"

cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
case "$1" in
	scan)
		if [ "${ZLYME_BT_SCAN_OK:-1}" != 1 ]; then
			printf 'Failed to start discovery: org.bluez.Error.Failed\n'
			exit 1
		fi
		# BlueZ 5.88 keeps a successful noninteractive scan on running.
		printf 'Discovery started\n'
		if [ "$2" = on ]; then
			sleep 8
		fi
		exit 0
		;;
	devices)
		printf 'Device 11:22:33:44:55:66 Headset\n'
		exit 0
		;;
	*) exit 1 ;;
esac
EOF
cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
printf 'variant boolean false\n'
EOF
chmod 0755 "$work/bin/bluetoothctl" "$work/bin/dbus-send"

if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_OK=0 "$BT" scan; then
	fail "failed discovery was reported as success"
fi
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_OK=1 "$BT" scan >"$work/ok.out" ||
	fail "successful discovery failed"
grep -q '^address	paired	trusted	connected	name$' "$work/ok.out" ||
	fail "successful discovery omitted the device table"
# A cancelled scan still attempts to stop discovery.
cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
case "$1" in
	scan)
		printf '%s\n' "$2" >> "$ZLYME_BT_SCAN_LOG"
		if [ "$2" = on ]; then
			printf 'Discovery started\n'
			sleep 8
		fi
		exit 0
		;;
	devices) printf 'Device 11:22:33:44:55:66 Headset\n'; exit 0 ;;
	*) exit 1 ;;
esac
EOF
chmod 0755 "$work/bin/bluetoothctl"
: > "$work/scan.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_LOG="$work/scan.log" \
	ZLYME_BT_SCAN_PID="$work/scan.pid" \
	setsid "$BT" scan >/dev/null &
scan_pid=$!
sleep 1
kill -TERM "$scan_pid" 2>/dev/null || fail "could not signal the scan helper"
wait "$scan_pid" 2>/dev/null || true
grep -qx off "$work/scan.log" || fail "cancelled discovery did not attempt scan off"
# SIGKILL cannot run the helper trap. The watchdog must still stop discovery.
: > "$work/scan.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_LOG="$work/scan.log" \
	ZLYME_BT_SCAN_PID="$work/scan.pid" \
	setsid "$BT" scan >/dev/null &
scan_pid=$!
sleep 1
kill -KILL "$scan_pid" 2>/dev/null || fail "could not kill the scan helper"
wait "$scan_pid" 2>/dev/null || true
sleep 1
grep -qx off "$work/scan.log" || fail "killed discovery did not attempt scan off"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_SCAN_LOG="$work/scan.log" "$BT" scan-off || fail "scan-off failed"

echo "bluetooth scan ok"
