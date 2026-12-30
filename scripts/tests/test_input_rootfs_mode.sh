#!/bin/sh
# Packed-rootfs checks for the product image and a native-only image.
# Fixtures are scratch squashfs archives. They are not firmware.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "input-rootfs-mode: $*" >&2; exit 1; }
check=$ROOT/board/my355/assert-input-rootfs.sh
host=$ROOT/output/host
mk=$host/bin/mksquashfs
unsquash=$host/bin/unsquashfs
art=$ROOT/output/target/usr/share/nextui/artbook
[ -x "$mk" ] && [ -x "$unsquash" ] || fail "host squashfs tools are missing"
[ -d "$art" ] || fail "the product target artbook is not available for the fixture"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

install_shared() {
	tree=$1
	mkdir -p "$tree/usr/sbin" "$tree/usr/bin" "$tree/usr/lib" \
		"$tree/usr/share/zlyme/emu-defaults/flycast" \
		"$tree/usr/share/nextui/paks/Emus/NDS.pak" \
		"$tree/usr/share/nextui/paks/Emus/PSP.pak" \
		"$tree/usr/share/nextui/paks/Emus/DC.pak" \
		"$tree/usr/share/nextui/paks/Emus/OPENBOR.pak" \
		"$tree/usr/share/nextui/paks/Emus/SCUMMVM.pak" \
		"$tree/usr/share/nextui/paks/Emus/DAPHNE.pak" \
		"$tree/usr/share/nextui/paks/Emus/DOOM.pak" \
		"$tree/usr/share/nextui/paks/Emus/P8.pak" \
		"$tree/usr/share/nextui/paks/Emus/PORTS.pak" \
		"$tree/usr/share/nextui/paks/Emus/WINE.pak"
	cp "$ROOT/package/system/zlyme-session/zlyme-session" "$tree/usr/share/zlyme/zlyme-session.sh"
	cp "$ROOT/package/system/zlyme-session/governor.sh" "$tree/usr/sbin/zlyme-governor"
	cp "$ROOT/package/system/nextui/zlyme/zlyme-game-cleanup.sh" "$tree/usr/sbin/zlyme-game-cleanup"
	cp "$ROOT/package/system/nextui/zlyme/github-release.py" "$tree/usr/share/zlyme/github-release.py"
	chmod 0755 "$tree/usr/share/zlyme/github-release.py"
	ln -s ../share/zlyme/github-release.py "$tree/usr/sbin/zlyme-release-preview"
	cp "$ROOT/package/system/zlyme-session/zlyme-ra-account.py" "$tree/usr/sbin/zlyme-ra-account"
	cp "$ROOT/package/system/zlyme-session/suspend" "$tree/usr/sbin/zlyme-suspend"
	cp "$ROOT/package/system/zlyme-session/pak-input.sh" "$tree/usr/share/zlyme/pak-input.sh"
	cp "$ROOT/package/system/zlyme-session/ppsspp-binds.sh" "$tree/usr/share/zlyme/ppsspp-binds.sh"
	cp "$ROOT/package/system/zlyme-session/flycast-binds.sh" "$tree/usr/share/zlyme/flycast-binds.sh"
	cp "$ROOT/package/system/zlyme-input/gamecontrollerdb.txt" "$tree/usr/lib/gamecontrollerdb.txt"
	cp "$ROOT/package/system/zlyme-session/ra-run.sh" "$tree/usr/bin/ra-run"
	cp "$ROOT/package/system/zlyme-session/exec-emulator.sh" "$tree/usr/share/zlyme/exec-emulator.sh"
	cp "$ROOT/package/emulators/pico8/start_pico8.sh" "$tree/usr/bin/pico8"
	cp "$ROOT/package/emulators/dsperate/start_dsperate.sh" "$tree/usr/bin/start_dsperate"
	cp "$ROOT/package/emulators/libretro-dolphin/start_dolphin.sh" "$tree/usr/bin/start_dolphin"
	cp "$ROOT/package/emulators/libretro-armsx2/start_armsx2.sh" "$tree/usr/bin/start_armsx2"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/NDS.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/NDS.pak/launch.sh"
	cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/ppsspp.ini" \
		"$tree/usr/share/zlyme/emu-defaults/ppsspp.ini"
	cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/controls.ini" \
		"$tree/usr/share/zlyme/emu-defaults/controls.ini"
	cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/flycast/emu.cfg" \
		"$tree/usr/share/zlyme/emu-defaults/flycast/emu.cfg"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/PSP.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DC.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/DC.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/OPENBOR.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/OPENBOR.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/SCUMMVM.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/SCUMMVM.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DAPHNE.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/DAPHNE.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DOOM.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/DOOM.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/P8.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/P8.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/PORTS.pak/launch.sh"
	cp "$ROOT/package/system/zlyme-emu-paks/paks/Emus/WINE.pak/launch.sh" \
		"$tree/usr/share/nextui/paks/Emus/WINE.pak/launch.sh"
	printf '%s\n' 'Microsoft X-Box 360 pad' > "$tree/usr/sbin/zlyme-pak-hotkey"
	printf '%s\n' 'Microsoft X-Box 360 pad' > "$tree/usr/sbin/zlyme-keylidmon"
	printf '%s\n' 'session-lock' > "$tree/usr/sbin/zlyme-session"
	ln -s zlyme-session "$tree/usr/sbin/nextui-session"
	printf '%s\n' 'ppsspp-kms' > "$tree/usr/bin/PPSSPPSDL"
	mkdir -p "$tree/usr/share/nextui" "$tree/bin" "$tree/usr/bin"
	cp -a "$art" "$tree/usr/share/nextui/artbook"
	# The retained target artbook can lag a source NOTICE edit. The packed
	# check compares the notice with the current package file.
	cp "$ROOT/package/system/zlyme-artbook/NOTICE.md" \
		"$tree/usr/share/nextui/artbook/NOTICE.md"
	printf '%s\n' 'busybox' > "$tree/bin/busybox"
	ln -s ../../bin/busybox "$tree/usr/bin/timeout"
	ln -s busybox "$tree/bin/stat"
	ln -s ../../bin/busybox "$tree/usr/bin/flock"
	ln -s ../../bin/busybox "$tree/usr/bin/setsid"
}

