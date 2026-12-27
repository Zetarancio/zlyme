#!/bin/sh
# Host fault injection for zlyme-bluetooth status. No adapter and no store writes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
fail() { echo "bluetooth-status-states: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cleanup_pids() {
	for f in "$work/bluetoothd.pid" "$work/daemon.pid" "$work/s35.pid" \
		"$work/adapter.pid" "$work/off-dbus.pid" "$work/on-dbus.pid" \
		"$work/modprobe.pid" "$work/hold.pid"; do
		[ -s "$f" ] || continue
		kill "$(cat "$f")" 2>/dev/null || true
	done
}
trap 'cleanup_pids; rm -rf "$work"' EXIT
mkdir -p "$work/hci0" "$work/bin" "$work/no-hci" "$work/init" "$work/bbpath" "$work/run"
BB=${ZLYME_TEST_BUSYBOX:-/tmp/zlyme-bb-host/busybox}
[ -x "$BB" ] || fail "BusyBox ash 1.38 is required at $BB"
ln -sf "$BB" "$work/bbpath/timeout"
ln -sf "$BB" "$work/bbpath/flock"
ln -sf "$BB" "$work/bbpath/setsid"
# Production uses BusyBox timeout, which kills only the direct child.
PATH="$work/bbpath:$PATH"
export ZLYME_BT_LOCK="$work/enable.lock"
cat >"$work/bin/zlyme-ctl" <<'EOF'
#!/bin/sh
case "${1:-}" in
	want) exit 0 ;;
	set) exit 0 ;;
	*) exit 1 ;;
esac
EOF
chmod 0755 "$work/bin/zlyme-ctl"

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

# Status used a counted reply. Adapter configuration needs a stable
# Powered and Pairable answer.
printf 'true\n' > "$work/powered"
cat >"$work/bin/dbus-send" <<EOF
#!/bin/sh
state="$work/powered"
case " \$* " in
	*Powered*boolean:false*) printf 'false\n' > "\$state" ;;
	*Powered*boolean:true*) printf 'true\n' > "\$state" ;;
esac
case " \$* " in
	*' string:Pairable '*)
		if [ "\${ZLYME_BT_PAIRABLE:-true}" = true ]; then
			printf 'variant boolean true\n'
		else
			printf 'variant boolean false\n'
		fi
		;;
	*' string:Powered '*)
		if [ "\$(cat "\$state")" = false ]; then
			printf 'variant boolean false\n'
		else
			printf 'variant boolean true\n'
		fi
		;;
	*) printf 'variant boolean true\n' ;;
esac
exit 0
EOF
chmod 0755 "$work/bin/dbus-send"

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

# An overlapping enable must not wait on the lifecycle lock. BusyBox
# flock -n fails immediately, and a later request can succeed.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo start >> "$work/bt-concurrent.log"
sleep 0.4
echo end >> "$work/bt-concurrent.log"
mkdir -p "$work/hci0"
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"
: >"$work/bt-concurrent.log"
"$BB" flock "$work/enable.lock" sleep 3 &
holder=$!
held=0
i=0
while [ "$i" -lt 40 ]; do
	if ! flock -n "$work/enable.lock" -c 'exit 0'; then
		held=1
		break
	fi
	i=$((i + 1))
	sleep 0.05
done
[ "$held" -eq 1 ] || fail "the contention holder did not take the Bluetooth lock"
set +e
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	timeout 2 "$BT" enable
overlap_rc=$?
set -e
[ "$overlap_rc" -ne 0 ] || fail "overlapping enable succeeded while the lock was held"
[ "$overlap_rc" -ne 124 ] || fail "overlapping enable waited on the lifecycle lock"
[ ! -s "$work/bt-concurrent.log" ] || fail "overlapping enable started hardware bring-up"
wait "$holder"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable || fail "enable failed after the overlapping request"
grep -q '^start$' "$work/bt-concurrent.log" || fail "later enable did not start hardware bring-up"

