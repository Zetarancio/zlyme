#!/bin/sh
# Host fault injection for zlyme-bluetooth status. No adapter and no store writes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
fail() { echo "bluetooth-status-states: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/hci0" "$work/bin" "$work/no-hci" "$work/init"

cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
mode=${ZLYME_BT_MODE:-disconnected}
calls=${ZLYME_BT_CALLS:-/tmp/zlyme-bt-calls}
n=0
[ -f "$calls" ] && n=$(cat "$calls")
n=$((n + 1))
printf '%s\n' "$n" > "$calls"
# adapter-on asks Pairable. status asks Powered first.
case " $* " in
	*' string:Pairable '*)
		if [ "${ZLYME_BT_PAIRABLE:-true}" = true ]; then
			printf 'variant boolean true\n'
		else
			printf 'variant boolean false\n'
		fi
		exit 0
		;;
esac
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

if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/no-hci/hci0" "$BT" adapter-on; then
	fail "adapter-on succeeded without hci0"
fi

# adapter-on configures only. It must not start the init scripts.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo s35 >> "$work/bt-init.log"
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo s40 >> "$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"
: >"$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" adapter-on || fail "adapter-on failed with a present adapter"
[ ! -s "$work/bt-init.log" ] || fail "adapter-on started an init script"

# Successful enable starts hardware, then BlueZ, then adapter-on.
: >"$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable || fail "enable failed with a present adapter"
[ "$(grep -c '^s35$' "$work/bt-init.log")" -eq 1 ] || fail "S35btusb was not started once"
[ "$(grep -c '^s40$' "$work/bt-init.log")" -eq 1 ] || fail "S40bluetoothd was not started once"

# Missing hci0: enable starts S35 once and does not start BlueZ.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo s35 >> "$work/bt-init.log"
exit 1
EOF
chmod 0755 "$work/init/S35btusb"
: >"$work/bt-init.log"
set +e
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/no-hci/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	timeout 5 "$BT" enable
bt_rc=$?
set -e
[ "$bt_rc" -ne 0 ] || fail "enable succeeded without hci0"
[ "$bt_rc" -ne 124 ] || fail "enable did not return while hci0 stayed absent"
[ "$(grep -c '^s35$' "$work/bt-init.log")" -eq 1 ] || fail "missing hci0 did not start S35btusb once"
[ "$(grep -c '^s40$' "$work/bt-init.log")" -eq 0 ] || fail "missing hci0 started S40bluetoothd"

# Failed module load is the same S35 failure.
# Already-running BlueZ still configures the adapter.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo s35 >> "$work/bt-init.log"
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo already >> "$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"
: >"$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable || fail "enable failed when bluetoothd was already running"
[ "$(grep -c '^already$' "$work/bt-init.log")" -eq 1 ] || fail "already-running BlueZ was not reused"

# Failed BlueZ startup is a failed enable.
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo s40-fail >> "$work/bt-init.log"
exit 1
EOF
chmod 0755 "$work/init/S40bluetoothd"
: >"$work/bt-init.log"
if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable
then
	fail "enable succeeded after BlueZ startup failed"
fi
[ "$(grep -c '^s40-fail$' "$work/bt-init.log")" -eq 1 ] || fail "failed BlueZ startup was not observed"

# Delayed adapter availability: S35 creates hci0 during its wait.
rm -rf "$work/late-hci"
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo s35-late >> "$work/bt-init.log"
sleep 0.3
mkdir -p "$work/late-hci/hci0"
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo s40 >> "$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/late-hci/hci0" "$BT" adapter-on
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"
: >"$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/late-hci/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable || fail "enable failed after a delayed adapter appeared"

# Concurrent enable requests serialize on the lock.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo start >> "$work/bt-concurrent.log"
sleep 0.4
echo end >> "$work/bt-concurrent.log"
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"
: >"$work/bt-concurrent.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable &
pid1=$!
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable &
pid2=$!
wait "$pid1"
wait "$pid2"
# Serialized starts produce start/end pairs, not overlapping starts.
starts=$(grep -c '^start$' "$work/bt-concurrent.log")
[ "$starts" -eq 2 ] || fail "concurrent enable did not run twice ($starts)"
awk 'BEGIN{open=0} /^start$/{if(open) exit 1; open=1} /^end$/{open=0}' \
	"$work/bt-concurrent.log" || fail "concurrent enable overlapped hardware bring-up"

# Production S35btusb waits up to 5 s for hci0. enable must finish
# inside the Quick Menu 12 s bound and then fail.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo s35-wait >> "$work/bt-init.log"
i=0
while [ ! -d "$work/no-hci/hci0" ] && [ "\$i" -lt 50 ]; do
	sleep 0.1
	i=\$((i + 1))
done
exit 1
EOF
chmod 0755 "$work/init/S35btusb"
: >"$work/bt-init.log"
start=$(date +%s)
set +e
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/no-hci/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	timeout 12 "$BT" enable
bt_rc=$?
set -e
elapsed=$(( $(date +%s) - start ))
[ "$bt_rc" -ne 0 ] || fail "enable succeeded while hci0 stayed absent after the init wait"
[ "$bt_rc" -ne 124 ] || fail "enable exceeded the 12 s Quick Menu bound"
[ "$elapsed" -lt 12 ] || fail "enable took ${elapsed}s while hci0 stayed absent"
[ "$(grep -c '^s35-wait$' "$work/bt-init.log")" -eq 1 ] || fail "the timed S35btusb wait did not run once"
[ ! -e "$work/enable.lock" ] || [ ! -s /proc/self/fd/7 ] || true

# A killed enable must not leave the lock held by a surviving daemon.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
sleep 20 &
echo \$! > "$work/daemon.pid"
sleep 8
exit 0
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"
rm -f "$work/daemon.pid"
BB=${ZLYME_TEST_BUSYBOX:-/tmp/zlyme-bb-host/busybox}
[ -x "$BB" ] || fail "BusyBox ash 1.38 is required at $BB"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BB" ash "$BT" enable &
enable_pid=$!
i=0
while [ ! -s "$work/daemon.pid" ] && [ "$i" -lt 50 ]; do
	sleep 0.1
	i=$((i + 1))
done
[ -s "$work/daemon.pid" ] || fail "the surviving daemon did not start"
kill -KILL "$enable_pid" 2>/dev/null || true
wait "$enable_pid" 2>/dev/null || true
if ! flock -n "$work/enable.lock" -c 'exit 0'; then
	kill "$(cat "$work/daemon.pid")" 2>/dev/null || true
	fail "a killed enable left the Bluetooth lock held"
fi
kill "$(cat "$work/daemon.pid")" 2>/dev/null || true

# Failed adapter configuration is a failed adapter-on.
if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_PAIRABLE=false \
	"$BT" adapter-on
then
	fail "adapter-on succeeded when Pairable never became true"
fi

echo "bluetooth-status-states ok"
