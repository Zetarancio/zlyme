#!/bin/sh
# Native session launch of the real GB pak. Scratch card only.
# The stub ra-run records the library, BIOS, and save roots the pak saw.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-pak-env: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
command -v timeout >/dev/null 2>&1 || fail "timeout is required"

card=$work/card
mkdir -p "$card/Emus/my355" "$card/.config/zlyme/bin" \
	"$card/Roms/GB" "$work/GB.pak" "$work/systems" "$work/cores" "$work/run"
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
	zlyme_before_pak "\$1" "\$2" || {
		st=1
		return
	}
	"\$1" "\$2"
	st=\$?
}
pak_cleanup_failed() { [ "\${st:-0}" -eq 125 ]; }
pak_exit_ok() { [ "\${st:-0}" -eq 0 ]; }
EOF
cp "$ROOT/package/system/zlyme-session/stock-paks.sh" "$work/stock-paks.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/GB.pak/launch.sh" "$work/GB.pak/launch.sh"
chmod +x "$work/GB.pak/launch.sh"
printf '#!/bin/sh\nexit 1\n' > "$card/.config/zlyme/bin/reboot"
printf '#!/bin/sh\nexit 1\n' > "$card/.config/zlyme/bin/poweroff"
printf '#!/bin/sh\nexit 0\n' > "$card/.config/zlyme/bin/killall"
printf '#!/bin/sh\nprintf "%%s\\n" "/dev/card: UUID=\\"uuid-a\\""\n' > "$card/.config/zlyme/bin/blkid"
cat > "$card/.config/zlyme/bin/ra-run" << EOF
#!/bin/sh
printf 'library=%s\nBIOS_PATH=%s\nSAVES_PATH=%s\nROM=%s\nHOME=%s\nUSERDATA_PATH=%s\nPWD=%s\n' \
	"\${library:-}" "\${BIOS_PATH:-}" "\${SAVES_PATH:-}" "\$3" \
	"\${HOME:-}" "\${USERDATA_PATH:-}" "\$PWD" > "$work/pak-env"
exit 0
EOF
chmod 0755 "$card/.config/zlyme/bin/"*

printf 'game\n' > "$card/Roms/GB/game.gb"
printf 'GB gambatte\n' > "$work/systems/emu-defaults.txt"
: > "$work/cores/gambatte_libretro.so"
printf '/dev/card %s ext4 rw 0 0\n' "$card" > "$work/mounts"
printf '%s\n' "$card" > "$work/libraries"
printf '%s\tuuid-a\n' "$card" > "$work/volumes"
printf '3\n' > "$work/generation"

front=$work/zlyme-ui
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

ZLYME_UI_SESSION=1 ZLYME_FRONTEND=$front ZLYME_CARD_ROOT=$card \
ZLYME_STOCK_SEED=$work/seed ZLYME_UI_LAUNCH_TOKEN_FILE=$work/token \
ZLYME_PAK_CLEANUP_FAILED=$work/latch ZLYME_UI_ERROR=$work/ui-error \
ZLYME_UI_RETURN=$work/ui-return \
ZLYME_STORAGE_MOUNTS=$work/mounts \
ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh \
ZLYME_BIOS_GENERATION=$work/generation ZLYME_LIBRARIES_FILE=$work/libraries \
ZLYME_LIBRARY_VOLUMES=$work/volumes ZLYME_SYSTEMS_DIR=$work/systems \
ZLYME_CORES_PATH=$work/cores \
ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
ZLYME_LIBRARY_SH=$ROOT/package/system/zlyme-session/zlyme-library.sh \
ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
ZLYME_RUN_DIR=$work/run \
	timeout 20 sh "$session" >"$work/out" 2>"$work/err" || fail "the native GB launch did not return ($(cat "$work/err"))"

