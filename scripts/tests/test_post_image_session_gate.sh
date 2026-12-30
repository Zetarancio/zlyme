#!/bin/sh
# The post-image session gate reads the resolved Buildroot config.
# This test stops at that gate. It does not run genimage or OTA packaging.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
post=$ROOT/board/my355/post-image.sh
host=$ROOT/output/host
art=$ROOT/output/target/usr/share/nextui/artbook
fail() { echo "post-image-session-gate: $*" >&2; exit 1; }
[ -x "$host/bin/mksquashfs" ] || fail "host mksquashfs is missing"
[ -d "$art" ] || fail "the product target artbook is not available for the fixture"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bin=$work/binaries
target=$work/target
mkdir -p "$bin" "$target/usr/sbin" "$target/usr/bin" "$target/usr/lib" \
	"$target/usr/share/zlyme/emu-defaults/flycast" \
	"$target/usr/share/nextui/bin" \
	"$target/usr/share/nextui/paks/Emus/NDS.pak" \
	"$target/usr/share/nextui/paks/Emus/PSP.pak" \
	"$target/usr/share/nextui/paks/Emus/DC.pak" \
	"$target/usr/share/nextui/paks/Emus/OPENBOR.pak" \
	"$target/usr/share/nextui/paks/Emus/SCUMMVM.pak" \
	"$target/usr/share/nextui/paks/Emus/DAPHNE.pak" \
	"$target/usr/share/nextui/paks/Emus/DOOM.pak" \
	"$target/usr/share/nextui/paks/Emus/P8.pak" \
	"$target/usr/share/nextui/paks/Emus/PORTS.pak" \
	"$target/usr/share/nextui/paks/Emus/WINE.pak"

cp "$ROOT/package/system/zlyme-session/zlyme-session" "$target/usr/share/zlyme/zlyme-session.sh"
cp "$ROOT/package/system/zlyme-session/governor.sh" "$target/usr/sbin/zlyme-governor"
cp "$ROOT/package/system/zlyme-session/suspend" "$target/usr/sbin/zlyme-suspend"
cp "$ROOT/package/system/zlyme-session/zlyme-ra-account.py" "$target/usr/sbin/zlyme-ra-account"
cp "$ROOT/package/system/nextui/zlyme/zlyme-game-cleanup.sh" "$target/usr/sbin/zlyme-game-cleanup"
cp "$ROOT/package/system/nextui/zlyme/github-release.py" "$target/usr/share/zlyme/github-release.py"
chmod 0755 "$target/usr/share/zlyme/github-release.py"
ln -s ../share/zlyme/github-release.py "$target/usr/sbin/zlyme-release-preview"
cp "$ROOT/package/system/zlyme-session/pak-input.sh" "$target/usr/share/zlyme/pak-input.sh"
cp "$ROOT/package/system/zlyme-session/ppsspp-binds.sh" "$target/usr/share/zlyme/ppsspp-binds.sh"
cp "$ROOT/package/system/zlyme-session/flycast-binds.sh" "$target/usr/share/zlyme/flycast-binds.sh"
cp "$ROOT/package/system/zlyme-input/gamecontrollerdb.txt" "$target/usr/lib/gamecontrollerdb.txt"
cp "$ROOT/package/system/zlyme-session/ra-run.sh" "$target/usr/bin/ra-run"
cp "$ROOT/package/system/zlyme-session/exec-emulator.sh" "$target/usr/share/zlyme/exec-emulator.sh"
cp "$ROOT/package/emulators/pico8/start_pico8.sh" "$target/usr/bin/pico8"
cp "$ROOT/package/emulators/dsperate/start_dsperate.sh" "$target/usr/bin/start_dsperate"
cp "$ROOT/package/emulators/libretro-dolphin/start_dolphin.sh" "$target/usr/bin/start_dolphin"
cp "$ROOT/package/emulators/libretro-armsx2/start_armsx2.sh" "$target/usr/bin/start_armsx2"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/NDS.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/NDS.pak/launch.sh"
cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/ppsspp.ini" \
	"$target/usr/share/zlyme/emu-defaults/ppsspp.ini"
cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/controls.ini" \
	"$target/usr/share/zlyme/emu-defaults/controls.ini"
cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/flycast/emu.cfg" \
	"$target/usr/share/zlyme/emu-defaults/flycast/emu.cfg"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/PSP.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DC.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/DC.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/OPENBOR.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/OPENBOR.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/SCUMMVM.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/SCUMMVM.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DAPHNE.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/DAPHNE.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DOOM.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/DOOM.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/P8.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/P8.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/PORTS.pak/launch.sh"
cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/WINE.pak/launch.sh" \
	"$target/usr/share/nextui/paks/Emus/WINE.pak/launch.sh"
