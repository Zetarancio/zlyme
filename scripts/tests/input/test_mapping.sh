#!/bin/sh
# The built-in pad: one map, one identity, and the drivers around it.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# One built-in button map
(
fresh
if [ -e "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ab-map" ]; then
	echo "zlyme-ab-map still installed" >&2
	exit 1
fi
if [ -e "$ROOT/package/system/inputplumber/zlyme_miyoo_flip_ab.yaml" ]; then
	echo "alternate capability map still present" >&2
	exit 1
fi
if grep -n ab_swap "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bootcfg" \
	"$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ctl" \
	"$ROOT/package/system/inputplumber/S31inputplumber" \
	"$ROOT/package/system/inputplumber/inputplumber.mk"; then
	echo "ab_swap consumer remains" >&2
	exit 1
fi
map=$ROOT/package/system/inputplumber/zlyme_miyoo_flip.yaml
awk '
	/event_code: BTN_EAST/ { east = 1; south = 0 }
	/event_code: BTN_SOUTH/ { south = 1; east = 0 }
	east && /button: South/ { print "east-south"; east = 0 }
	south && /button: East/ { print "south-east"; south = 0 }
' "$map" > "$work/ab-map"
grep -qx east-south "$work/ab-map"
grep -qx south-east "$work/ab-map"
rm -f "$work/ab-map"
grep -q 'a:b0,b:b1' "$ROOT/package/system/zlyme-input/gamecontrollerdb.txt"
)

# Left stick navigation
(
fresh
src=$ROOT/package/system/zlyme-ui/src
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/stick" "$src/stick_nav_test.cpp"
"$work/stick"
)

# The capability map of the built-in pad
(
fresh
dir=$ROOT/package/system/inputplumber
map=$dir/zlyme_miyoo_flip.yaml
dev=$dir/20-zlyme_miyoo_flip.yaml
got=$(mktemp)
want=$(mktemp)
trap 'rm -f "$got" "$want"' EXIT
awk '
	/event_code:/ { code = $2; vt = "" }
	/value_type:/ { vt = $2 }
	/button:/ { print code, vt, "button", $2 }
	/name: LeftTrigger/ { print code, vt, "trigger", "LeftTrigger" }
	/name: RightTrigger/ { print code, vt, "trigger", "RightTrigger" }
' "$map" >"$got"
printf '%s\n' \
	"BTN_DPAD_UP button button DPadUp" \
	"BTN_DPAD_DOWN button button DPadDown" \
	"BTN_DPAD_LEFT button button DPadLeft" \
	"BTN_DPAD_RIGHT button button DPadRight" \
	"BTN_TL2 trigger trigger LeftTrigger" \
	"BTN_TR2 trigger trigger RightTrigger" \
	"BTN_EAST button button South" \
	"BTN_SOUTH button button East" \
	"BTN_NORTH button button North" \
	"BTN_WEST button button West" >"$want"
cmp -s "$want" "$got"
grep -q 'd951ef9df713a3ad3a88645a8c07b79ea5592274/rootfs/usr/share/inputplumber/schema/capability_map_v2.json' "$map"
if grep -q 'InputPlumber/main/' "$map"; then
	echo "schema hint must stay pinned" >&2
	exit 1
fi
grep -q 'id: zlyme_miyoo_flip' "$map"
if [ -e "$dir/zlyme_miyoo_flip_ab.yaml" ]; then
	echo "selectable A/B map must be gone" >&2
	exit 1
fi
grep -q 'capability_map_id: zlyme_miyoo_flip' "$dev"
grep -q 'auto_manage: false' "$dev"
grep -q 'persist: false' "$dev"
grep -q '  - xb360' "$dev"
)

# Another pad becomes a second virtual xb360 pad
(
fresh
dir=$ROOT/package/system/inputplumber
ext=$dir/80-zlyme_external_gamepad.yaml
flip=$dir/20-zlyme_miyoo_flip.yaml
grep -q 'name: External Gamepad' "$ext"
grep -q 'maximum_sources: 1' "$ext"
grep -q 'auto_manage: false' "$ext"
grep -q 'persist: false' "$ext"
grep -q '  - xb360' "$ext"
grep -q 'ID_INPUT_JOYSTICK' "$ext"
grep -q 'sys_name: "event\*"' "$ext"
if grep -q 'mouse\|keyboard' "$ext"; then
	echo "external target must be xb360 only" >&2
	exit 1
fi
# Sorted config load: the specific Flip file is considered first.
printf '%s\n%s\n' "$(basename "$flip")" "$(basename "$ext")" | sort -C
)

# InputPlumber can look for devices again
(
fresh
dir=$ROOT/package/system/inputplumber
patch=$dir/0001-rescan-devices.patch
grep -q 'RescanDevices' "$patch"
grep -q 'discover_all_devices' "$patch"
grep -q 'fn rescan_devices' "$patch"
grep -q 'DevicesCommand::Rescan' "$patch"
)

# Start and stop of S31inputplumber
(
fresh
root=$work
mkdir -p "$root/bin"
# The script puts the system directories first, and a host can have its own
# start-stop-daemon there.
script=$root/S31inputplumber
sed "s#^export PATH=/usr/sbin#export PATH=$root/bin:/usr/sbin#" \
	"$ROOT/package/system/inputplumber/S31inputplumber" > "$script"
grep -q "^export PATH=$root/bin:" "$script" || fail "S31inputplumber no longer sets its path here"
chmod 0755 "$script"
cat > "$root/bin/start-stop-daemon" <<'EOF'
#!/bin/sh
pidfile= execbin=
mode=
while [ $# -gt 0 ]; do
	case "$1" in
		-S) mode=start; shift ;;
		-K) mode=stop; shift ;;
		-q|-b|-m) shift ;;
		-p) pidfile=$2; shift 2 ;;
		--exec) execbin=$2; shift 2 ;;
		*) shift ;;
	esac
