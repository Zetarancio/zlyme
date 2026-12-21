#!/bin/sh
# Discriminating host checks for Controllers deadzone, rumble and sticks.
# Uses temporary sysfs and config directories. Does not open a real pad.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
CAL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-gamepad-cal"
fail() { echo "controller-settings: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/cal" "$work/sys/pad"
printf '0\n' >"$work/sys/pad/deadzone_left"
printf '0\n' >"$work/sys/pad/deadzone_right"
printf 'x\n' >"$work/sys/pad/calibration_left"
printf 'x\n' >"$work/sys/pad/calibration_right"
printf 'YL=10 XL=20 YR=30 XR=40\n' >"$work/sys/pad/raw_axes"
printf 'left=7\nright=9\n' >"$work/cal/deadzone.config"

# Saved deadzone is reported, not replaced by a hard-coded 10/10.
got=$(ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" deadzone)
[ "$got" = "7 9" ] || fail "deadzone reader did not keep the saved values"

# A missing file uses the product default of 0 0.
rm -f "$work/cal/deadzone.config"
got=$(ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" deadzone)
[ "$got" = "0 0" ] || fail "missing deadzone file did not report 0 0"

# Malformed, duplicate and out-of-range files fail closed.
printf 'left=7\nright=9\nleft=1\n' >"$work/cal/deadzone.config"
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" deadzone >/dev/null 2>&1; then
	fail "duplicate deadzone keys were accepted"
fi
printf 'left=abc\nright=9\n' >"$work/cal/deadzone.config"
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" deadzone >/dev/null 2>&1; then
	fail "malformed deadzone field was accepted"
fi
printf 'left=31\nright=9\n' >"$work/cal/deadzone.config"
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" deadzone >/dev/null 2>&1; then
	fail "out-of-range deadzone was accepted"
fi
printf 'left=7\nright=9\n' >"$work/cal/deadzone.config"

# A failed apply is not success. Removing the sysfs file is not enough:
# a writable fixture directory recreates it. Make the pad directory
# refuse the write.
rm -f "$work/sys/pad/deadzone_left"
chmod 0555 "$work/sys/pad"
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" set-deadzone 12 14; then
	chmod 0755 "$work/sys/pad"
	fail "set-deadzone succeeded after apply failed"
fi
chmod 0755 "$work/sys/pad"
grep -qx 'left=12' "$work/cal/deadzone.config" || fail "failed apply lost the saved deadzone write"
printf '0\n' >"$work/sys/pad/deadzone_left"

# Product stick read uses raw_axes, not only a fixture file.
sticks=$(ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" sticks)
[ "$sticks" = "YL=10 XL=20 YR=30 XR=40" ] || fail "sticks did not read raw_axes"

# Missing pad fails closed.
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/missing" "$CAL" sticks >/dev/null 2>&1; then
	fail "sticks succeeded without a pad"
fi

cc=${CC:-gcc}
ff=$work/zlyme-gamepad-ff
"$cc" -Wall -Wextra -I"$ROOT/package/system/zlyme-input" \
	-o "$ff" "$ROOT/package/system/zlyme-input/zlyme-gamepad-ff.c" \
	"$ROOT/package/system/zlyme-input/ff_gain.c"

# Missing rumble.config reports the product default. A malformed file fails closed.
got=$(ZLYME_RUMBLE_FILE="$work/rumble.config" "$ff" show)
[ "$got" = "gain=40" ] || fail "missing rumble.config did not report the default"
printf 'gain=25\n' >"$work/rumble.config"
got=$(ZLYME_RUMBLE_FILE="$work/rumble.config" "$ff" show)
[ "$got" = "gain=25" ] || fail "saved rumble gain was not reported"
printf 'gain=abc\n' >"$work/rumble.config"
if ZLYME_RUMBLE_FILE="$work/rumble.config" "$ff" show >/dev/null 2>&1; then
	fail "malformed rumble.config was accepted"
fi
printf 'gain=10\ngain=20\n' >"$work/rumble.config"
if ZLYME_RUMBLE_FILE="$work/rumble.config" "$ff" show >/dev/null 2>&1; then
	fail "duplicate rumble keys were accepted"
fi

# save writes the preference even when the pad is absent, and does not
# report a hardware apply.
printf 'gain=25\n' >"$work/rumble.config"
set +e
ZLYME_RUMBLE_FILE="$work/rumble.config" "$ff" save 50 >/dev/null 2>"$work/rumble.err"
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "save without a pad did not distinguish a saved preference"
grep -qx 'gain=50' "$work/rumble.config" || fail "save without a pad did not keep the preference"
grep -q 'rumble saved' "$work/rumble.err" || fail "save without a pad did not say the preference was saved"

# save creates missing parent directories on a fresh card.
fresh_rumble="$work/fresh/nested/rumble.config"
set +e
ZLYME_RUMBLE_FILE="$fresh_rumble" "$ff" save 60 >/dev/null 2>"$work/fresh.err"
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "save into a fresh parent directory returned $rc"
grep -qx 'gain=60' "$fresh_rumble" || fail "save into a fresh parent directory did not write gain=60"

echo "controller-settings ok"
