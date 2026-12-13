#!/bin/sh
# An unresolved cleanup latch must stop the next graphical session.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
session=$ROOT/package/system/zlyme-session/zlyme-session
s28=$ROOT/board/my355/fsoverlay/etc/init.d/S28minui
fail() { echo "session-latch: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bbflock"
cat > "$work/bbflock/flock" << 'EOF'
#!/bin/sh
# BusyBox flock accepts -s -x -u -n only. -E is util-linux.
for _a in "$@"; do
	case "$_a" in
		-E|--conflict-exit-code)
			echo "busybox flock: unsupported option" >&2
			exit 1
			;;
	esac
done
exec /usr/bin/flock "$@"
EOF
chmod 755 "$work/bbflock/flock"
export PATH="$work/bbflock:$PATH"
if [ -e /tmp/zlyme-ota ]; then
	fail "/tmp/zlyme-ota is present, so S28 would defer for a reason this test does not cover"
fi

front=$work/nextui.elf
cat > "$front" << EOF
#!/bin/sh
printf '%s\n' ran >> "$work/ran"
EOF
chmod +x "$front"
printf '125\n' > "$work/latch"
ln -s "$session" "$work/nextui-session"

permit_before=0
[ -e /tmp/nextui_exec ] && permit_before=1
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/latch \
ZLYME_SESSION_LOCK=$work/lock \
	sh "$session"
if [ -e "$work/ran" ]; then
	fail "the session started a frontend while cleanup was unresolved"
fi
if [ "$permit_before" = 0 ] && [ -e /tmp/nextui_exec ]; then
	fail "the session recreated the relaunch permit"
fi

rm -f "$work/ran"
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/latch \
ZLYME_SESSION_LOCK=$work/lock \
	sh "$work/nextui-session"
if [ -e "$work/ran" ]; then
	fail "the compatibility name bypassed the cleanup latch"
fi

# The first process holds the session lock and stops before card setup.
# The second must not pass the lock.
rm -f "$work/latch" "$work/ran" "$work/owners"
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock \
ZLYME_SESSION_AFTER_LOCK=holder \
ZLYME_SESSION_AFTER_LOCK_LOG=$work/owners \
ZLYME_SESSION_LOCK_HOLD=2 \
	sh "$session" &
holder=$!
i=0
while [ "$i" -lt 50 ]; do
	if [ -s "$work/owners" ]; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
grep -qx holder "$work/owners" || fail "the first session did not reach the lock"
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock \
ZLYME_SESSION_AFTER_LOCK=contender \
ZLYME_SESSION_AFTER_LOCK_LOG=$work/owners \
	sh "$session"
wait "$holder"
if grep -qx contender "$work/owners"; then
	fail "a second session passed the lock"
fi
if [ -e "$work/ran" ]; then
	fail "a second session started a frontend"
fi

fake=$work/fake-session
cat > "$fake" << EOF
#!/bin/sh
printf '%s\n' started >> "$work/s28-ran"
EOF
chmod +x "$fake"
printf '125\n' > "$work/latch"
ZLYME_PAK_CLEANUP_FAILED=$work/latch \
ZLYME_SESSION_BIN=$fake \
ZLYME_NEXTUI_SESSION_BIN=$work/missing-compat \
ZLYME_MINUI_SESSION_BIN=$work/missing-legacy \
	sh "$s28" start > "$work/s28.out"
if [ -e "$work/s28-ran" ]; then
	fail "S28 started a session while cleanup was unresolved"
fi
grep -q 'pak cleanup unresolved' "$work/s28.out" || fail "S28 did not report the latch"

# The latch appears after the first check and before the lock is held.
rm -f "$work/latch" "$work/recheck"
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/latch \
ZLYME_SESSION_LOCK=$work/lock2 \
ZLYME_SESSION_BEFORE_LOCK="printf '%s\n' 125 > '$work/latch'" \
ZLYME_SESSION_AFTER_LOCK=ran \
ZLYME_SESSION_AFTER_LOCK_LOG=$work/recheck \
	sh "$session"
if [ -s "$work/recheck" ]; then
	fail "the session continued after the latch appeared"
fi
if [ -e "$work/ran" ]; then
	fail "the rechecked latch started a frontend"
fi

nof=$work/nof
mkdir -p "$nof"
for _c in basename mkdir printf readlink stat; do
	ln -s "$(command -v "$_c")" "$nof/$_c"
done
rc=0
PATH=$nof \
	ZLYME_FRONTEND=$front \
	ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
	ZLYME_SESSION_LOCK=$work/lock3 \
	ZLYME_SESSION_AFTER_LOCK=ran \
	ZLYME_SESSION_AFTER_LOCK_LOG=$work/nolock \
	/bin/sh "$session" >"$work/nolock.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || fail "a missing flock command started the session"
grep -q 'session lock is unavailable' "$work/nolock.out" || fail "a missing flock command was a different failure ($(cat "$work/nolock.out"))"
if [ -s "$work/nolock" ]; then
	fail "a missing flock command reached the locked section"
fi

# A child must not keep the lock after the session exits.
rm -f "$work/probe" "$work/latch"
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock4 \
ZLYME_SESSION_AFTER_LOCK=holder \
ZLYME_SESSION_FD_PROBE=$work/probe \
	sh "$session"
i=0
while [ "$i" -lt 50 ]; do
	if [ -s "$work/probe" ]; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
if grep -F "$work/lock4" "$work/probe"; then
	fail "a session child inherited the lock"
fi
if ! flock -n "$work/lock4" true; then
	fail "a session child kept the lock after the session exited"
fi

echo "session latch ok"
