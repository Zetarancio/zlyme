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

write_ctl() {
	cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
orig=$*
timeout_s=
while [ $# -gt 0 ]; do
	case "$1" in
		--timeout|-t)
			timeout_s=$2
			shift 2
			;;
		*)
			break
			;;
	esac
done
printf '%s\n' "$orig" >> "${ZLYME_BT_SCAN_LOG:-/dev/null}"
case "$1" in
	scan)
		if [ "${ZLYME_BT_SCAN_MODE:-ok}" = fail ]; then
			printf 'Failed to start discovery: org.bluez.Error.Failed\n'
			exit 1
		fi
		if [ "${ZLYME_BT_SCAN_MODE:-ok}" = filter-only ]; then
			# Observed BlueZ 5.88 false success: filter setup, no discovery.
			printf 'SetDiscoveryFilter success\n'
			exit 0
		fi
		[ "$timeout_s" = 8 ] || exit 1
		[ "$2" = on ] || exit 1
		if [ -n "${ZLYME_BT_CLIENT_PID:-}" ]; then
			printf '%s\n' "$$" > "$ZLYME_BT_CLIENT_PID"
		fi
		printf 'SetDiscoveryFilter success\n'
		printf 'Discovery started\n'
		if [ "${ZLYME_BT_SCAN_MODE:-ok}" = hang ]; then
			sleep 20
			exit 1
		fi
		sleep 8
		# bluetoothctl --timeout exits through timeout_quit.
		exit 1
		;;
	devices)
		if [ "${ZLYME_BT_DEVICES_MODE:-ok}" = fail ]; then
			exit 1
		fi
		if [ "${ZLYME_BT_DEVICES_MODE:-ok}" = empty ]; then
			exit 0
		fi
		printf 'Device 11:22:33:44:55:66 Headset\n'
		exit 0
		;;
	*) exit 1 ;;
esac
EOF
	chmod 0755 "$work/bin/bluetoothctl"
}

cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
prop=
for arg in "$@"; do
	case "$arg" in
		string:Paired|string:Trusted|string:Connected|string:Alias) prop=${arg#string:} ;;
	esac
done
case "$prop" in
	Alias)
		printf 'method return time=0.0 sender=:1.0 -> destination=:1.1 serial=1 reply_serial=1\n'
		printf '   variant       string "Headset"\n'
		;;
	Paired|Trusted|Connected)
		printf 'method return time=0.0 sender=:1.0 -> destination=:1.1 serial=1 reply_serial=1\n'
		printf '   variant       boolean false\n'
		;;
	*)
		exit 1
		;;
esac
EOF
chmod 0755 "$work/bin/dbus-send"

run_scan() {
	PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
		ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_LOG="$work/scan.log" \
		ZLYME_BT_SCAN_MODE="${ZLYME_BT_SCAN_MODE:-ok}" \
		ZLYME_BT_DEVICES_MODE="${ZLYME_BT_DEVICES_MODE:-ok}" \
		ZLYME_BT_CLIENT_PID="${ZLYME_BT_CLIENT_PID:-}" \
		"$BT" scan
}

write_ctl
: > "$work/scan.log"
if ZLYME_BT_SCAN_MODE=fail run_scan; then
	fail "failed discovery was reported as success"
fi
if ZLYME_BT_SCAN_MODE=filter-only run_scan; then
	fail "filter-only success was reported as discovery"
fi
: > "$work/scan.log"
ZLYME_BT_SCAN_MODE=ok ZLYME_BT_DEVICES_MODE=ok run_scan >"$work/ok.out" ||
	fail "successful discovery failed"
grep -q '^--timeout 8 scan on$' "$work/scan.log" ||
	fail "scan did not keep the initiating client alive with --timeout 8"
grep -q '^address	paired	trusted	connected	name$' "$work/ok.out" ||
	fail "successful discovery omitted the device table"
grep -q '^11:22:33:44:55:66	false	false	false	Headset$' "$work/ok.out" ||
	fail "successful discovery omitted the expected device row"
ZLYME_BT_DEVICES_MODE=empty run_scan >"$work/empty.out" ||
	fail "completed discovery with no devices failed"
grep -q '^address	paired	trusted	connected	name$' "$work/empty.out" ||
	fail "empty discovery omitted the device table"
if ZLYME_BT_DEVICES_MODE=fail run_scan; then
	fail "unavailable enumeration was reported as success"
fi
# Outer bound is not native --timeout completion. Discovery started is not enough.
if ZLYME_BT_SCAN_MODE=hang run_scan; then
	fail "outer timeout was reported as a completed scan"
fi
# A cancelled scan still stops the owned discovery client.
write_ctl
: > "$work/scan.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_LOG="$work/scan.log" \
	ZLYME_BT_SCAN_PID="$work/scan.pid" ZLYME_BT_CLIENT_PID="$work/client.pid" \
	ZLYME_BT_SCAN_MODE=ok \
	setsid "$BT" scan >/dev/null &
scan_pid=$!
sleep 1
agent_pid=
sleep 30 &
agent_pid=$!
kill -TERM "$scan_pid" 2>/dev/null || fail "could not signal the scan helper"
wait "$scan_pid" 2>/dev/null || true
sleep 1
[ ! -f "$work/scan.pid" ] || fail "cancelled discovery left the owned client pid"
[ -f "$work/client.pid" ] || fail "cancelled discovery did not record the mock client"
client_pid=$(cat "$work/client.pid")
if kill -0 "$client_pid" 2>/dev/null; then
	fail "cancelled discovery left the mock client running"
fi
kill -0 "$agent_pid" 2>/dev/null || fail "cancelled discovery stopped the pairing agent fixture"
kill "$agent_pid" 2>/dev/null || true
wait "$agent_pid" 2>/dev/null || true
grep -q '^--timeout 8 scan on$' "$work/scan.log" ||
	fail "cancelled discovery did not start the bounded client"
# SIGKILL cannot run the helper trap. The watchdog must still stop the owned client.
: > "$work/scan.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_LOG="$work/scan.log" \
	ZLYME_BT_SCAN_PID="$work/scan.pid" ZLYME_BT_CLIENT_PID="$work/client.pid" \
	ZLYME_BT_SCAN_MODE=ok \
	setsid "$BT" scan >/dev/null &
scan_pid=$!
sleep 1
kill -KILL "$scan_pid" 2>/dev/null || fail "could not kill the scan helper"
wait "$scan_pid" 2>/dev/null || true
sleep 1
[ ! -f "$work/scan.pid" ] || fail "killed discovery left the owned client pid"
[ -f "$work/client.pid" ] || fail "killed discovery did not record the mock client"
client_pid=$(cat "$work/client.pid")
if kill -0 "$client_pid" 2>/dev/null; then
	fail "killed discovery left the mock client running"
fi
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_SCAN_PID="$work/scan.pid" "$BT" scan-off || fail "scan-off failed"

echo "bluetooth scan ok"
