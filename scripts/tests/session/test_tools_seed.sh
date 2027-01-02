#!/bin/sh
# The bundled Tools and Emus.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# A tool that cannot start says why
(
fresh
tools=$ROOT/package/system/zlyme-session/paks/Tools

grep -F 'cp -a $(@D)/paks/Tools' "$ROOT/package/system/zlyme-session/zlyme-session.mk" >/dev/null ||
	fail "zlyme-session does not install the Tools seed"
got=$(cd "$tools" && printf '%s\n' *.pak)
[ "$got" = "Files.pak
Moonlight.pak
Music Player.pak
PortMaster.pak
RetroArch.pak
USB Transfer.pak
ZcrapeGoat.pak" ] || fail "the seed holds other tools: $got"

for pak in Moonlight PortMaster ZcrapeGoat "Music Player"; do
	[ ! -d /usr/lib/zlyme ] || break
	rc=0
	ZLYME_STATE_ROOT=$work/state "$tools/$pak.pak/launch.sh" > "$work/out" 2>&1 || rc=$?
	[ "$rc" -ne 0 ] || fail "$pak continued without its program"
	[ -s "$work/out" ] || fail "$pak did not say what is missing"
done
)

# Retired PAKs stay out, and no PAK writes the CPU clock
(
fresh
fail=0
for f in \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/FLASH.pak/launch.sh" \
	"$ROOT/package/system/zlyme-session/paks/Tools/Music Player.pak/launch.sh" \
	"$ROOT/package/system/zlyme-session/paks/Tools/ZcrapeGoat.pak/launch.sh" \
	"$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-pico-bbs"
do
	if grep -E -q 'scaling_governor|scaling_min_freq|scaling_max_freq|scaling_setspeed' "$f"; then
		echo "cpufreq write in $f" >&2
		fail=1
	fi
done
if [ -d "$ROOT/package/system/zlyme-session/paks/Tools/Update.pak" ]; then
	echo "Update.pak is back" >&2
	fail=1
fi
if [ -d "$ROOT/package/system/zlyme-session/paks/Tools/Weston.pak" ]; then
	echo "Weston test pak is back" >&2
	fail=1
fi
if [ -e "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-weston-test" ] || \
	[ -e "$ROOT/board/my355/fsoverlay/usr/bin/zlyme-weston-test" ]; then
	echo "zlyme-weston-test is back" >&2
	fail=1
fi
if [ -d "$ROOT/package/system/zlyme-session/paks/Tools/Artwork Scraper.pak" ]; then
	echo "Artwork Scraper is back" >&2
	fail=1
fi
if [ -d "$ROOT/package/system/zlyme-session/paks/Tools/Cheat Downloader.pak" ] || \
	[ -d "$ROOT/package/system/cheat-downloader" ]; then
	echo "Cheat Downloader is back" >&2
	fail=1
fi
if [ -e "$ROOT/package/system/zlyme-session/paks/Tools/Joystick Calibration.pak" ]; then
	echo "standalone joystick pak is back" >&2
	fail=1
fi
if [ -d "$ROOT/package/system/zlyme-emu-paks/paks/Emus/RUFFLE.pak" ]; then
	echo "RUFFLE.pak is back" >&2
	fail=1
fi
grep -F -q 'rm -rf $(TARGET_DIR)/usr/share/zlyme/paks/Emus' \
	"$ROOT/package/system/zlyme-emu-paks/zlyme-emu-paks.mk"
grep -F -q 'zlyme44' "$ROOT/ZLYME_VERSION" || {
	echo "product version file is not zlyme44" >&2
	fail=1
}
grep -F -q 'RUFFLE_PERFORMANCE=0' \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/FLASH.pak/launch.sh"
grep -F -q 'Flash (FLASH)' "$ROOT/package/system/zlyme-systems/rom-dirs.txt"
grep -F -q 'FLASH: swf' "$ROOT/package/system/zlyme-systems/rom-exts.txt"
grep -F -q 'auto_update=0' \
	"$ROOT/package/system/zlyme-session/paks/Tools/Music Player.pak/launch.sh"
if [ "$fail" -ne 0 ]; then
	exit 1
fi
)

# Renamed and retired programs do not return
(
fresh
# The nested format UI is gone. Settings runs zlyme-storage-format.
if [ -e "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-format-ui" ]; then
	echo "zlyme-format-ui still shipped" >&2
	exit 1
fi

if [ -e "$ROOT/package/system/zlyme-session/paks/Tools/USB File Transfer.pak" ]; then
	fail "the old USB File Transfer pak is back"
fi
[ -d "$ROOT/package/system/zlyme-session/paks/Tools/USB Transfer.pak" ] || fail "USB Transfer pak lost its stock name"
# Host tests are not packaged.
if grep -rIn 'scripts/tests' "$ROOT/package" "$ROOT/board" >/dev/null 2>&1; then
	fail "a package or board script references scripts/tests"
fi
)

echo "$suite ok"