[ -f "$work/pak-env" ] || fail "the GB pak did not reach ra-run ($(cat "$work/err"))"
grep -qx "library=$card" "$work/pak-env" || fail "the pak library was not the scratch card ($(cat "$work/pak-env"))"
grep -q "^BIOS_PATH=$work/run/bios-cache" "$work/pak-env" || fail "the pak BIOS path was not the prepared view ($(cat "$work/pak-env"))"
grep -qx "SAVES_PATH=$card/Saves" "$work/pak-env" || fail "the pak save root was not the scratch library ($(cat "$work/pak-env"))"
grep -qx "ROM=$card/Roms/GB/game.gb" "$work/pak-env" || fail "the pak ROM was not the scratch game ($(cat "$work/pak-env"))"
bios=$(sed -n 's/^BIOS_PATH=//p' "$work/pak-env")
[ -d "$bios/GB" ] || fail "the GB BIOS directory was not created"
[ -d "$card/Saves/GB" ] || fail "the GB save directory was not created"
grep -qx "HOME=$card/.config/nextui/my355" "$work/pak-env" || fail "HOME was not the compatibility userdata path ($(cat "$work/pak-env"))"
grep -qx "USERDATA_PATH=$card/.config/nextui/my355" "$work/pak-env" || fail "USERDATA_PATH was not the compatibility userdata path ($(cat "$work/pak-env"))"
grep -qx "PWD=$card/.config/nextui/my355" "$work/pak-env" || fail "the GB pak did not enter HOME ($(cat "$work/pak-env"))"
[ -d "$card/.config/nextui/my355" ] || fail "the session did not create the compatibility HOME"
[ -d "$card/.config/nextui/shared" ] || fail "the session did not create the shared userdata directory"
grep -qx "library=$card" "$work/ui-return" || fail "the return record did not keep the library"
grep -qx 'relative=Roms/GB/game.gb' "$work/ui-return" || fail "the return record did not keep the ROM"
grep -qx 'volume=uuid-a' "$work/ui-return" || fail "the return record did not keep the volume"
[ ! -e "$work/ui-error" ] || fail "a successful GB launch published a shell error"
[ ! -e "$work/latch" ] || fail "a successful GB launch set the cleanup latch"

# A regular file at the compatibility HOME must not let the pak run.
blocked=$work/blocked
mkdir -p "$blocked/card/Emus/my355" "$blocked/card/.config/zlyme/bin" \
	"$blocked/card/.config/nextui" "$blocked/card/Roms/GB" \
	"$blocked/GB.pak" "$blocked/systems" "$blocked/cores" "$blocked/run"
sed \
	-e "s|/tmp/nextui_exec|$blocked/nextui_exec|g" \
	-e "s|/tmp/nextui.txt|$blocked/nextui.txt|g" \
	-e "s|/tmp/nextui-session.txt|$blocked/session-log|g" \
	-e "s|/tmp/next|$blocked/next|g" \
	-e "s|/tmp/poweroff|$blocked/poweroff|g" \
	-e "s|/tmp/reboot|$blocked/reboot|g" \
	-e "s|/tmp/boot-timing|$blocked/timing|g" \
	-e "s|/tmp/last.txt|$blocked/last.txt|g" \
	-e "s|/run/zlyme|$blocked/run|g" \
	-e "s|/roms|$blocked/roms|g" \
	-e "s|/boot|$blocked/boot|g" \
	-e "s|/tmp/zlyme-splash.pid|$blocked/zlyme-splash.pid|g" \
	-e "s|/tmp/zlyme-splash.progress|$blocked/zlyme-splash.progress|g" \
	-e "s|/storage|$blocked/card|g" \
	-e "s|/mnt/SDCARD|$blocked/SDCARD|g" \
	-e "s|/mnt|$blocked/mnt|g" \
	-e "s|/usr/share/zlyme/pak-launch.sh|$blocked/pak-launch.sh|g" \
	-e "s|/usr/share/nextui/bin/pak-launch.sh|$blocked/pak-launch.sh|g" \
	-e "s|/usr/share/zlyme/native-launch.sh|$ROOT/package/system/zlyme-session/native-launch.sh|g" \
	"$ROOT/package/system/zlyme-session/zlyme-session" > "$blocked/zlyme-session"
