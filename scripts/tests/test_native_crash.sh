#!/bin/sh
# Native crash recovery stays inside one session and stops after one retry.
# Scratch paths only. The session copy is rewritten so the host test does
# not touch /storage, /mnt, or the device relaunch files.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-crash: $*" >&2; exit 1; }
src=$ROOT/package/system/zlyme-session/zlyme-session
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
command -v timeout >/dev/null 2>&1 || fail "timeout is required"

card=$work/card
mkdir -p "$card/Emus/my355" "$card/.config/zlyme/bin" "$work/bin" "$work/pak"
session=$work/zlyme-session
# Keep the production control flow. Only the host paths change.
sed \
	-e "s|/tmp/nextui_exec|$work/nextui_exec|g" \
	-e "s|/tmp/nextui.txt|$work/nextui.txt|g" \
	-e "s|/tmp/nextui-session.txt|$work/session-log|g" \
	-e "s|/tmp/next|$work/next|g" \
	-e "s|/tmp/poweroff|$work/poweroff|g" \
	-e "s|/tmp/reboot|$work/reboot|g" \
	-e "s|/tmp/boot-timing|$work/timing|g" \
	-e "s|/tmp/last.txt|$work/last.txt|g" \
	-e "s|/run/zlyme|$work/run|g" \
	-e "s|/roms|$work/roms|g" \
	-e "s|/boot|$work/boot|g" \
	-e "s|/tmp/zlyme-splash.pid|$work/zlyme-splash.pid|g" \
	-e "s|/tmp/zlyme-splash.progress|$work/zlyme-splash.progress|g" \
	-e "s|/storage|$card|g" \
	-e "s|/mnt/SDCARD|$work/SDCARD|g" \
	-e "s|/mnt|$work/mnt|g" \
	-e "s|ZLYME_PAK_LAUNCH_SH:-}|ZLYME_PAK_LAUNCH_SH:-$ROOT/package/system/zlyme-session/pak-launch.sh}|g" \
	-e "s|/usr/share/zlyme/pak-launch.sh|$ROOT/package/system/zlyme-session/pak-launch.sh|g" \
	-e "s|/usr/share/nextui/bin/pak-launch.sh|$ROOT/package/system/zlyme-session/pak-launch.sh|g" \
	-e "s|/usr/share/zlyme/native-launch.sh|$ROOT/package/system/zlyme-session/native-launch.sh|g" \
	-e "s|$ROOT/package/system/zlyme-session/pak-launch.sh|$work/pak-launch.sh|g" \
	"$src" > "$session"
# The host cannot create /run/zlyme or the device spawn helper. The stub
# keeps the real launch-record reader and runs the authorized script.
cat > "$work/pak-launch.sh" << EOF
. "$ROOT/package/system/zlyme-session/pak-launch.sh"
launch_with_reload() {
	"\$1" "\$2"
	st=\$?
}
pak_cleanup_failed() { return 1; }
pak_exit_ok() { return 0; }
EOF
chmod +x "$session"
cp "$ROOT/package/system/zlyme-session/stock-paks.sh" "$work/stock-paks.sh"

# A failed copy must not reboot the host.
cat > "$card/.config/zlyme/bin/reboot" << 'EOF'
#!/bin/sh
echo "native-crash: reboot stub refused" >&2
exit 1
EOF
cat > "$card/.config/zlyme/bin/poweroff" << 'EOF'
#!/bin/sh
echo "native-crash: poweroff stub refused" >&2
exit 1
EOF
chmod 0755 "$card/.config/zlyme/bin/reboot" "$card/.config/zlyme/bin/poweroff"
cat > "$card/.config/zlyme/bin/killall" << 'EOF'
#!/bin/sh
exit 0
EOF
chmod 0755 "$card/.config/zlyme/bin/killall"

front=$work/zlyme-ui
runs=$work/runs

write_front() {
	cat > "$front" << EOF
#!/bin/sh
n=0
[ -f "$runs" ] && n=\$(cat "$runs")
n=\$((n + 1))
printf '%s\n' "\$n" > "$runs"
printf '%s\n' "\$n" >> "$work/run-log"
if [ "\$n" -gt 4 ]; then
	echo "native-crash: frontend invocation limit" >&2
	exit 99
fi
$1
EOF
	chmod +x "$front"
}

run_session() {
	rm -f "$runs" "$work/run-log" "$work/next" "$work/next.meta" "$work/nextui_exec"
	: > "$work/session-log"
	ZLYME_UI_SESSION=1 \
	ZLYME_FRONTEND=$front \
	ZLYME_CARD_ROOT=$card \
	ZLYME_STOCK_SEED=$work/seed \
	ZLYME_UI_LAUNCH_TOKEN_FILE=$work/token \
	ZLYME_PAK_CLEANUP_FAILED=$work/latch \
	ZLYME_SESSION_LOG_UNUSED=1 \
		timeout 20 sh "$session" >"$work/out" 2>"$work/err"
}

