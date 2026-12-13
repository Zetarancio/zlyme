#!/bin/sh
# Software readiness is a file. It is not a physical scanout.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
conf=$ROOT/board/my355/fsoverlay/etc/zlyme.conf
session=$ROOT/package/system/zlyme-session/zlyme-session
fail() { echo "frontend-ready: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
front=$work/nextui.elf
printf '%s\n' '#!/bin/sh' 'exit 0' > "$front"
chmod +x "$front"

run_wait() {
	# shellcheck disable=SC1090
	sh -c '. "$1"; wait_boot_list' _ "$conf"
}

if ! ZLYME_FRONTEND=/no/such/frontend \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	run_wait; then
	fail "a missing frontend was treated as a timeout"
fi
if [ -e "$work/ready" ]; then
	fail "a missing frontend published readiness"
fi

printf '%s\n' 'frontend=/bin/sh' 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ! ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "an existing readiness file was not accepted"
fi

rm -f "$work/ready"
printf '%s\n' '12.0 nextui-first-flip' > "$work/timing"
if ! ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	run_wait; then
	fail "the NextUI first-flip mark was not accepted"
fi
grep -q 'signal=software-ready' "$work/ready" || fail "readiness file has no software signal"
grep -q 'not-physical-scanout' "$work/ready" || fail "readiness file claims physical scanout"

rm -f "$work/ready" "$work/timing"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a timeout was reported as readiness"
fi
if [ -e "$work/ready" ]; then
	fail "a timeout published readiness"
fi

if ZLYME_FRONTEND=$work/zlyme-ui sh "$session"; then
	fail "a non-product frontend was accepted"
fi
: > "$work/zlyme-ui"
chmod +x "$work/zlyme-ui"
if ZLYME_FRONTEND=$work/zlyme-ui sh "$session"; then
	fail "the tracer was accepted as the session frontend"
fi
if ZLYME_FRONTEND=$work/absent/nextui.elf sh "$session"; then
	:
else
	fail "a missing product frontend was a hard failure"
fi

grep -q 'pak_cleanup_failed' "$session" || fail "status 125 handling left the session"
echo "frontend ready ok"
