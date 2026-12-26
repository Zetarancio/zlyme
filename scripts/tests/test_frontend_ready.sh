#!/bin/sh
# Software readiness is a checked text record. It is not a physical scanout.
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
other=$work/minui.elf
cp "$front" "$other"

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

printf '%s\n' "frontend=$front" 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ! ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a matching readiness record was not accepted"
fi

printf '%s\n' 'frontend=/bin/sh' 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a readiness record for another program was accepted"
fi

: > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "an empty readiness record was accepted"
fi

printf '%s\n' "frontend=$front" 'signal=software-ready' 'not-physical-scanout' 'extra' > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a readiness record with an extra line was accepted"
fi

printf '%s\n' "frontend=\$(touch $work/pwned)" 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "readiness text was executed or accepted"
fi
if [ -e "$work/pwned" ]; then
	fail "readiness text was executed"
fi

printf '%s\n' "frontend=$front" 'signal=software-ready' 'not-physical-scanout' > "$work/real-ready"
ln -s real-ready "$work/ready-link"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready-link \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a symlink was accepted as the readiness record"
fi

rm -f "$work/ready"
printf '%s\n' '12.0 nextui-first-flip' > "$work/timing"
if ! ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	run_wait; then
	fail "the NextUI first-flip mark was not accepted"
fi
grep -qx 'signal=software-ready' "$work/ready" || fail "readiness file has no software signal"
grep -qx 'not-physical-scanout' "$work/ready" || fail "readiness file claims physical scanout"
grep -qx "frontend=$front" "$work/ready" || fail "readiness file names another frontend"
if find "$work" -name 'frontend-ready.*' | grep -q .; then
	fail "a readiness temp file was left behind"
fi

rm -f "$work/ready"
if ZLYME_FRONTEND=$other \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "the NextUI marker was accepted for another frontend"
fi
if [ -e "$work/ready" ]; then
	fail "the NextUI marker published readiness for another frontend"
fi

rm -f "$work/ready" "$work/timing"
: > "$work/not-a-directory"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/not-a-directory/ready \
	ZLYME_BOOT_TIMING=$work/timing \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a failed publication was reported as readiness"
fi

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
missing_rc=0
ZLYME_FRONTEND=$work/absent/nextui.elf sh "$session" >"$work/missing.out" 2>"$work/missing.err" || missing_rc=$?
[ "$missing_rc" -eq 0 ] || fail "a missing selected frontend left a non-zero status ($missing_rc)"
grep -q 'selected frontend is missing' "$work/missing.err" || fail "a missing frontend was not named"

grep -q 'pak_cleanup_failed' "$session" || fail "status 125 handling left the session"
echo "frontend ready ok"
