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

# One iteration of the rc.late snapshot branch, with the sleep removed.
# The missing-helper case does not source zlyme.conf.
late=$ROOT/board/my355/fsoverlay/etc/init.d/rc.late
branch=$work/branch.sh
awk '
	/cp \/tmp\/boot-timing/ { grab = 1 }
	grab { print }
	grab && /n=/ { exit }
' "$late" | sed \
	-e 's|/tmp/boot-timing|"$timing_src"|' \
	-e 's|/storage/.config/zlyme/boot-timing|"$timing_dest"|' \
	-e 's|/tmp/nextui.txt|"$transcript"|g' \
	-e 's|/storage/.config/nextui/my355/logs/nextui.txt|"$card_log"|' \
	-e '/^[[:space:]]*n=/d' > "$branch"
run_branch() {
	# A subshell so a sourced helper does not leak into the missing-helper case.
	# shellcheck disable=SC1090
	(
		timing_src=$1 timing_dest=$2 transcript=$3 card_log=$4 helper=$5
		if [ "$helper" = yes ]; then
			. "$conf"
		fi
		. "$branch"
	)
}
mkdir -p "$work/run-native" "$work/run-next" "$work/run-missing"
printf '%s\n' 'SENTINEL-nextui-log' > "$work/run-native/nextui.txt"
printf '%s\n' 'SENTINEL-nextui-log' > "$work/run-next/nextui.txt"
printf '%s\n' 'SENTINEL-nextui-log' > "$work/run-missing/nextui.txt"
printf '%s\n' 'native-shell-output' > "$work/run-native/transcript"
printf '%s\n' 'nextui-shell-output' > "$work/run-next/transcript"
printf '%s\n' 'unknown-transcript' > "$work/run-missing/transcript"
printf '%s\n' 'boot-before' > "$work/run-native/boot-before" \
	"$work/run-next/boot-before" "$work/run-missing/boot-before"
printf '%s\n' '1.0 boot' > "$work/boot-now"
ZLYME_FRONTEND_MARKER=$work/marker \
	run_branch "$work/boot-now" "$work/run-native/boot-timing" \
	"$work/run-native/transcript" "$work/run-native/nextui.txt" yes
grep -qx 'SENTINEL-nextui-log' "$work/run-native/nextui.txt" \
	|| fail "the rc.late branch replaced the NextUI log for the native shell"
grep -qx '1.0 boot' "$work/run-native/boot-timing" \
	|| fail "the rc.late branch skipped boot-timing for the native shell"
ZLYME_FRONTEND=/usr/bin/nextui.elf \
	run_branch "$work/boot-now" "$work/run-next/boot-timing" \
	"$work/run-next/transcript" "$work/run-next/nextui.txt" yes
grep -qx 'nextui-shell-output' "$work/run-next/nextui.txt" \
	|| fail "the rc.late branch did not snapshot the NextUI log"
grep -qx '1.0 boot' "$work/run-next/boot-timing" \
	|| fail "the rc.late branch skipped boot-timing for NextUI"
run_branch "$work/boot-now" "$work/run-missing/boot-timing" \
	"$work/run-missing/transcript" "$work/run-missing/nextui.txt" no
grep -qx 'SENTINEL-nextui-log' "$work/run-missing/nextui.txt" \
	|| fail "a missing helper replaced the NextUI log"
grep -qx '1.0 boot' "$work/run-missing/boot-timing" \
	|| fail "a missing helper skipped boot-timing"

echo "native log ok"