pack() {
	"$mk" "$1" "$2" -noappend -quiet >/dev/null
}

install_shared "$work/product-tree"
mkdir -p "$work/product-tree/usr/share/nextui/bin"
ln -s /usr/sbin/zlyme-suspend "$work/product-tree/usr/share/nextui/bin/suspend"
printf '%s\n' 'nextui' > "$work/product-tree/usr/bin/nextui.elf"
pack "$work/product-tree" "$work/product.squashfs"

install_shared "$work/native-tree"
mkdir -p "$work/native-tree/usr/share/zlyme/ui"
printf '%s\n' 'name=zlyme-ui' > "$work/native-tree/usr/share/zlyme/frontend"
printf '%s\n' 'shell' > "$work/native-tree/usr/bin/zlyme-ui"
chmod 0755 "$work/native-tree/usr/bin/zlyme-ui"
for asset in shell.rml shell.rcss AtkinsonHyperlegible-Regular.ttf Atkinson-OFL.txt Tabler-LICENSE; do
	printf '%s\n' "$asset" > "$work/native-tree/usr/share/zlyme/ui/$asset"
done
pack "$work/native-tree" "$work/native.squashfs"

run_check() {
	TARGET_DIR=$1 HOST_DIR=$host "$check" "$2"
}

run_check "$work/product-tree" "$work/product.squashfs" \
	|| fail "the product fixture was rejected"
run_check "$work/native-tree" "$work/native.squashfs" \
	|| fail "the native fixture was rejected"

rm -f "$work/product-tree/usr/bin/timeout"
pack "$work/product-tree" "$work/product-noapplets.squashfs"
if TARGET_DIR=$work/product-tree HOST_DIR=$host "$check" "$work/product-noapplets.squashfs" \
	>"$work/noapplets.out" 2>"$work/noapplets.err"
then
	fail "a packed image without timeout was accepted"
