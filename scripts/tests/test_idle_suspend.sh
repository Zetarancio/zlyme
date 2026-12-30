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
# The motor helper is slow here, so a caller that waits for it is seen.
cat > "$work/ff" << EOF
#!/bin/sh
sleep 1
printf '%s\\n' "\$*" >> "$work/pulse"
EOF
chmod 0755 "$work/ff"

"$cc" -Wall -Wextra -Werror -Wno-unused-function -DZLYME_KEYLIDMON_IDLE_TEST \
	-DZLYME_KEYLID_IDLE_REQ="\"$work/run/idle-suspend\"" \
	-DZLYME_KEYLID_CHARGER="\"$work/charger\"" \
	-DZLYME_KEYLID_SHELL_CONF="\"$work/shell.conf\"" \
	-DZLYME_KEYLID_UDC="\"$work/udc\"" \
	-DZLYME_KEYLID_FF="\"$work/ff\"" \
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
	-DZLYME_KEYLID_FF="\"$work/ff\"" \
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

# Every sleep above pulses once on wake. Let the slow ones finish.
sleep 1.5
rm -f "$work/pulse"
begin=$(date +%s%N)
run_idle lid
took=$((($(date +%s%N) - begin) / 1000000))
[ "$took" -lt 700 ] || fail "resume waited for the motor ($took ms)"
sleep 1.5
[ "$(cat "$work/pulse" 2>/dev/null)" = pulse ] || fail "wake did not pulse once"
rm -f "$work/pulse"
printf 'zlyme-shell 1\nhaptics=0\nend\n' > "$work/shell.conf"
run_idle lid
sleep 1.5
[ ! -e "$work/pulse" ] || fail "wake pulsed with haptic feedback off"

# An image with both frontends has both files. The one in use decides.
mkdir "$work/stub"
cat > "$work/stub/msettings.h" << 'EOF'
static inline void InitSettings(void) {}
static inline int GetJack(void) { return 0; }
static inline void SetJack(int on) { (void)on; }
static inline void PresentVolume(int pct) { (void)pct; }
static inline int ZLYME_adjustVolume(int step) { return step; }
static inline int ZLYME_adjustBrightness(int step) { return step; }
EOF
"$cc" -Wall -Wextra -Werror -Wno-unused-function -DZLYME_KEYLIDMON_IDLE_TEST -DZLYME_KEYLIDMON_LEGACY \
	-DZLYME_KEYLID_IDLE_REQ="\"$work/run/idle-suspend\"" \
	-DZLYME_KEYLID_SHELL_CONF="\"$work/shell.conf\"" \
	-DZLYME_KEYLID_NEXTUI_CONF="\"$work/minuisettings.txt\"" \
	-DZLYME_KEYLID_FF="\"$work/ff\"" \
	-I"$work/stub" -I"$src" -I"$ROOT/package/system/zlyme-input" \
	-o "$work/idle-legacy" "$src/zlyme-keylidmon.c" -lrt
printf 'color1=1\nhaptics=0\n' > "$work/minuisettings.txt"
printf 'zlyme-shell 1\nhaptics=1\nend\n' > "$work/shell.conf"
"$work/idle-legacy" lid nextui
sleep 1.5
[ ! -e "$work/pulse" ] || fail "wake ignored the NextUI haptics setting"
printf 'color1=1\nhaptics=1\n' > "$work/minuisettings.txt"
printf 'zlyme-shell 1\nhaptics=0\nend\n' > "$work/shell.conf"
"$work/idle-legacy" lid
sleep 1.5
[ ! -e "$work/pulse" ] || fail "wake in ZlymeUI followed the NextUI setting"
"$work/idle-legacy" lid nextui
sleep 1.5
[ "$(cat "$work/pulse" 2>/dev/null)" = pulse ] || fail "wake did not pulse with NextUI haptics on"

echo "idle suspend ok"
