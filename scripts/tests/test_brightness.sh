#!/bin/sh
# Saved brightness is the preference. The panel is the effective value.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
bin=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-brightness
fail() { echo "brightness: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' 16 > "$work/panel"
export ZLYME_BACKLIGHT=$work/panel
export ZLYME_BRIGHTNESS_FILE=$work/saved
export ZLYME_BRIGHTNESS_BLANK=$work/blank
[ "$( "$bin" get )" = 5 ] || fail "a missing preference was not the product default"
[ ! -e "$work/saved" ] || fail "get created a preference"
"$bin" blank
[ "$(cat "$work/panel")" = 0 ] || fail "blanking left the panel on"
"$bin" unblank
[ "$(cat "$work/panel")" = 96 ] || fail "unblank did not restore the product default"
[ ! -e "$work/saved" ] || fail "unblank created a preference"
"$bin" set 4
[ "$(cat "$work/panel")" = 64 ] || fail "step 4 did not write 64"
[ "$(cat "$work/saved")" = 4 ] || fail "step 4 was not saved"
out=$("$bin" adjust +1)
[ "$out" = 5 ] || fail "adjust +1 returned $out"
[ "$(cat "$work/saved")" = 5 ] || fail "adjust +1 did not save 5"
[ "$(cat "$work/panel")" = 96 ] || fail "adjust +1 did not write 96"
out=$("$bin" adjust +9)
[ "$out" = 10 ] || fail "adjust did not clamp at 10"
if "$bin" adjust '+1+1'; then
	fail "a malformed brightness step was accepted"
fi
[ "$(cat "$work/saved")" = 10 ] || fail "a rejected adjust changed the preference"
"$bin" set 4
printf '%s\n' 8 > "$work/panel"
[ "$( "$bin" get )" = 4 ] || fail "get followed the panel instead of the saved step"
if "$bin" set 11; then
	fail "step 11 was accepted"
fi
[ "$(cat "$work/saved")" = 4 ] || fail "a rejected step changed the preference"
[ "$(cat "$work/panel")" = 8 ] || fail "a rejected step changed the panel"
mkdir -p "$work/drm/card0-HDMI-A-1"
printf '%s\n' connected > "$work/drm/card0-HDMI-A-1/status"
ZLYME_HDMI_SYSFS=$work/drm "$bin" set 0
[ "$(cat "$work/panel")" = 8 ] || fail "HDMI wrote the panel"
[ "$(cat "$work/saved")" = 0 ] || fail "HDMI did not save the step"
if ZLYME_HDMI_SYSFS=$work/drm "$bin" set 11; then
	fail "HDMI accepted an invalid step"
fi
printf '%s\n' disconnected > "$work/drm/card0-HDMI-A-1/status"
"$bin" set 4
"$bin" blank
[ "$(cat "$work/saved")" = 4 ] || fail "blanking changed the saved step"
[ "$(cat "$work/panel")" = 0 ] || fail "blanking left the panel on"
"$bin" unblank
[ "$(cat "$work/panel")" = 64 ] || fail "unblank did not restore the saved step"
out=$("$bin" adjust +08)
[ "$out" = 10 ] || fail "adjust +08 returned $out"
if grep -q msettings "$bin"; then
	fail "the brightness command knows the NextUI settings file"
fi
dir=$(dirname "$work/saved")
exec 8>>"$dir/brightness.flock"
flock 8
"$bin" set 7 >/dev/null &
blocked=$!
sleep 0.3
if ! kill -0 "$blocked" 2>/dev/null; then
	flock -u 8
	exec 8>&-
	fail "set did not wait for the brightness lock"
fi
flock -u 8
exec 8>&-
wait "$blocked"
[ "$(cat "$work/saved")" = 7 ] || fail "the waiting set did not save 7"
echo "brightness ok"
