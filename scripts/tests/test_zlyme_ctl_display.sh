#!/bin/sh
# Host checks for zlyme-ctl panel refresh and HDMI mode apply.
# Uses a scratch DRM class. Does not touch the host display.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
CTL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ctl"
work=$(mktemp -d)
trap 'chmod -R u+rwx "$work" 2>/dev/null || true; rm -rf "$work"' EXIT
fail() { echo "zlyme-ctl display: $*" >&2; exit 1; }

storage=$work/storage
cfg=$storage/.config
mkdir -p "$cfg/zlyme" "$work/drm/card0-DSI-1" "$work/drm/card0-HDMI-A-1"
printf '%s\n' 60 > "$cfg/zlyme/refresh"
printf '%s\n' 1920x1080 > "$cfg/zlyme/display_mode"
: > "$work/drm/card0-DSI-1/mode"
: > "$work/drm/card0-HDMI-A-1/mode"

ctl() {
	env ZLYME_CONF="$ROOT/board/my355/fsoverlay/etc/zlyme.conf" \
		ZLYME_STORAGE="$storage" \
		ZLYME_DRM_CLASS="$work/drm" \
		"$CTL" "$@"
}

ctl apply-refresh || fail "writable DSI mode was not applied"
grep -qx '640x480@60' "$work/drm/card0-DSI-1/mode" || fail "DSI refresh mode was not written"
ctl apply-hdmi-mode || fail "writable HDMI mode was not applied"
grep -qx 1920x1080 "$work/drm/card0-HDMI-A-1/mode" || fail "HDMI mode was not written"

chmod 0444 "$work/drm/card0-DSI-1/mode" "$work/drm/card0-HDMI-A-1/mode"
if ctl apply-refresh; then
	fail "unwritable DSI mode was reported as applied"
fi
if ctl apply-hdmi-mode; then
	fail "unwritable HDMI mode was reported as applied"
fi

chmod 0644 "$work/drm/card0-DSI-1/mode" "$work/drm/card0-HDMI-A-1/mode"
rm -rf "$work/drm/card0-DSI-1" "$work/drm/card0-HDMI-A-1"
if ctl apply-refresh; then
	fail "missing DSI connector was reported as applied"
fi
if ctl apply-hdmi-mode; then
	fail "missing HDMI connector was reported as applied"
fi

: > "$storage/.config/zlyme/display_mode"
ctl apply-hdmi-mode || fail "empty saved HDMI mode should stay a no-op"

echo "zlyme-ctl display ok"