# Production S35btusb waits up to 5 s for hci0. enable must return and fail.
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
[ "$bt_rc" -ne 124 ] || fail "enable exceeded the helper wait"
[ "$elapsed" -lt 12 ] || fail "enable took ${elapsed}s while hci0 stayed absent"
[ "$(grep -c '^s35-wait$' "$work/bt-init.log")" -eq 1 ] || fail "the timed S35btusb wait did not run once"

# Restore a working S35/S40 pair.
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo s35 >> "$work/bt-init.log"
mkdir -p "$work/hci0"
exit 0
EOF
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo s40 >> "$work/bt-init.log"
PATH="$work/bin:\$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on || exit 1
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"

# A started daemon must not inherit the lifecycle lock.
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo s40 >> "$work/bt-init.log"
sleep 8 &
echo \$! > "$work/daemon.pid"
PATH="$work/bin:\$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on || exit 1
EOF
chmod 0755 "$work/init/S40bluetoothd"
rm -f "$work/daemon.pid"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable || fail "enable failed before the lock-inheritance check"
[ -s "$work/daemon.pid" ] || fail "the surviving daemon did not start"
if ! flock -n "$work/enable.lock" -c 'exit 0'; then
	fail "enable left the Bluetooth lock held"
fi
daemon_pid=$(cat "$work/daemon.pid")
if [ -e "/proc/$daemon_pid/fd/7" ]; then
	fail "the surviving daemon inherited the Bluetooth lock"
fi
kill "$daemon_pid" 2>/dev/null || true

# Failed adapter configuration is a failed adapter-on.
if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_PAIRABLE=false \
	"$BT" adapter-on; then
	fail "adapter-on succeeded when Pairable never became true"
fi

# Missing timeout must not start an unbounded enable.
mkdir -p "$work/no-timeout"
for tool in sh flock grep cat mkdir sleep date chmod rm mv wc tr sed awk dirname basename pwd; do
	src=$(command -v "$tool") || continue
	ln -sf "$src" "$work/no-timeout/$tool"
done
ln -sf "$BB" "$work/no-timeout/flock"
if PATH="$work/bin:$work/no-timeout" ZLYME_BT_HCI="$work/hci0" \
	ZLYME_BT_S35="$work/init/S35btusb" ZLYME_BT_S40="$work/init/S40bluetoothd" \
	"$BT" enable
then
	fail "enable succeeded without timeout"
fi

# A slow D-Bus reply must not stretch adapter-on past its own bound.
# BusyBox timeout kills only the direct child. Replace this shell with
# sleep so a leftover grandchild cannot hold the reply pipe open.
cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
exec sleep 8
EOF
chmod 0755 "$work/bin/dbus-send"
start=$(date +%s)
set +e
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" timeout 12 "$BT" adapter-on
bt_rc=$?
set -e
elapsed=$(( $(date +%s) - start ))
[ "$bt_rc" -ne 0 ] || fail "adapter-on succeeded with a slow D-Bus reply"
[ "$bt_rc" -ne 124 ] || fail "slow D-Bus adapter-on exceeded its bound"
[ "$elapsed" -lt 8 ] || fail "slow D-Bus adapter-on took ${elapsed}s"

# Restore a fast adapter reply.
printf 'true\n' > "$work/powered"
cat >"$work/bin/dbus-send" <<EOF
#!/bin/sh
state="$work/powered"
case " \$* " in
	*Powered*boolean:false*) printf 'false\n' > "\$state" ;;
	*Powered*boolean:true*) printf 'true\n' > "\$state" ;;
esac
case " \$* " in
	*' string:Pairable '*) printf 'variant boolean true\n' ;;
	*' string:Powered '*)
		if [ "\$(cat "\$state")" = false ]; then
			printf 'variant boolean false\n'
		else
			printf 'variant boolean true\n'
		fi
		;;
	*) printf 'variant boolean true\n' ;;
