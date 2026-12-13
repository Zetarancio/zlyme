#!/bin/sh
# An unresolved cleanup latch must stop the next graphical session.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
session=$ROOT/package/system/zlyme-session/zlyme-session
s28=$ROOT/board/my355/fsoverlay/etc/init.d/S28minui
fail() { echo "session-latch: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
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

echo "session latch ok"