fi
grep -q 'usr/bin/timeout' "$work/noapplets.err" || fail "the missing timeout applet was not named"
rm -f "$work/product-tree/bin/stat" "$work/product-tree/usr/bin/flock"
ln -s ../../bin/busybox "$work/product-tree/usr/bin/timeout"
pack "$work/product-tree" "$work/product-nostat.squashfs"
if TARGET_DIR=$work/product-tree HOST_DIR=$host "$check" "$work/product-nostat.squashfs" \
	>"$work/nostat.out" 2>"$work/nostat.err"
then
	fail "a packed image without stat was accepted"
fi
grep -q 'bin/stat' "$work/nostat.err" || fail "the missing stat applet was not named"
ln -s busybox "$work/product-tree/bin/stat"
pack "$work/product-tree" "$work/product-noflock.squashfs"
if TARGET_DIR=$work/product-tree HOST_DIR=$host "$check" "$work/product-noflock.squashfs" \
	>"$work/noflock.out" 2>"$work/noflock.err"
then
	fail "a packed image without flock was accepted"
fi
grep -q 'usr/bin/flock' "$work/noflock.err" || fail "the missing flock applet was not named"
ln -s ../../bin/busybox "$work/product-tree/usr/bin/flock"
pack "$work/product-tree" "$work/product.squashfs"
run_check "$work/product-tree" "$work/product.squashfs" \
	|| fail "the restored product applets were rejected"

printf '%s\n' 'name=zlyme-ui' '' > "$work/native-tree/usr/share/zlyme/frontend"
pack "$work/native-tree" "$work/native-blank.squashfs"
if TARGET_DIR=$work/native-tree HOST_DIR=$host "$check" "$work/native-blank.squashfs" \
	>"$work/blank.out" 2>"$work/blank.err"
then
	fail "a native marker with an extra blank line was accepted"
fi
printf '%s\n' 'name=zlyme-ui' > "$work/native-tree/usr/share/zlyme/frontend"
run_check "$work/native-tree" "$work/native.squashfs" \
	|| fail "the restored native marker was rejected"

printf '%s\n' 'settings' > "$work/native-tree/usr/bin/settings.elf"
pack "$work/native-tree" "$work/native-settings.squashfs"
if TARGET_DIR=$work/native-tree HOST_DIR=$host "$check" "$work/native-settings.squashfs" \
	>"$work/settings.out" 2>"$work/settings.err"
then
	fail "a native image with settings.elf was accepted"
fi
grep -q 'settings.elf' "$work/settings.err" || fail "the forbidden NextUI executable was not named"
rm -f "$work/native-tree/usr/bin/settings.elf"

rm -f "$work/native-tree/usr/bin/zlyme-ui"
pack "$work/native-tree" "$work/native-missing.squashfs"
if TARGET_DIR=$work/native-tree HOST_DIR=$host "$check" "$work/native-missing.squashfs" \
	>"$work/missing.out" 2>"$work/missing.err"
then
	fail "a native image without zlyme-ui was accepted"
fi
grep -q 'zlyme-ui' "$work/missing.err" || fail "the missing shell was not named"

rm -f "$work/product-tree/usr/share/nextui/bin/suspend"
pack "$work/product-tree" "$work/product-missing.squashfs"
if TARGET_DIR=$work/product-tree HOST_DIR=$host "$check" "$work/product-missing.squashfs" \
	>"$work/psus.out" 2>"$work/psus.err"
then
	fail "a product image without the suspend link was accepted"
fi

printf '%s\n' 'shell' > "$work/native-tree/usr/bin/zlyme-ui"
chmod 0755 "$work/native-tree/usr/bin/zlyme-ui"
rm -f "$work/native-tree/usr/sbin/zlyme-session"
pack "$work/native-tree" "$work/native-nosession.squashfs"
if TARGET_DIR=$work/native-tree HOST_DIR=$host "$check" "$work/native-nosession.squashfs" \
	>"$work/nosess.out" 2>"$work/nosess.err"
then
	fail "an image without zlyme-session was accepted"
fi
grep -q 'zlyme-session' "$work/nosess.err" || fail "the missing session binary was not named"

echo "input rootfs mode ok"