done
if [ "$mode" = start ]; then
	if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
		exit 1
	fi
	"$execbin" &
	echo $! > "$pidfile"
	# The caller reads what the program was given.
	while [ ! -s "$INPUTPLUMBER_ENV_DUMP.done" ]; do sleep 0.02; done
	exit 0
fi
if [ "$mode" = stop ]; then
	if [ -f "$pidfile" ]; then
		kill "$(cat "$pidfile")" 2>/dev/null || true
	fi
	exit 0
fi
exit 1
EOF
chmod +x "$root/bin/start-stop-daemon"
cat > "$root/fake-ip" <<'EOF'
#!/bin/sh
env > "$INPUTPLUMBER_ENV_DUMP"
echo done > "$INPUTPLUMBER_ENV_DUMP.done"
exec sleep 30
EOF
chmod +x "$root/fake-ip"
export PATH="$root/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export INPUTPLUMBER_BIN="$root/fake-ip"
export INPUTPLUMBER_PIDFILE="$root/ip.pid"
export INPUTPLUMBER_LOG="$root/ip.log"
export INPUTPLUMBER_ENV_DUMP="$root/env"

"$script" start
pid=$(cat "$INPUTPLUMBER_PIDFILE")
kill -0 "$pid"
grep -q '^INSECURE_DISABLE_POLKIT=1$' "$INPUTPLUMBER_ENV_DUMP"
grep -q '^HIDE_DEVICES_FROM_ROOT=0$' "$INPUTPLUMBER_ENV_DUMP"
if grep -q '^ENABLE_METRICS=' "$INPUTPLUMBER_ENV_DUMP"; then
	echo "metrics must stay unset" >&2
	exit 1
fi
"$script" start
test "$(cat "$INPUTPLUMBER_PIDFILE")" = "$pid"
"$script" stop
# A signalled process stays in /proc until its parent collects it.
n=0
while [ "$(sed 's/^.*) //; s/ .*//' "/proc/$pid/stat" 2>/dev/null)" = S ]; do
	n=$((n + 1))
	[ "$n" -lt 100 ] || fail "stop left the daemon running"
	sleep 0.02
done
echo 999999 > "$INPUTPLUMBER_PIDFILE"
"$script" start
newpid=$(cat "$INPUTPLUMBER_PIDFILE")
test "$newpid" != 999999
kill -0 "$newpid"
"$script" stop
)

# The order of the pads
(
fresh
dir=$ROOT/package/system/zlyme-input
cc=${CC:-gcc}
out=$(mktemp)
trap 'rm -f "$out"' EXIT
"$cc" -Wall -Wextra -o "$out" "$dir/order_test.c" "$dir/order.c"
"$out"
)

# Pads that come and go
(
fresh
dir=$ROOT/package/system/zlyme-input
cc=${CC:-gcc}
out=$(mktemp)
trap 'rm -f "$out"' EXIT
"$cc" -Wall -Wextra -Werror -o "$out" "$dir/lifecycle_test.c" "$dir/lifecycle.c"
"$out"
)

# MENU and START
(
fresh
dir=$ROOT/package/system/zlyme-session
cc=${CC:-gcc}
out=$(mktemp)
trap 'rm -f "$out"' EXIT
"$cc" -Wall -Wextra -Werror -o "$out" "$dir/hotkey_logic_test.c"
"$out"
)

# No launcher opens the physical pad
(
fresh
root=$ROOT

fail=0

say() {
	printf '%s\n' "$1"
}

scan() {
	# shellcheck disable=SC2086
	hit=$(grep -r -n -E -I \
		-e 'Miyoo Flip Gamepad' \
		-e '/dev/input/js0' \
		-e '/dev/js0' \
		-e '/dev/input/event[0-9]' \
		-e 'retrogame_joypad' \
		--exclude=gamecontrollerdb.txt \
		--exclude=app_pad_abi_test.sh \
		--exclude-dir=gamepad-ff \
		"$root/package/system/zlyme-session/paks" \
		"$root/package/system/zlyme-emu-paks/paks" \
		"$root/package/system/portmaster" \
		"$root/package/emulators" \
		"$root/board/my355/fsoverlay/usr" \
		2>/dev/null || true)
	if [ -n "$hit" ]; then
		say "$hit"
		fail=1
	fi
}

scan

if grep -r -n 'pico8-splore-pad' \
	"$root/package" "$root/board/my355/fsoverlay" >/dev/null 2>&1; then
	say "pico8-splore-pad is still referenced"
	fail=1
fi

session=$root/package/system/zlyme-session/zlyme-session
launch=$root/package/system/zlyme-session/pak-launch.sh
if ! grep -q 'zlyme-pak-hotkey' "$launch"; then
	say "pak launch does not arm zlyme-pak-hotkey"
	fail=1
fi
if ! grep -q 'zlyme-pak-spawn' "$launch"; then
	say "pak launch does not spawn a pak session"
	fail=1
fi
# The filter is a string inside the child shell, not a source in the parent.
if grep -n '^[[:space:]]*\. /usr/share/zlyme/pak-input.sh' "$session" >/dev/null 2>&1; then
	say "session sources pak-input.sh in the parent shell"
	fail=1
fi

if [ "$fail" -ne 0 ]; then
	say "APP_PAD_ABI_FAIL"
	exit 1
fi
)

echo "$suite ok"
