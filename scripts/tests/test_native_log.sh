#!/bin/sh
# Native startup must not overwrite the NextUI session log.
# Scratch paths only.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-log: $*" >&2; exit 1; }
conf=$ROOT/board/my355/fsoverlay/etc/zlyme.conf
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

printf '%s\n' 'name=zlyme-ui' > "$work/marker"
mkdir -p "$work/native/logs" "$work/product/logs" "$work/timing"
printf '%s\n' 'SENTINEL-nextui-log' > "$work/native/logs/nextui.txt"
printf '%s\n' 'SENTINEL-nextui-log' > "$work/product/logs/nextui.txt"
printf '%s\n' 'native-shell-output' > "$work/tmp-native.txt"
printf '%s\n' 'nextui-shell-output' > "$work/tmp-product.txt"
printf '%s\n' '1.0 boot' > "$work/timing/boot-timing"
cp "$work/timing/boot-timing" "$work/timing/saved-boot"

# shellcheck disable=SC1090
ZLYME_FRONTEND_MARKER=$work/marker \
	sh -c '. "$1"; snapshot_nextui_log "$2" "$3"' _ "$conf" \
	"$work/tmp-native.txt" "$work/native/logs/nextui.txt"
grep -qx 'SENTINEL-nextui-log' "$work/native/logs/nextui.txt" \
	|| fail "native startup replaced the NextUI log"
cmp -s "$work/timing/boot-timing" "$work/timing/saved-boot" \
	|| fail "the log helper changed boot-timing"

# shellcheck disable=SC1090
ZLYME_FRONTEND=/usr/bin/nextui.elf ZLYME_FRONTEND_MARKER=$work/marker \
	sh -c '. "$1"; snapshot_nextui_log "$2" "$3"' _ "$conf" \
	"$work/tmp-product.txt" "$work/product/logs/nextui.txt"
grep -qx 'nextui-shell-output' "$work/product/logs/nextui.txt" \
	|| fail "NextUI startup did not snapshot its log"
printf '%s\n' '1.0 boot' > "$work/timing/boot-src"
cp "$work/timing/boot-src" "$work/timing/boot-out"
cmp -s "$work/timing/boot-src" "$work/timing/boot-out" \
	|| fail "boot-timing copy is not a plain file copy"

# A symlink source is not followed into the NextUI log.
ln -s "$work/tmp-product.txt" "$work/tmp-link"
printf '%s\n' 'SENTINEL-nextui-log' > "$work/product/logs/nextui.txt"
# shellcheck disable=SC1090
ZLYME_FRONTEND=/usr/bin/nextui.elf \
	sh -c '. "$1"; snapshot_nextui_log "$2" "$3"' _ "$conf" \
	"$work/tmp-link" "$work/product/logs/nextui.txt"
grep -qx 'SENTINEL-nextui-log' "$work/product/logs/nextui.txt" \
	|| fail "a symlink transcript replaced the NextUI log"

grep -q 'type snapshot_nextui_log' "$ROOT/board/my355/fsoverlay/etc/init.d/rc.late" \
	|| fail "rc.late does not call the frontend-aware log helper"
if grep -q 'cp /tmp/nextui.txt' "$ROOT/board/my355/fsoverlay/etc/init.d/rc.late"; then
	fail "a missing selector still copies an unknown transcript into the NextUI log"
fi

echo "native log ok"