launch_count() {
	if [ -f "$work/run-log" ]; then
		wc -l < "$work/run-log" | tr -d ' '
	else
		echo 0
	fi
}

# First crash, then a successful retry that exits 0.
write_front 'if [ "$n" -eq 1 ]; then exit 9; fi
exit 0'
run_session || fail "one crash and a clean retry did not end the session"
[ "$(launch_count)" = 2 ] || fail "the first crash did not retry once ($(launch_count))"
grep -q 'restarting once' "$work/err" || fail "the first crash was not diagnosed"

# Two crashes. No third launch.
write_front 'exit 9'
rc=0
run_session || rc=$?
[ "$rc" -eq 0 ] || fail "a second crash left a nonzero session status ($rc)"
[ "$(launch_count)" = 2 ] || fail "two crashes launched the shell $(launch_count) times"
grep -q 'automatic restart stopped' "$work/err" || fail "the second crash was not diagnosed"
[ ! -e "$work/latch" ] || fail "a frontend crash created the pak-cleanup latch"

# Zero exit without a launch does not retry.
write_front 'exit 0'
run_session || fail "a zero exit did not end the session"
[ "$(launch_count)" = 1 ] || fail "a zero exit restarted the shell"

# Shutdown removes the permit. The stub watches that scratch permit and
# exits itself. This test does not signal a process.
write_front 'while [ -f "'"$work"'/nextui_exec" ]; do sleep 0.05; done
exit 9'
rm -f "$runs" "$work/run-log" "$work/nextui_exec"
: > "$work/session-log"
ZLYME_UI_SESSION=1 ZLYME_FRONTEND=$front ZLYME_CARD_ROOT=$card \
	ZLYME_STOCK_SEED=$work/seed ZLYME_UI_LAUNCH_TOKEN_FILE=$work/token \
	ZLYME_PAK_CLEANUP_FAILED=$work/latch \
	timeout 20 sh "$session" >"$work/out" 2>"$work/err" &
session_pid=$!
n=0
while [ "$n" -lt 50 ]; do
	[ -f "$work/run-log" ] && break
	n=$((n + 1))
	sleep 0.05
done
[ -f "$work/run-log" ] || fail "the shutdown case did not start the shell"
rm -f "$work/nextui_exec"
wait "$session_pid" || fail "shutdown exit did not end the session cleanly"
[ "$(launch_count)" = 1 ] || fail "shutdown restarted the shell"

# Nonzero exit plus a malformed record uses the same one-retry limit.
write_front 'printf "not-a-launch\n" > "'"$work"'/next"
exit 9'
rc=0
run_session || rc=$?
[ "$rc" -eq 0 ] || fail "repeated malformed launches left status $rc"
[ "$(launch_count)" = 2 ] || fail "malformed launches started the shell $(launch_count) times"
grep -q 'automatic restart stopped' "$work/err" || fail "the second malformed launch was not diagnosed"
[ ! -e "$work/pak-log" ] || fail "a malformed record started a pak"

# Nonzero exit plus unauthorized metadata uses the same limit.
write_front 'token=${ZLYME_UI_LAUNCH_TOKEN:?}
printf "ZLYME1\n2\n%s\n%s\n" "'"$work"'/GB.pak/launch.sh" "'"$card"'/Roms/GB/game.gb" > "'"$work"'/next"
printf "token=wrong\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\n" \
	"'"$work"'/GB.pak/launch.sh" "'"$card"'/Roms/GB/game.gb" "'"$card"'" > "'"$work"'/next.meta"
exit 9'
rc=0
run_session || rc=$?
[ "$rc" -eq 0 ] || fail "repeated unauthorized launches left status $rc"
[ "$(launch_count)" = 2 ] || fail "unauthorized launches started the shell $(launch_count) times"
grep -q 'automatic restart stopped' "$work/err" || fail "the second unauthorized launch was not diagnosed"
[ ! -e "$work/pak-log" ] || fail "an unauthorized record started a pak"

# One zero-exit malformed record may restart the shell. A second stops it.
write_front 'printf "not-a-launch\n" > "'"$work"'/next"
exit 0'
rc=0
run_session || rc=$?
[ "$rc" -eq 0 ] || fail "repeated zero-exit malformed launches left status $rc"
[ "$(launch_count)" = 2 ] || fail "zero-exit malformed launches started the shell $(launch_count) times"
grep -q 'native launch rejected again' "$work/err" || fail "the second zero-exit rejection was not diagnosed"
[ ! -e "$work/pak-log" ] || fail "a zero-exit malformed record started a pak"

# One zero-exit unauthorized record may restart the shell. A second stops it.
write_front 'token=${ZLYME_UI_LAUNCH_TOKEN:?}
printf "ZLYME1\n2\n%s\n%s\n" "'"$work"'/GB.pak/launch.sh" "'"$card"'/Roms/GB/game.gb" > "'"$work"'/next"
printf "token=wrong\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\n" \
	"'"$work"'/GB.pak/launch.sh" "'"$card"'/Roms/GB/game.gb" "'"$card"'" > "'"$work"'/next.meta"
