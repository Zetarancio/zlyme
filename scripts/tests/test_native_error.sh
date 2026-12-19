#!/bin/sh
# Native launch errors are a fixed session record. Scratch paths only.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-error: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
command -v timeout >/dev/null 2>&1 || fail "timeout is required"

c++ -std=c++17 -Wall -Wextra -Werror -I"$ROOT/package/system/zlyme-ui/src" \
	-o "$work/session-error" \
	"$ROOT/package/system/zlyme-ui/src/session_error.cpp" \
	"$ROOT/package/system/zlyme-ui/src/session_error_test.cpp"
timeout 5 "$work/session-error"

card=$work/card
mkdir -p "$card/Emus/my355" "$card/.config/zlyme/bin" "$work/GB.pak" "$card/Roms/GB" \
	"$work/systems" "$work/cores"
session=$work/zlyme-session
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
	-e "s|/usr/share/zlyme/pak-launch.sh|$work/pak-launch.sh|g" \
	-e "s|/usr/share/nextui/bin/pak-launch.sh|$work/pak-launch.sh|g" \
	-e "s|/usr/share/zlyme/native-launch.sh|$ROOT/package/system/zlyme-session/native-launch.sh|g" \
	"$ROOT/package/system/zlyme-session/zlyme-session" > "$session"
cat > "$work/pak-launch.sh" << EOF
. "$ROOT/package/system/zlyme-session/pak-launch.sh"
launch_with_reload() {
	"\$1" "\$2"
	st=\$?
}
pak_cleanup_failed() { [ "\${st:-0}" -eq 125 ]; }
pak_exit_ok() { [ "\${st:-0}" -eq 0 ]; }
EOF
cp "$ROOT/package/system/zlyme-session/stock-paks.sh" "$work/stock-paks.sh"
printf '#!/bin/sh\nexit 1\n' > "$card/.config/zlyme/bin/reboot"
printf '#!/bin/sh\nexit 1\n' > "$card/.config/zlyme/bin/poweroff"
printf '#!/bin/sh\nexit 0\n' > "$card/.config/zlyme/bin/killall"
printf '#!/bin/sh\nprintf "%%s\\n" "/dev/card: UUID=\\"uuid-a\\""\n' > "$card/.config/zlyme/bin/blkid"
chmod 0755 "$card/.config/zlyme/bin/"*

cat > "$card/.config/zlyme/bin/show.elf" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/show-called"
exit 0
EOF
chmod 0755 "$card/.config/zlyme/bin/show.elf"

front=$work/zlyme-ui
printf 'game\n' > "$card/Roms/GB/game.gb"
printf 'GB gambatte\n' > "$work/systems/emu-defaults.txt"
: > "$work/cores/gambatte_libretro.so"
printf '/dev/card %s ext4 rw 0 0\n' "$card" > "$work/mounts"
printf '%s\n' "$card" > "$work/libraries"
printf '%s\tuuid-a\n' "$card" > "$work/volumes"
printf '3\n' > "$work/generation"
printf '#!/bin/sh\nexit 0\n' > "$work/GB.pak/launch.sh"
chmod +x "$work/GB.pak/launch.sh"

run_session() {
	rm -f "$work/next" "$work/next.meta" "$work/nextui_exec" "$work/ui-error"
	ZLYME_UI_SESSION=1 ZLYME_FRONTEND=$front ZLYME_CARD_ROOT=$card \
	ZLYME_STOCK_SEED=$work/seed ZLYME_UI_LAUNCH_TOKEN_FILE=$work/token \
	ZLYME_PAK_CLEANUP_FAILED=$work/latch ZLYME_UI_ERROR=$work/ui-error \
	ZLYME_STORAGE_MOUNTS=$work/mounts \
	ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh \
	ZLYME_BIOS_GENERATION=$work/generation ZLYME_LIBRARIES_FILE=$work/libraries \
	ZLYME_LIBRARY_VOLUMES=$work/volumes ZLYME_SYSTEMS_DIR=$work/systems \
	ZLYME_CORES_PATH=$work/cores \
		timeout 20 sh "$session" >"$work/out" 2>"$work/err"
}

# Rejected launch publishes the fixed kind, then the retry exits cleanly.
cat > "$front" << EOF
#!/bin/sh
if [ ! -f "$work/seen" ]; then
	: > "$work/seen"
	printf 'not-a-launch\n' > "$work/next"
