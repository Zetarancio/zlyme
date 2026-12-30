#!/bin/sh
# Software readiness is a checked text record. It is not a physical scanout.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
conf=$ROOT/board/my355/fsoverlay/etc/zlyme.conf
session=$ROOT/package/system/zlyme-session/zlyme-session
fail() { echo "frontend-ready: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
front=$work/zlyme-ui
printf '%s\n' '#!/bin/sh' 'exit 0' > "$front"
chmod +x "$front"

run_wait() {
	# shellcheck disable=SC1090
	sh -c '. "$1"; wait_boot_list' _ "$conf"
}

if ! ZLYME_FRONTEND=/no/such/frontend \
	ZLYME_FRONTEND_READY=$work/ready \
	run_wait; then
	fail "a missing frontend was treated as a timeout"
fi
if [ -e "$work/ready" ]; then
	fail "a missing frontend published readiness"
fi

printf '%s\n' "frontend=$front" 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ! ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a matching readiness record was not accepted"
fi

printf '%s\n' 'frontend=/bin/sh' 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a readiness record for another program was accepted"
fi

: > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "an empty readiness record was accepted"
fi

printf '%s\n' "frontend=$front" 'signal=software-ready' 'not-physical-scanout' 'extra' > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a readiness record with an extra line was accepted"
fi

printf '%s\n' "frontend=\$(touch $work/pwned)" 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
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
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a symlink was accepted as the readiness record"
fi

rm -f "$work/ready"
if ZLYME_FRONTEND=$front \
	ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	run_wait; then
	fail "a timeout was reported as readiness"
fi
if [ -e "$work/ready" ]; then
	fail "a timeout published readiness"
fi

grep -q 'pak_cleanup_failed' "$session" || fail "status 125 handling left the session"
echo "frontend ready ok"