exit 0'
rc=0
run_session || rc=$?
[ "$rc" -eq 0 ] || fail "repeated zero-exit unauthorized launches left status $rc"
[ "$(launch_count)" = 2 ] || fail "zero-exit unauthorized launches started the shell $(launch_count) times"
grep -q 'native launch rejected again' "$work/err" || fail "the second zero-exit unauthorized launch was not diagnosed"
[ ! -e "$work/pak-log" ] || fail "a zero-exit unauthorized record started a pak"

# A rejected record, then a clean retry.
write_front 'if [ "$n" -eq 1 ]; then
	printf "not-a-launch\n" > "'"$work"'/next"
	exit 9
fi
exit 0'
run_session || fail "a rejected record and a clean retry did not end the session"
[ "$(launch_count)" = 2 ] || fail "the rejected record did not retry once ($(launch_count))"
grep -q 'restarting once' "$work/err" || fail "the rejected nonzero exit was not diagnosed"

# Cleanup latch, missing binary, and failed authorization stay closed.
printf '125\n' > "$work/latch"
write_front 'exit 0'
if run_session; then
	:
fi
[ "$(launch_count)" = 0 ] || fail "the cleanup latch started the shell"
rm -f "$work/latch"

rm -f "$front"
rc=0
ZLYME_UI_SESSION=1 ZLYME_FRONTEND=$front ZLYME_CARD_ROOT=$card \
	timeout 20 sh "$session" >"$work/out" 2>"$work/err" || rc=$?
[ "$rc" -eq 0 ] || fail "a missing shell returned $rc"
grep -q 'selected frontend is missing' "$work/err" || fail "the missing shell was not named"

write_front 'exit 0'
rc=0
ZLYME_FRONTEND=$front ZLYME_CARD_ROOT=$card timeout 20 sh "$session" >"$work/out" 2>"$work/err" || rc=$?
[ "$rc" -ne 0 ] || fail "a shell without launch authorization was accepted"
[ "$(launch_count)" = 0 ] || fail "an unauthorized shell ran"

# Normal launch and return. The stub writes the token it was given.
mkdir -p "$work/systems" "$work/cores" "$card/Roms/GB" "$work/GB.pak"
printf 'game\n' > "$card/Roms/GB/game.gb"
printf 'GB gambatte\n' > "$work/systems/emu-defaults.txt"
printf 'GB gambatte sameboy\n' > "$work/systems/emu-alts.txt"
: > "$work/cores/gambatte_libretro.so"
printf '/dev/card %s ext4 rw 0 0\n' "$card" > "$work/mounts"
printf '%s\n' "$card" > "$work/libraries"
printf '%s\tuuid-a\n' "$card" > "$work/volumes"
printf '3\n' > "$work/generation"
cat > "$work/bin/blkid" << 'EOF'
#!/bin/sh
printf '%s\n' '/dev/card: UUID="uuid-a"'
EOF
chmod +x "$work/bin/blkid"
cp "$work/bin/blkid" "$card/.config/zlyme/bin/blkid"
cat > "$work/GB.pak/launch.sh" << EOF
#!/bin/sh
printf '%s\n' launched >> "$work/pak-log"
exit 0
EOF
chmod +x "$work/GB.pak/launch.sh"
write_front 'if [ "$n" -eq 1 ]; then
	token=${ZLYME_UI_LAUNCH_TOKEN:?}
	printf "ZLYME1\n2\n%s\n%s\n" "'"$work"'/GB.pak/launch.sh" "'"$card"'/Roms/GB/game.gb" > "'"$work"'/next"
	printf "token=%s\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\n" \
		"$token" "'"$work"'/GB.pak/launch.sh" "'"$card"'/Roms/GB/game.gb" "'"$card"'" > "'"$work"'/next.meta"
	exit 0
fi
exit 0'
rm -f "$work/pak-log"
PATH="$work/bin:$PATH" \
ZLYME_STORAGE_MOUNTS=$work/mounts \
ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh \
ZLYME_BIOS_GENERATION=$work/generation \
ZLYME_LIBRARIES_FILE=$work/libraries \
ZLYME_LIBRARY_VOLUMES=$work/volumes \
ZLYME_SYSTEMS_DIR=$work/systems \
ZLYME_CORES_PATH=$work/cores \
	run_session || fail "a normal launch and return failed ($(cat "$work/err"))"
[ "$(launch_count)" = 2 ] || fail "launch and return did not start the shell twice ($(launch_count); $(cat "$work/err"))"
grep -qx launched "$work/pak-log" || fail "the pak did not run ($(cat "$work/err"))"
[ "$(grep -c '^launched$' "$work/pak-log")" = 1 ] || fail "the valid launch ran more than once"

echo "native crash recovery ok"