fi
exit 0
EOF
chmod +x "$front"
rm -f "$work/seen"
run_session || fail "a rejected launch did not return to the shell ($(cat "$work/err"))"
grep -qx 'kind=launch-rejected' "$work/ui-error" || fail "the rejected launch did not publish its kind"
[ ! -e "$work/show-called" ] || fail "the native session invoked show.elf"

# A successful pak clears a previous error and does not leave a new one.
cat > "$front" << EOF
#!/bin/sh
if [ ! -f "$work/seen" ]; then
	: > "$work/seen"
	token=\${ZLYME_UI_LAUNCH_TOKEN:?}
	printf 'ZLYME1\n2\n%s\n%s\n' "$work/GB.pak/launch.sh" "$card/Roms/GB/game.gb" > "$work/next"
	printf 'token=%s\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\n' \
		"\$token" "$work/GB.pak/launch.sh" "$card/Roms/GB/game.gb" "$card" > "$work/next.meta"
fi
exit 0
EOF
chmod +x "$front"
rm -f "$work/seen"
printf 'zlyme-ui-error 1\nkind=pak-failed\nend\n' > "$work/ui-error"
# run_session removes ui-error. Publish the stale record after that removal
# by calling the session directly.
rm -f "$work/next" "$work/next.meta" "$work/nextui_exec"
printf 'zlyme-ui-error 1\nkind=pak-failed\nend\n' > "$work/ui-error"
ZLYME_UI_SESSION=1 ZLYME_FRONTEND=$front ZLYME_CARD_ROOT=$card \
ZLYME_STOCK_SEED=$work/seed ZLYME_UI_LAUNCH_TOKEN_FILE=$work/token \
ZLYME_PAK_CLEANUP_FAILED=$work/latch ZLYME_UI_ERROR=$work/ui-error \
ZLYME_STORAGE_MOUNTS=$work/mounts \
ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh \
ZLYME_BIOS_GENERATION=$work/generation ZLYME_LIBRARIES_FILE=$work/libraries \
ZLYME_LIBRARY_VOLUMES=$work/volumes ZLYME_SYSTEMS_DIR=$work/systems \
ZLYME_CORES_PATH=$work/cores \
	timeout 20 sh "$session" >"$work/out" 2>"$work/err" || fail "a successful pak did not return ($(cat "$work/err"))"
[ ! -e "$work/ui-error" ] || fail "a successful pak left a stale error record"

# An ordinary pak failure publishes pak-failed.
printf '#!/bin/sh\nexit 7\n' > "$work/GB.pak/launch.sh"
chmod +x "$work/GB.pak/launch.sh"
rm -f "$work/seen"
run_session || fail "a failed pak did not return to the shell ($(cat "$work/err"))"
grep -qx 'kind=pak-failed' "$work/ui-error" || fail "the failed pak did not publish its kind"
[ ! -e "$work/show-called" ] || fail "a failed native pak invoked show.elf"

# Status 125 stops the session and does not publish a shell error.
printf '#!/bin/sh\nexit 125\n' > "$work/GB.pak/launch.sh"
chmod +x "$work/GB.pak/launch.sh"
rm -f "$work/seen" "$work/ui-error"
rc=0
run_session || rc=$?
[ "$rc" -eq 125 ] || fail "status 125 returned $rc"
[ ! -e "$work/ui-error" ] || fail "status 125 published a shell error"
[ -e "$work/latch" ] || fail "status 125 did not set the cleanup latch"

# The NextUI frontend still uses show.elf for a rejected launch.
legacy=$work/nextui.elf
cat > "$legacy" << EOF
#!/bin/sh
if [ ! -f "$work/legacy-seen" ]; then
	: > "$work/legacy-seen"
	printf 'not-a-launch\n' > "$work/next"
	exit 0
fi
rm -f "$work/nextui_exec"
exit 0
EOF
chmod +x "$legacy"
rm -f "$work/legacy-seen" "$work/show-called" "$work/next" "$work/next.meta" "$work/nextui_exec" "$work/ui-error" "$work/latch"
ZLYME_FRONTEND=$legacy ZLYME_CARD_ROOT=$card \
ZLYME_STOCK_SEED=$work/seed ZLYME_PAK_CLEANUP_FAILED=$work/latch \
	timeout 20 sh "$session" >"$work/out" 2>"$work/err" || fail "a rejected NextUI launch did not return ($(cat "$work/err"))"
grep -q 'Launch rejected' "$work/show-called" || fail "the NextUI session did not invoke show.elf"

echo "native error handoff ok"
