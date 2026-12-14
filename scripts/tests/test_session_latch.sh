#!/bin/sh
# An unresolved cleanup latch must stop the next graphical session.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
session=$ROOT/package/system/zlyme-session/zlyme-session
s28=$ROOT/board/my355/fsoverlay/etc/init.d/S28minui
fail() { echo "session-latch: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc -Wall -Wextra -Werror -o "$work/zlyme-session" \
	"$ROOT/package/system/zlyme-session/session-lock.c"
export ZLYME_SESSION_SCRIPT=$session
export ZLYME_SESSION_OWNER=$work/session-owner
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
	"$work/zlyme-session" &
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
	"$work/zlyme-session"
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
	"$work/zlyme-session"
if [ -s "$work/recheck" ]; then
	fail "the session continued after the latch appeared"
fi
if [ -e "$work/ran" ]; then
	fail "the rechecked latch started a frontend"
fi

: > "$work/not-a-directory"
rc=0
ZLYME_FRONTEND=$front \
	ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
	ZLYME_SESSION_LOCK=$work/not-a-directory/lock \
	ZLYME_SESSION_AFTER_LOCK=ran \
	ZLYME_SESSION_AFTER_LOCK_LOG=$work/nolock \
	"$work/zlyme-session" >"$work/nolock.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || fail "a lock setup failure started the session"
grep -q 'session lock failed' "$work/nolock.out" || fail "a lock setup failure looked like contention ($(cat "$work/nolock.out"))"
if grep -q 'already running' "$work/nolock.out"; then
	fail "a lock setup failure was reported as contention"
fi
if [ -s "$work/nolock" ]; then
	fail "a lock setup failure reached the session"
fi

# A child must not keep the lock after the session exits.
rm -f "$work/probe" "$work/latch"
ZLYME_FRONTEND=$front \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock4 \
ZLYME_SESSION_AFTER_LOCK=holder \
ZLYME_SESSION_FD_PROBE=$work/probe \
	"$work/zlyme-session"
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

# Killing the lock holder must stop the session script. The lock is
# then free for the next start.
cat > "$work/sleeper" << EOF
#!/bin/sh
printf '%s\n' "\$\$" > "$work/childpid"
sleep 30 &
printf '%s\n' "\$!" > "$work/grandpid"
sleep 30
EOF
chmod +x "$work/sleeper"
ZLYME_SESSION_SCRIPT=$work/sleeper \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock-death \
	"$work/zlyme-session" &
parent=$!
i=0
while [ "$i" -lt 50 ]; do
	if [ -s "$work/childpid" ] && [ -s "$work/grandpid" ]; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
child=$(cat "$work/childpid" 2>/dev/null || true)
grand=$(cat "$work/grandpid" 2>/dev/null || true)
[ -n "$child" ] || fail "the session script did not start"
[ -n "$grand" ] || fail "the session child did not start"
kill "$parent"
i=0
while [ "$i" -lt 50 ]; do
	if ! kill -0 "$child" 2>/dev/null; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
if kill -0 "$child" 2>/dev/null; then
	kill "$child" 2>/dev/null || true
	fail "the session script kept running after the lock holder died"
fi
if kill -0 "$grand" 2>/dev/null; then
	kill "$grand" 2>/dev/null || true
	fail "a session child kept running after the lock holder died"
fi
wait "$parent" 2>/dev/null || true
if ! flock -n "$work/lock-death" true; then
	fail "the lock stayed held after the holder died"
fi
[ -e "$work/session-owner" ] || fail "holder death cleared the session owner"
: > "$work/after-death"
cat > "$work/after" << EOF
#!/bin/sh
printf '%s\n' ran > "$work/after-death"
EOF
chmod +x "$work/after"
ZLYME_SESSION_SCRIPT=$work/after \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock-death \
	"$work/zlyme-session"
if [ -s "$work/after-death" ]; then
	fail "a new session started after the holder died"
fi
rm -f "$work/session-owner"

# A setsid process is outside the script group. An unreaped leader
# leaves the latch. The process itself is not killed as a side effect.
cat > "$work/sleeper-detach" << EOF
#!/bin/sh
# Publish the PID from inside the new session, not from the launching
# shell: setsid may not yet have run when the parent records \$!.
setsid sh -c 'printf "%s\n" "\$\$" > "\$1"; exec sleep 60' sh "$work/detached" >/dev/null 2>&1 &
printf '%s\n' "$work/leader" > "$work/leader-link"
sleep 60
EOF
chmod +x "$work/sleeper-detach"
printf '1 1 1 1\n' > "$work/leader"
cat > "$work/reap" << 'EOF'
#!/bin/sh
exit 125
EOF
chmod +x "$work/reap"
: > "$work/detach-ran"
ZLYME_SESSION_SCRIPT=$work/sleeper-detach \
ZLYME_PAK_CLEANUP_FAILED=$work/detach-latch \
ZLYME_SESSION_LOCK=$work/lock-detach \
ZLYME_PAK_LEADER=$work/leader-link \
ZLYME_PAK_SPAWN=$work/reap \
	"$work/zlyme-session" &
parent=$!
i=0
while [ "$i" -lt 50 ]; do
	if [ -s "$work/detached" ] && [ -s "$work/leader-link" ]; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
detached=$(cat "$work/detached" 2>/dev/null || true)
[ -n "$detached" ] || fail "the detached process did not start"
# The process must actually be outside the script group before we kill
# the holder. A launcher PID alone is not evidence of setsid completion.
[ "$(ps -o sid= -p "$detached" | tr -d '[:space:]')" = "$detached" ] \
	|| fail "the detached process did not establish its session"
kill "$parent"
i=0
while [ "$i" -lt 50 ]; do
	if [ -e "$work/detach-latch" ]; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
[ -e "$work/detach-latch" ] || fail "an unreaped pak did not latch cleanup"
if ! kill -0 "$detached" 2>/dev/null; then
	fail "cleanup killed a process outside the recorded session"
fi
: > "$work/second-ran"
cat > "$work/second" << EOF
#!/bin/sh
printf '%s\n' ran > "$work/second-ran"
EOF
chmod +x "$work/second"
ZLYME_SESSION_SCRIPT=$work/second \
ZLYME_PAK_CLEANUP_FAILED=$work/detach-latch \
ZLYME_SESSION_LOCK=$work/lock-detach \
	"$work/zlyme-session"
if [ -s "$work/second-ran" ]; then
	fail "a new session started while cleanup was unresolved"
fi
kill "$detached" 2>/dev/null || true
wait "$parent" 2>/dev/null || true

# A new boot. An orderly zero exit removes the owner. A non-zero exit,
# and a zero exit that leaves the cleanup latch, do not.
rm -f "$work/session-owner" "$work/orderly-ran"
cat > "$work/orderly" << EOF
#!/bin/sh
printf '%s\n' ran > "$work/orderly-ran"
exit 0
EOF
chmod +x "$work/orderly"
ZLYME_SESSION_SCRIPT=$work/orderly \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock-orderly \
	"$work/zlyme-session"
[ -s "$work/orderly-ran" ] || fail "an orderly session did not run"
[ ! -e "$work/session-owner" ] || fail "an orderly exit left the session owner"
: > "$work/orderly-ran"
ZLYME_SESSION_SCRIPT=$work/orderly \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock-orderly \
	"$work/zlyme-session"
[ -s "$work/orderly-ran" ] || fail "the next session did not start after an orderly exit"
[ ! -e "$work/session-owner" ] || fail "the second orderly exit left the session owner"

cat > "$work/fail-script" << EOF
#!/bin/sh
exit 1
EOF
chmod +x "$work/fail-script"
: > "$work/fail-ran"
rc=0
ZLYME_SESSION_SCRIPT=$work/fail-script \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock-orderly \
	"$work/zlyme-session" || rc=$?
[ "$rc" -ne 0 ] || fail "a failed session reported success"
[ -e "$work/session-owner" ] || fail "a failed session cleared the owner"
: > "$work/orderly-ran"
ZLYME_SESSION_SCRIPT=$work/orderly \
ZLYME_PAK_CLEANUP_FAILED=$work/absent-latch \
ZLYME_SESSION_LOCK=$work/lock-orderly \
	"$work/zlyme-session"
if [ -s "$work/orderly-ran" ]; then
	fail "a session started while the previous exit was not orderly"
fi

rm -f "$work/session-owner"
cat > "$work/latched" << EOF
#!/bin/sh
printf '%s\n' 125 > "$work/exit-latch"
exit 0
EOF
chmod +x "$work/latched"
rc=0
ZLYME_SESSION_SCRIPT=$work/latched \
ZLYME_PAK_CLEANUP_FAILED=$work/exit-latch \
ZLYME_SESSION_LOCK=$work/lock-orderly \
	"$work/zlyme-session" || rc=$?
[ "$rc" -ne 0 ] || fail "a zero exit with a cleanup latch reported success"
[ -e "$work/session-owner" ] || fail "a zero exit with a cleanup latch cleared the owner"

echo "session latch ok"
