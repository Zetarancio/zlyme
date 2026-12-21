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

# A failed apply is not success.
rm -f "$work/sys/pad/deadzone_left"
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" set-deadzone 12 14; then
	fail "set-deadzone succeeded after apply failed"
fi
grep -qx 'left=12' "$work/cal/deadzone.config" || fail "failed apply lost the saved deadzone write"

# Product stick read uses raw_axes, not only a fixture file.
sticks=$(ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/sys" "$CAL" sticks)
[ "$sticks" = "YL=10 XL=20 YR=30 XR=40" ] || fail "sticks did not read raw_axes"

# Missing pad fails closed.
if ZLYME_CAL_DIR="$work/cal" ZLYME_GAMEPAD_SYS="$work/missing" "$CAL" sticks >/dev/null 2>&1; then
	fail "sticks succeeded without a pad"
fi

echo "controller-settings ok"