esac
exit 0
EOF
chmod 0755 "$work/bin/dbus-send"
cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod 0755 "$work/bin/bluetoothctl"
cat >"$work/init/S40bluetoothd" <<EOF
#!/bin/sh
echo "s40 \$1" >> "$work/bt-init.log"
if [ "\$1" = start ]; then
	PATH="$work/bin:\$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-on || exit 1
fi
exit 0
EOF
cat >"$work/init/S35btusb" <<EOF
#!/bin/sh
echo "s35 \$1" >> "$work/bt-init.log"
if [ "\$1" = start ]; then
	mkdir -p "$work/hci0"
fi
if [ "\$1" = stop ]; then
	rm -rf "$work/hci0"
fi
exit 0
EOF
chmod 0755 "$work/init/S35btusb" "$work/init/S40bluetoothd"

# Complete disable stops discovery, powers the adapter off, stops BlueZ,
# and blocks Bluetooth hardware.
: >"$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" enable || fail "enable failed before disable"
: >"$work/bt-init.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" disable || fail "complete disable failed"
grep -qx 's40 stop' "$work/bt-init.log" || fail "disable did not stop S40bluetoothd"
grep -qx 's35 stop' "$work/bt-init.log" || fail "disable did not stop S35btusb"
[ ! -d "$work/hci0" ] || fail "disable left hci0 present"

# Already-off disable does not require a missing adapter to answer D-Bus.
rm -rf "$work/hci0"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" disable || fail "already-off disable required a missing adapter"

# Failed D-Bus still finishes the remaining shutdown and reports failure.
mkdir -p "$work/hci0"
printf 'true\n' > "$work/powered"
cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$work/bin/dbus-send"
: >"$work/bt-init.log"
if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_S35="$work/init/S35btusb" \
	ZLYME_BT_S40="$work/init/S40bluetoothd" ZLYME_BT_LOCK="$work/enable.lock" \
	"$BT" disable
then
	fail "disable succeeded when every D-Bus request failed"
fi
grep -qx 's40 stop' "$work/bt-init.log" || fail "failed D-Bus abandoned S40bluetoothd stop"
grep -qx 's35 stop' "$work/bt-init.log" || fail "failed D-Bus abandoned S35btusb stop"

# Restore a fast adapter reply.
printf 'true\n' > "$work/powered"
cat >"$work/bin/dbus-send" <<EOF
#!/bin/sh
state="$work/powered"
case " \$* " in
	*Powered*boolean:false*) printf 'false\n' > "\$state" ;;
	*Powered*boolean:true*) printf 'true\n' > "\$state" ;;
esac
case " \$* " in
	*' string:Pairable '*) printf 'variant boolean true\n' ;;
	*' string:Powered '*)
		if [ "\$(cat "\$state")" = false ]; then
			printf 'variant boolean false\n'
		else
			printf 'variant boolean true\n'
		fi
		;;
	*) printf 'variant boolean true\n' ;;
esac
exit 0
EOF
chmod 0755 "$work/bin/dbus-send"

# Missing flock must fail closed.
mkdir -p "$work/no-flock"
for tool in sh timeout grep cat mkdir sleep date chmod rm mv wc tr sed awk dirname basename pwd; do
	src=$(command -v "$tool") || continue
	ln -sf "$src" "$work/no-flock/$tool"
done
ln -sf "$BB" "$work/no-flock/timeout"
if PATH="$work/bin:$work/no-flock" ZLYME_BT_HCI="$work/hci0" \
	ZLYME_BT_S35="$work/init/S35btusb" ZLYME_BT_S40="$work/init/S40bluetoothd" \
	"$BT" enable
then
	fail "enable succeeded without flock"
fi

# adapter-off must not report success when every D-Bus request fails.
mkdir -p "$work/hci0"
cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$work/bin/dbus-send"
if PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" "$BT" adapter-off; then
	fail "adapter-off succeeded when every D-Bus request failed"
fi

if ! flock -n "$work/enable.lock" -c 'exit 0'; then
	fail "bluetooth status tests left the Bluetooth lock held"
fi

echo "bluetooth-status-states ok"