printf '%s\n' 'Microsoft X-Box 360 pad' > "$target/usr/sbin/zlyme-pak-hotkey"
printf '%s\n' 'Microsoft X-Box 360 pad' > "$target/usr/sbin/zlyme-keylidmon"
printf '%s\n' 'session-lock' > "$target/usr/sbin/zlyme-session"
ln -s zlyme-session "$target/usr/sbin/nextui-session"
printf '%s\n' 'ppsspp-kms' > "$target/usr/bin/PPSSPPSDL"
printf '%s\n' 'nextui' > "$target/usr/bin/nextui.elf"
ln -s /usr/sbin/zlyme-suspend "$target/usr/share/nextui/bin/suspend"
cp -a "$art" "$target/usr/share/nextui/artbook"
# The retained target artbook can lag a source NOTICE edit. The packed
# check compares the notice with the current package file.
cp "$ROOT/package/system/zlyme-artbook/NOTICE.md" \
	"$target/usr/share/nextui/artbook/NOTICE.md"
mkdir -p "$target/bin"
printf '%s\n' 'busybox' > "$target/bin/busybox"
ln -s ../../bin/busybox "$target/usr/bin/timeout"
ln -s busybox "$target/bin/stat"
ln -s ../../bin/busybox "$target/usr/bin/flock"
ln -s ../../bin/busybox "$target/usr/bin/setsid"
rm -f "$bin/rootfs.squashfs"
"$host/bin/mksquashfs" "$target" "$bin/rootfs.squashfs" -noappend -quiet >/dev/null

printf '%s\n' 'BR2_PACKAGE_ZLYME_SESSION=y' > "$work/selected.config"
printf '%s\n' '# BR2_PACKAGE_ZLYME_SESSION is not set' > "$work/minimal.config"

run_gate() {
	BR2_CONFIG=$1 TARGET_DIR=$2 HOST_DIR=$host BINARIES_DIR=$bin \
		ZLYME_POST_IMAGE_TEST=session-gate "$post" "$bin"
}

run_gate "$work/selected.config" "$target" >"$work/ok.out" 2>"$work/ok.err" \
	|| fail "a selected session package with its executable was rejected"
grep -q 'packed application input path verified' "$work/ok.out" \
	|| fail "the selected session gate did not run the packed-rootfs check"

# A selected package must reach the packed check. An image the checker
# rejects has to fail here, not pass because the gate returned early.
rm -f "$target/usr/share/nextui/bin/suspend"
rm -f "$bin/rootfs.squashfs"
"$host/bin/mksquashfs" "$target" "$bin/rootfs.squashfs" -noappend -quiet >/dev/null
if run_gate "$work/selected.config" "$target" >"$work/bad.out" 2>"$work/bad.err"; then
	fail "a selected session package accepted an image the packed check rejects"
fi
grep -q 'suspend' "$work/bad.err" || fail "the packed-rootfs rejection was not reported"
ln -s /usr/sbin/zlyme-suspend "$target/usr/share/nextui/bin/suspend"
rm -f "$bin/rootfs.squashfs"
"$host/bin/mksquashfs" "$target" "$bin/rootfs.squashfs" -noappend -quiet >/dev/null

rm -f "$target/usr/sbin/zlyme-session"
if run_gate "$work/selected.config" "$target" >"$work/missing.out" 2>"$work/missing.err"; then
	fail "a selected session package with no executable skipped validation"
fi
grep -q 'executable is missing' "$work/missing.err" \
	|| fail "the missing session executable was not named"

# Pack an image the checker rejects. The session executable stays
# present, so a skip can only come from the unselected configuration.
printf '%s\n' 'session-lock' > "$target/usr/sbin/zlyme-session"
rm -f "$target/usr/share/nextui/bin/suspend"
rm -f "$bin/rootfs.squashfs"
"$host/bin/mksquashfs" "$target" "$bin/rootfs.squashfs" -noappend -quiet >/dev/null
if run_gate "$work/minimal.config" "$target" >"$work/min.out" 2>"$work/min.err"; then
	:
else
	fail "the minimal configuration did not skip the session gate"
fi
if grep -q 'packed application input path verified' "$work/min.out"; then
	fail "the minimal configuration ran the packed-rootfs check"
fi

if BR2_CONFIG= TARGET_DIR=$target HOST_DIR=$host \
	ZLYME_POST_IMAGE_TEST=session-gate "$post" "$bin" \
	>"$work/nocfg.out" 2>"$work/nocfg.err"
then
	fail "a missing BR2_CONFIG skipped the session gate"
fi
grep -q 'BR2_CONFIG is missing' "$work/nocfg.err" \
	|| fail "the missing Buildroot config was not named"

echo "post-image session gate ok"
