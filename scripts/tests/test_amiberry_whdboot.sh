#!/bin/sh
# Behavioral checks for the Amiberry launcher and the WHDBooter setup pak.
# Uses a stub amiberry and temporary directories. Does not touch /storage.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
LIB="$ROOT/package/system/nextui/zlyme/amiberry-whdboot.sh"
GAME="$ROOT/package/system/nextui/paks/Emus/AMIGA.pak/launch.sh"
SETUP="$ROOT/package/system/nextui/paks/Tools/Amiga WHDBoot.pak/launch.sh"
MK="$ROOT/package/emulators/amiberry/amiberry.mk"

fail() {
	printf 'FAIL %s\n' "$1" >&2
	exit 1
}

case "$ROOT" in
	/storage | /storage/*) fail "the test root is /storage" ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case "$work" in
	/storage | /storage/*) fail "mktemp landed in /storage" ;;
esac

RTBS="kick33180.A500.RTB kick34005.A500.RTB kick37175.A500.RTB kick36143.A3000.RTB kick39106.A1200.RTB kick40063.A600.RTB kick40068.A1200.RTB kick40068.A4000.RTB kick31034.A1000.RTB"

write_stub() {
	mode=$1
	cat >"$work/bin/amiberry" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"$work/calls"
case "\$1" in
  --dump-paths)
    root="\${HOME:?}/.local/share/amiberry/WHDBoot"
    conf="\${XDG_CONFIG_HOME:-}\${XDG_CONFIG_HOME:+/}amiberry/amiberry.conf"
    if [ -n "\${XDG_CONFIG_HOME:-}" ] && [ -f "\$conf" ]; then
      line=\$(sed -n 's/^whdboot_path=//p' "\$conf" | head -n 1)
      if [ -n "\$line" ]; then
        root=\$line
      fi
    fi
    printf 'whdboot_path=%s\n' "\$root"
    exit 0
    ;;
  --download-whdboot)
    root="\${HOME:?}/.local/share/amiberry/WHDBoot"
    conf="\${XDG_CONFIG_HOME:-}\${XDG_CONFIG_HOME:+/}amiberry/amiberry.conf"
    if [ -n "\${XDG_CONFIG_HOME:-}" ] && [ -f "\$conf" ]; then
      line=\$(sed -n 's/^whdboot_path=//p' "\$conf" | head -n 1)
      if [ -n "\$line" ]; then
        root=\$line
      fi
    fi
    case "$mode" in
      ok)
        mkdir -p "\$root/save-data/Kickstarts"
        printf 'whdload\n' >"\$root/WHDLoad"
        for name in $RTBS; do
          printf 'rtb\n' >"\$root/save-data/Kickstarts/\$name"
        done
        exit 0
        ;;
      fail)
        exit 1
        ;;
      partial)
        mkdir -p "\$root"
        printf 'whdload\n' >"\$root/WHDLoad"
        exit 0
        ;;
    esac
    exit 1
    ;;
esac
exit 0
EOF
	chmod 755 "$work/bin/amiberry"
}

export PATH="$work/bin:$PATH"
export HOME="$work/home"
export XDG_CONFIG_HOME="$work/config"
export USERDATA_PATH=
export BIOS_PATH="$work/bios"
export SAVES_PATH="$work/saves"
mkdir -p "$work/bin" "$HOME" "$XDG_CONFIG_HOME" "$BIOS_PATH" "$SAVES_PATH"
# shellcheck disable=SC1090
. "$LIB"

write_stub ok
: >"$work/calls"
mkdir -p "$work/roms"
printf 'adf\n' >"$work/roms/game.adf"
"$GAME" "$work/roms/game.adf"
grep -qx -- '.*game.adf' "$work/calls" || fail "ADF launch did not start amiberry"
grep -q -- '--download-whdboot' "$work/calls" && fail "ADF launch called the downloader"
printf 'ok 1 ADF launch does not download\n'

write_stub ok
: >"$work/calls"
printf 'lha\n' >"$work/roms/game.lha"
"$GAME" "$work/roms/game.lha"
grep -q -- '--download-whdboot' "$work/calls" && fail "LHA launch called the downloader"
grep -qx -- '.*game.lha' "$work/calls" || fail "LHA launch did not start amiberry"
printf 'ok 2 LHA launch does not download\n'

cat >"$work/bin/presenter" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"$work/presenter"
exit 0
EOF
chmod 755 "$work/bin/presenter"
write_stub ok
: >"$work/calls"
: >"$work/presenter"
ZLYME_AMIBERRY_WHDBOOT_LIB="$LIB" \
	ZLYME_AMIBERRY_WHDBOOT_CONFIRM=no \
	ZLYME_AMIBERRY_PRESENTER="$work/bin/presenter" \
	"$SETUP"
grep -q -- '--download-whdboot' "$work/calls" && fail "cancel started a download"
: >"$work/calls"
: >"$work/presenter"
ZLYME_AMIBERRY_WHDBOOT_LIB="$LIB" \
	ZLYME_AMIBERRY_WHDBOOT_CONFIRM=yes \
	ZLYME_AMIBERRY_PRESENTER="$work/bin/presenter" \
	"$SETUP"
grep -qx -- '--download-whdboot' "$work/calls" || fail "explicit setup did not call the downloader"
grep -q 'WHDLoad is installed' "$work/presenter" || fail "success was not shown"
printf 'ok 3 explicit setup calls the downloader\n'

amiberry_whdboot_ready "$HOME/.local/share/amiberry/WHDBoot" || fail "successful setup is not ready"
printf 'ok 4 setup success has the required files\n'

rm -rf "$HOME/.local"
write_stub fail
: >"$work/presenter"
status=0
ZLYME_AMIBERRY_WHDBOOT_LIB="$LIB" \
	ZLYME_AMIBERRY_WHDBOOT_CONFIRM=yes \
	ZLYME_AMIBERRY_PRESENTER="$work/bin/presenter" \
	"$SETUP" || status=$?
[ "$status" -ne 0 ] || fail "a failed download returned success"
grep -q 'WHDLoad setup failed' "$work/presenter" || fail "the failure was not shown"
printf 'ok 5 a failed download is not success\n'

write_stub partial
: >"$work/presenter"
status=0
ZLYME_AMIBERRY_WHDBOOT_LIB="$LIB" \
	ZLYME_AMIBERRY_WHDBOOT_CONFIRM=yes \
	ZLYME_AMIBERRY_PRESENTER="$work/bin/presenter" \
	"$SETUP" || status=$?
[ "$status" -eq 2 ] || fail "a partial tree returned $status"
amiberry_whdboot_ready "$HOME/.local/share/amiberry/WHDBoot" && fail "WHDLoad alone looks complete"
grep -q 'WHDLoad setup is incomplete' "$work/presenter" || fail "the partial result was not shown"
printf 'ok 6 a partial tree is not complete\n'

write_stub ok
amiberry_whdboot_fetch
rm -f "$HOME/.local/share/amiberry/WHDBoot/save-data/Kickstarts/kick40068.A1200.RTB"
amiberry_whdboot_ready "$HOME/.local/share/amiberry/WHDBoot" && fail "a removed RTB still looks complete"
printf 'ok 7 a file removed after success is detected\n'

rm -rf "$HOME/.local"
alt="$work/custom/WHDBoot"
mkdir -p "$XDG_CONFIG_HOME/amiberry"
printf 'whdboot_path=%s\n' "$alt" >"$XDG_CONFIG_HOME/amiberry/amiberry.conf"
write_stub ok
amiberry_whdboot_fetch
[ -f "$alt/WHDLoad" ] || fail "the configured path was ignored"
[ ! -e "$HOME/.local/share/amiberry/WHDBoot/WHDLoad" ] || fail "the default path was used instead"
printf 'ok 8 a configured WHDBoot path is used\n'

rm -rf "$alt"
mkdir -p "$alt"
printf 'kept\n' >"$alt/WHDLoad"
write_stub fail
status=0
amiberry_whdboot_fetch || status=$?
[ "$status" -ne 0 ] || fail "the failed retry returned success"
[ "$(cat "$alt/WHDLoad")" = "kept" ] || fail "the existing WHDLoad was replaced"
printf 'ok 9 a failed attempt keeps existing files\n'

if [ -d /storage ]; then
	find /storage -newer "$work" -print | grep -q . && fail "a test wrote under /storage"
fi
printf 'ok 10 no test wrote /storage\n'

# Clean and incremental installs of the Amiberry-owned trees.
src="$work/src"
mkdir -p "$src/whdboot/save-data/Kickstarts" "$src/data" "$src/controllers" "$src/roms" "$src/plugins"
printf 'host\n' >"$src/whdboot/host-quit"
printf 'boot\n' >"$src/whdboot/boot-data.zip"
mkdir -p "$src/whdboot/game-data"
printf '{}\n' >"$src/whdboot/game-data/whdload_db.json"
printf 'rtb\n' >"$src/whdboot/save-data/Kickstarts/kick31034.A1000.RTB"
printf 'icon\n' >"$src/data/icon.png"
printf 'map\n' >"$src/controllers/gamecontrollerdb.txt"
printf 'aros\n' >"$src/roms/aros-ext.bin"
printf 'aros\n' >"$src/roms/aros-rom.bin"
printf 'caps\n' >"$src/plugins/libcapsimage.so"
printf 'bridge\n' >"$src/plugins/libfloppybridge.so"
printf 'licence\n' >"$src/plugins/LICENCE.txt"

seed_v7() {
	dest=$1
	mkdir -p "$dest/usr/share/amiberry/whdboot/save-data/Kickstarts" \
		"$dest/usr/share/amiberry/data" \
		"$dest/usr/share/amiberry/roms" \
		"$dest/usr/bin" \
		"$dest/storage-sentinel"
	mkdir -p "$dest/usr/share/amiberry/whdboot/game-data"
	printf 'old\n' >"$dest/usr/share/amiberry/whdboot/WHDLoad"
	printf 'old\n' >"$dest/usr/share/amiberry/whdboot/JST"
	printf 'old\n' >"$dest/usr/share/amiberry/whdboot/AmiQuit"
	printf 'old\n' >"$dest/usr/share/amiberry/whdboot/game-data/whdload_db.xml"
	for name in kick33180.A500 kick33192.A500 kick34005.A500 kick40063.A600 kick40068.A1200 kick40068.A4000; do
		printf 'old\n' >"$dest/usr/share/amiberry/whdboot/save-data/Kickstarts/$name.RTB"
	done
	printf 'old\n' >"$dest/usr/share/amiberry/data/old.png"
	printf 'keep\n' >"$dest/usr/bin/not-amiberry"
	printf 'keep\n' >"$dest/storage-sentinel/keep"
}

apply_install() {
	dest=$1
	rm -rf "$dest/usr/share/amiberry/whdboot"
	rm -rf "$dest/usr/share/amiberry/data"
	rm -rf "$dest/usr/share/amiberry/controllers"
	rm -rf "$dest/usr/share/amiberry/roms"
	rm -rf "$dest/usr/lib/amiberry"
	mkdir -p "$dest/usr/share/amiberry/roms" "$dest/usr/lib/amiberry"
	cp -a "$src/whdboot" "$dest/usr/share/amiberry/"
	cp -a "$src/data" "$dest/usr/share/amiberry/"
	cp -a "$src/controllers" "$dest/usr/share/amiberry/"
	cp -a "$src/roms/aros-ext.bin" "$dest/usr/share/amiberry/roms/"
	cp -a "$src/roms/aros-rom.bin" "$dest/usr/share/amiberry/roms/"
	cp -a "$src/plugins/libcapsimage.so" "$dest/usr/lib/amiberry/"
	cp -a "$src/plugins/libfloppybridge.so" "$dest/usr/lib/amiberry/"
	cp -a "$src/plugins/LICENCE.txt" "$dest/usr/lib/amiberry/"
}

clean="$work/clean"
incr="$work/incr"
mkdir -p "$clean" "$incr"
seed_v7 "$incr"
apply_install "$clean"
apply_install "$incr"

inventory() {
	(cd "$1" && find usr/share/amiberry usr/lib/amiberry -type f | sort)
}
inventory "$clean" >"$work/clean.list"
inventory "$incr" >"$work/incr.list"
cmp -s "$work/clean.list" "$work/incr.list" || fail "clean and incremental inventories differ"
for forbidden in WHDLoad JST AmiQuit whdload_db.xml kick33180.A500.RTB kick40068.A1200.RTB; do
	find "$incr/usr" -name "$forbidden" -print | grep -q . && fail "incremental still has $forbidden"
done
for required in host-quit boot-data.zip whdload_db.json kick31034.A1000.RTB aros-ext.bin aros-rom.bin libcapsimage.so libfloppybridge.so LICENCE.txt; do
	find "$clean/usr" -name "$required" -print | grep -q . || fail "clean install is missing $required"
done
[ "$(cat "$incr/usr/bin/not-amiberry")" = "keep" ] || fail "the installer removed a file it does not own"
[ "$(cat "$incr/storage-sentinel/keep")" = "keep" ] || fail "the installer removed content outside its trees"
grep -q 'rm -rf $(TARGET_DIR)/usr/share/amiberry/whdboot' "$MK" || fail "the recipe does not replace whdboot"
grep -q 'rm -rf /storage' "$MK" && fail "the recipe removes /storage"
printf 'ok install clean and incremental inventories match\n'

printf 'amiberry whdboot ok\n'