cat > "$blocked/pak-launch.sh" << EOF
. "$ROOT/package/system/zlyme-session/pak-launch.sh"
launch_with_reload() {
	zlyme_before_pak "\$1" "\$2" || {
		st=1
		return
	}
	"\$1" "\$2"
	st=\$?
}
pak_cleanup_failed() { [ "\${st:-0}" -eq 125 ]; }
pak_exit_ok() { [ "\${st:-0}" -eq 0 ]; }
EOF
cp "$ROOT/package/system/zlyme-session/stock-paks.sh" "$blocked/stock-paks.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/GB.pak/launch.sh" "$blocked/GB.pak/launch.sh"
chmod +x "$blocked/GB.pak/launch.sh"
printf '#!/bin/sh\nexit 1\n' > "$blocked/card/.config/zlyme/bin/reboot"
printf '#!/bin/sh\nexit 1\n' > "$blocked/card/.config/zlyme/bin/poweroff"
printf '#!/bin/sh\nexit 0\n' > "$blocked/card/.config/zlyme/bin/killall"
printf '#!/bin/sh\nprintf "%%s\\n" "/dev/card: UUID=\\"uuid-a\\""\n' > "$blocked/card/.config/zlyme/bin/blkid"
cat > "$blocked/card/.config/zlyme/bin/ra-run" << EOF
#!/bin/sh
printf 'PWD=%s\n' "\$PWD" > "$blocked/pak-env"
exit 0
EOF
chmod 0755 "$blocked/card/.config/zlyme/bin/"*
printf 'blocked\n' > "$blocked/card/.config/nextui/my355"
printf 'game\n' > "$blocked/card/Roms/GB/game.gb"
printf 'GB gambatte\n' > "$blocked/systems/emu-defaults.txt"
: > "$blocked/cores/gambatte_libretro.so"
printf '/dev/card %s ext4 rw 0 0\n' "$blocked/card" > "$blocked/mounts"
printf '%s\n' "$blocked/card" > "$blocked/libraries"
printf '%s\tuuid-a\n' "$blocked/card" > "$blocked/volumes"
printf '3\n' > "$blocked/generation"
cat > "$blocked/zlyme-ui" << EOF
#!/bin/sh
if [ ! -f "$blocked/seen" ]; then
	: > "$blocked/seen"
	token=\${ZLYME_UI_LAUNCH_TOKEN:?}
	printf 'ZLYME1\n2\n%s\n%s\n' "$blocked/GB.pak/launch.sh" "$blocked/card/Roms/GB/game.gb" > "$blocked/next"
	printf 'token=%s\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\n' \
		"\$token" "$blocked/GB.pak/launch.sh" "$blocked/card/Roms/GB/game.gb" "$blocked/card" > "$blocked/next.meta"
fi
exit 0
EOF
chmod +x "$blocked/zlyme-ui"

ZLYME_UI_SESSION=1 ZLYME_FRONTEND=$blocked/zlyme-ui ZLYME_CARD_ROOT=$blocked/card \
ZLYME_STOCK_SEED=$blocked/seed ZLYME_UI_LAUNCH_TOKEN_FILE=$blocked/token \
ZLYME_PAK_CLEANUP_FAILED=$blocked/latch ZLYME_UI_ERROR=$blocked/ui-error \
ZLYME_UI_RETURN=$blocked/ui-return \
ZLYME_STORAGE_MOUNTS=$blocked/mounts \
ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh \
ZLYME_BIOS_GENERATION=$blocked/generation ZLYME_LIBRARIES_FILE=$blocked/libraries \
ZLYME_LIBRARY_VOLUMES=$blocked/volumes ZLYME_SYSTEMS_DIR=$blocked/systems \
ZLYME_CORES_PATH=$blocked/cores \
ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
ZLYME_LIBRARY_SH=$ROOT/package/system/zlyme-session/zlyme-library.sh \
ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
ZLYME_RUN_DIR=$blocked/run \
	timeout 20 sh "$blocked/zlyme-session" >"$blocked/out" 2>"$blocked/err" || fail "an unavailable HOME did not return to the shell ($(cat "$blocked/err"))"

[ ! -e "$blocked/pak-env" ] || fail "the GB pak ran after HOME creation failed ($(cat "$blocked/pak-env"))"
[ -f "$blocked/card/.config/nextui/my355" ] || fail "the HOME obstruction was replaced"
grep -qx 'kind=pak-failed' "$blocked/ui-error" || fail "an unavailable HOME did not publish pak-failed ($(cat "$blocked/ui-error" 2>/dev/null); $(cat "$blocked/err"))"
[ ! -e "$blocked/latch" ] || fail "an unavailable HOME set the cleanup latch"
[ ! -e "$blocked/ui-return" ] || fail "an unavailable HOME wrote a return record"

echo "native pak env ok"
