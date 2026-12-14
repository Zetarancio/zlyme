#!/bin/sh
# The brightness command uses the panel steps and does not open NextUI settings.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
bin=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-brightness
fail() { echo "brightness: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' 16 > "$work/brightness"
[ "$(ZLYME_BACKLIGHT=$work/brightness "$bin" get)" = 1 ] || fail "16 was not step 1"
ZLYME_BACKLIGHT=$work/brightness "$bin" set 4
[ "$(cat "$work/brightness")" = 64 ] || fail "step 4 did not write 64"
if ZLYME_BACKLIGHT=$work/brightness "$bin" set 11; then
	fail "step 11 was accepted"
fi
[ "$(cat "$work/brightness")" = 64 ] || fail "a rejected step changed the panel"
mkdir -p "$work/drm/card0-HDMI-A-1"
printf '%s\n' connected > "$work/drm/card0-HDMI-A-1/status"
ZLYME_BACKLIGHT=$work/brightness ZLYME_HDMI_SYSFS=$work/drm "$bin" set 0
[ "$(cat "$work/brightness")" = 64 ] || fail "HDMI wrote the panel"
if ZLYME_BACKLIGHT=$work/brightness ZLYME_HDMI_SYSFS=$work/drm "$bin" set 11; then
	fail "HDMI accepted an invalid step"
fi
if grep -q msettings "$bin"; then
	fail "the brightness command knows the NextUI settings file"
fi
echo "brightness ok"
