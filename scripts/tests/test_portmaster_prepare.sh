#!/bin/sh
# Writable PortMaster live tree: seed, repeat, direct launch, reset, failure.
set -eu
# shellcheck disable=SC1007
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
PREPARE=$ROOT/package/system/portmaster/zlyme-portmaster-prepare
ROOTBIN=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-portmaster-root
RESET=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-reset
LAUNCH=$ROOT/package/system/portmaster/portmaster-launch
OVERLAY=$ROOT/package/system/portmaster

fail() {
	echo "portmaster-prepare: $*" >&2
	exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

python3 - "$work/seed.zip" << 'PY'
import json
import sys
import zipfile

seed = sys.argv[1]
hardware = """
    ('miyoo rk3566 355 v10*', 'miyoo-flip'),
    "Anbernic RG353 M/V/P": {"device": "rg353m"},
"""
platform = "    'rocknix':   PlatformROCKNIX,\n"
theme = {
    "#info": {"name": "Default Theme", "default-scheme": "Light Mode"},
    "#schemes": {
        "Darkest Mode": {
            "#pallet": {
                "background": [0, 0, 0, 255],
                "list_text": [255, 255, 255, 255],
                "list_selected": [153, 180, 255, 255],
                "list_unselectable": [200, 0, 0, 255],
                "selection-fill": [50, 80, 155],
            }
        }
    },
}
pylibs = zipfile.ZipFile(seed + ".pylibs", "w")
pylibs.writestr("pylibs/harbourmaster/hardware.py", hardware)
pylibs.writestr("pylibs/harbourmaster/platform.py", platform)
pylibs.writestr("pylibs/default_theme/theme.json", json.dumps(theme))
pylibs.close()
outer = zipfile.ZipFile(seed, "w")
outer.writestr("PortMaster/pugwash", "seed-pugwash\n")
outer.writestr("PortMaster/harbourmaster", "seed-harbour\n")
outer.writestr("PortMaster/gamecontrollerdb.txt", "db\n")
outer.write(seed + ".pylibs", "PortMaster/pylibs.zip")
love = zipfile.ZipInfo("PortMaster/runtimes/love_11.5/love.aarch64")
love.external_attr = 0o100644 << 16
outer.writestr(love, b"love")
outer.writestr("PortMaster/libs/.keep", "")
outer.close()
PY

storage=$work/storage
sd2=$work/sd2
mkdir -p "$storage" "$sd2" "$work/opt/system/Tools" "$work/cfg"
ln -sfn "$work/run/PortMaster" "$work/opt/system/Tools/PortMaster"
printf '%s\n' "$storage" "$sd2" > "$work/libraries"
printf '%s\n' "/dev/fake $sd2 fake rw 0 0" > "$work/mounts"

overlay=$work/overlay
mkdir -p "$overlay"
ln -sfn "$OVERLAY/control.txt" "$overlay/control.txt"
ln -sfn "$OVERLAY/mod_Zlyme.txt" "$overlay/mod_Zlyme.txt"
ln -sfn "$OVERLAY/patch-hardware.py" "$overlay/patch-hardware.py"
ln -sfn "$OVERLAY/zlyme-theme/inject-scheme.py" "$overlay/inject-scheme.py"
ln -sfn "$OVERLAY/zlyme-theme/select-scheme.py" "$overlay/select-scheme.py"
export ZLYME_PM_SEED=$work/seed.zip
export ZLYME_PM_OVERLAY=$overlay
export ZLYME_PM_RUN=$work/run
export ZLYME_PM_ROOT_BIN=$ROOTBIN
export ZLYME_PM_STORAGE=$storage
export ZLYME_PM_FLAG=$work/flag
export ZLYME_LIBRARIES_FILE=$work/libraries
export ZLYME_PM_MOUNTS=$work/mounts
export ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh
export ZLYME_CFG=$work/cfg
export ZLYME_PM_MIN_FREE_KB=1
export ZLYME_PM_NO_SLEEP=1

"$ROOTBIN" set "$storage"
"$PREPARE"
live=$storage/Roms/.portmaster/PortMaster
test -f "$live/pugwash"
test -d "$live/pylibs/harbourmaster"
test ! -f "$live/pylibs.zip"
test -d "$live/libs"
test ! -L "$live/libs"
test -d "$live/runtimes"
test ! -L "$live/runtimes"
test -f "$live/runtimes/love_11.5/love.aarch64"
test -x "$live/runtimes/love_11.5/love.aarch64"
grep -q 'export CFW_NAME=Zlyme' "$live/control.txt"
grep -q 'mod_Zlyme' "$live/mod_Zlyme.txt" || test -f "$live/mod_Zlyme.txt"
grep -q 'Miyoo Flip' "$live/pylibs/harbourmaster/hardware.py"
grep -q "class PlatformZlyme(PlatformBase):" "$live/pylibs/harbourmaster/platform.py"
grep -q "'zlyme':     PlatformZlyme," "$live/pylibs/harbourmaster/platform.py"
if grep -q "'zlyme':     PlatformROCKNIX," "$live/pylibs/harbourmaster/platform.py"; then
	fail "fresh tree still maps zlyme to ROCKNIX"
fi
python3 - "$live/pylibs/default_theme/theme.json" << 'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data["#info"]["default-scheme"] == "Zlyme"
assert data["#schemes"]["Zlyme"]["#pallet"]["list_selected"][:3] == [252, 156, 20]
PY
test "$(readlink "$work/run/PortMaster")" = "$live"
test -f "$work/opt/system/Tools/PortMaster/pugwash"
test -f "$work/cfg/PortMaster/control.txt"
grep -q 'export CFW_NAME=Zlyme' "$work/cfg/PortMaster/control.txt"

# Repeat prepare keeps a newer upstream file and user runtime bytes.
printf '%s\n' 'newer-pugwash' > "$live/pugwash"
printf '%s\n' 'user-runtime' > "$live/libs/user-runtime.squashfs"
"$PREPARE"
grep -q 'newer-pugwash' "$live/pugwash"
grep -q 'user-runtime' "$live/libs/user-runtime.squashfs"
grep -q 'export CFW_NAME=Zlyme' "$live/control.txt"

# Direct port path: empty /run still resolves through the same prepare.
rm -rf "$work/run"
"$PREPARE"
test -f "$work/opt/system/Tools/PortMaster/libs/user-runtime.squashfs"
test -f "$work/opt/system/Tools/PortMaster/runtimes/love_11.5/love.aarch64"
test ! -e "$work/run/libs"

# A real directory or file at the runtime path is replaced by the link.
# It must not be used as the live tree, and the live files stay put.
rm -f "$work/run/PortMaster"
mkdir -p "$work/run/PortMaster"
printf '%s\n' 'decoy' > "$work/run/PortMaster/pugwash"
"$PREPARE"
test -L "$work/run/PortMaster"
test "$(readlink "$work/run/PortMaster")" = "$live"
grep -q 'newer-pugwash' "$work/run/PortMaster/pugwash"
test ! -d "$work/run/PortMaster/PortMaster"
rm -f "$work/run/PortMaster"
printf '%s\n' 'stale-file' > "$work/run/PortMaster"
"$PREPARE"
test -L "$work/run/PortMaster"
test "$(readlink "$work/run/PortMaster")" = "$live"
grep -q 'newer-pugwash' "$live/pugwash"

# Selected SD2 does not use the OS card.
"$ROOTBIN" set "$sd2"
"$PREPARE"
sdlive=$sd2/Roms/.portmaster/PortMaster
test -f "$sdlive/pugwash"
test ! -f "$sd2/Roms/.portmaster/../.portmaster" || true
test "$(readlink "$work/run/PortMaster")" = "$sdlive"
test -d "$sdlive/libs"
# The storage install is left where it was. This prepare did not replace it.
grep -q 'newer-pugwash' "$live/pugwash"

# A single selected engine, but each game uses its own library.
# Exercise the real PAK, resolver, root helper and prepare. Only the
# privileged bind/cleanup and unrelated BIOS/save setup are mocked.
usb="$work/usb disk"
mkdir -p "$usb" "$storage/Roms/Ports (PORTS)" "$sd2/Roms/Ports (PORTS)" \
	"$usb/Roms/Ports (PORTS)" "$sd2/Roms/ports"
printf '%s\n' "$storage" "$sd2" "$usb" > "$work/libraries"
usb_mount=$(printf '%s' "$usb" | sed 's/ /\\040/g')
printf '/dev/fake %s fake rw 0 0\n' "$sd2" "$usb_mount" > "$work/mounts"
export ZLYME_TEST_LIBRARY=$ROOT/package/system/zlyme-session/zlyme-library.sh
export ZLYME_TEST_BIND=$work/bind.log
export ZLYME_TEST_LAUNCHED=$work/port-launched
export ZLYME_TEST_UNBIND=$work/unbind.log
export ZLYME_PM_PREPARE=$PREPARE
export ZLYME_LIBRARY_SH=$work/port-library.sh
export ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh
cat > "$ZLYME_LIBRARY_SH" << 'EOF'
. "$ZLYME_TEST_LIBRARY"
zlyme_library_for() {
	library=$(zlyme_library_root "$1")
	export library
}
zlyme_ports_unbind() { printf 'u\n' >> "$ZLYME_TEST_UNBIND"; }
mkdir() {
	case "$*" in
		"-p /roms"|"-p /roms/ports") return 0 ;;
		*) command mkdir "$@" ;;
	esac
}
mount() {
	[ "$#" -eq 3 ] && [ "$1" = --bind ] && [ "$3" = /roms/ports ] || return 1
	[ "${ZLYME_TEST_BIND_FAIL:-0}" = 0 ] || return 1
	printf '%s\n' "$2" > "$ZLYME_TEST_BIND"
}
EOF
pak=$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh
cat > "$work/port.sh" << 'EOF'
#!/bin/sh
set -eu
test "$HM_TOOLS_DIR" = "$ZLYME_TEST_ENGINE/Roms/.portmaster"
test "$HM_PORTS_DIR" = "$ZLYME_TEST_GAME_DIR"
test "$HM_SCRIPTS_DIR" = "$ZLYME_TEST_GAME_DIR"
test "$controlfolder" = /opt/system/Tools/PortMaster
test "$(cat "$ZLYME_TEST_BIND")" = "$ZLYME_TEST_GAME_DIR"
test "$(readlink "$ZLYME_PM_RUN/PortMaster")" = "$HM_TOOLS_DIR/PortMaster"
: > "$ZLYME_TEST_LAUNCHED"
EOF
for dir in "$storage/Roms/Ports (PORTS)" "$sd2/Roms/Ports (PORTS)" \
	"$usb/Roms/Ports (PORTS)" "$sd2/Roms/ports"; do
	cp "$work/port.sh" "$dir/fixture.sh"
done
for engine in "$storage" "$sd2" "$usb"; do
	"$ROOTBIN" set "$engine"
	hm=$("$ROOTBIN" export)
	eval "$hm"
	test "$HM_TOOLS_DIR" = "$engine/Roms/.portmaster"
	test "$HM_PORTS_DIR" = "$engine/Roms/Ports (PORTS)"
	test "$HM_SCRIPTS_DIR" = "$HM_PORTS_DIR"
	for dir in "$storage/Roms/Ports (PORTS)" "$sd2/Roms/Ports (PORTS)" \
		"$usb/Roms/Ports (PORTS)" "$sd2/Roms/ports"; do
		rm -f "$ZLYME_TEST_BIND" "$ZLYME_TEST_LAUNCHED"
		: > "$ZLYME_TEST_UNBIND"
		ZLYME_TEST_ENGINE="$engine" ZLYME_TEST_GAME_DIR="$dir" \
			sh "$pak" "$dir/fixture.sh"
		test -f "$ZLYME_TEST_LAUNCHED"
		test "$(wc -l < "$ZLYME_TEST_UNBIND" | tr -d ' ')" = 2
	done
done
# Switching did not delete or merge the other engines.
grep -q 'newer-pugwash' "$live/pugwash"
test -f "$sdlive/pugwash"
test -f "$usb/Roms/.portmaster/PortMaster/pugwash"

# A failed selected-root export must not be masked by an empty eval.
rm -f "$ZLYME_TEST_BIND" "$ZLYME_TEST_LAUNCHED"
if ZLYME_PM_PREPARE=/bin/true ZLYME_PM_ROOT_BIN=/bin/false \
	sh "$pak" "$storage/Roms/Ports (PORTS)/fixture.sh"; then
	fail "failed root export launched a port"
fi
test ! -e "$ZLYME_TEST_BIND"
test ! -e "$ZLYME_TEST_LAUNCHED"

# Refuse stale library entries and failed binds, even when a file remains.
"$ROOTBIN" set "$storage"
printf '/dev/fake %s fake rw 0 0\n' "$sd2" > "$work/mounts"
if sh "$pak" "$usb/Roms/Ports (PORTS)/fixture.sh"; then
	fail "unmounted game library launched"
fi
test ! -e "$ZLYME_TEST_BIND"
test ! -e "$ZLYME_TEST_LAUNCHED"
if ZLYME_TEST_BIND_FAIL=1 sh "$pak" "$sd2/Roms/Ports (PORTS)/fixture.sh"; then
	fail "failed bind launched a port"
fi
test ! -e "$ZLYME_TEST_LAUNCHED"

# A selected engine that is absent must not fall back to another engine.
"$ROOTBIN" set "$sd2"
: > "$work/mounts"
if sh "$pak" "$storage/Roms/Ports (PORTS)/fixture.sh"; then
	fail "missing selected engine launched a port"
fi
test ! -e "$ZLYME_TEST_LAUNCHED"
test ! -e "$ZLYME_TEST_BIND"
grep -q 'newer-pugwash' "$live/pugwash"
# Restore the original fixture state for the remainder of this test.
printf '/dev/fake %s fake rw 0 0\n' "$sd2" > "$work/mounts"
printf '%s\n' "$storage" "$sd2" > "$work/libraries"
"$ROOTBIN" set "$sd2"
unset HM_TOOLS_DIR HM_PORTS_DIR HM_SCRIPTS_DIR ZLYME_LIBRARY_SH ZLYME_PM_PREPARE
unset ZLYME_TEST_LIBRARY ZLYME_TEST_BIND ZLYME_TEST_LAUNCHED
echo "portmaster cross-library launch matrix ok"

# The mountpoint directory remains. The card is not in the registry.
test -d "$sd2"
printf '%s\n' "$storage" > "$work/libraries"
if "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "missing disk prepared a tree"
fi
grep -q 'not inserted' "$work/err"
test ! -s "$work/out"
grep -q 'newer-pugwash' "$live/pugwash"
test ! -d "$storage/Roms/.portmaster/PortMaster.missing" 

# Obsolete engines are ignored. They are not copied and not deleted.
mkdir -p "$storage/PortMaster/libs" \
	"$storage/Roms/Ports (PORTS)/PortMaster/libs" \
	"$storage/Roms/Ports (PORTS)/PortMaster/config"
printf '%s\n' 'old-storage-runtime' > "$storage/PortMaster/libs/old.squashfs"
printf '%s\n' 'old-ports-runtime' > "$storage/Roms/Ports (PORTS)/PortMaster/libs/ports.squashfs"
printf '%s\n' '{"name":"not-imported"}' > "$storage/Roms/Ports (PORTS)/PortMaster/config/runtimes.json"
printf '%s\n' 'NOT-ZLYME-CONTROL' > "$storage/Roms/Ports (PORTS)/PortMaster/control.txt"
"$ROOTBIN" set "$storage"
"$PREPARE"
test ! -e "$live/libs/old.squashfs"
test ! -e "$live/libs/ports.squashfs"
test ! -e "$live/config/runtimes.json"
grep -q 'export CFW_NAME=Zlyme' "$live/control.txt"
grep -q 'old-storage-runtime' "$storage/PortMaster/libs/old.squashfs"
grep -q 'old-ports-runtime' "$storage/Roms/Ports (PORTS)/PortMaster/libs/ports.squashfs"
grep -q 'NOT-ZLYME-CONTROL' "$storage/Roms/Ports (PORTS)/PortMaster/control.txt"

# A structurally invalid live tree is replaced from the seed.
# The previous bytes are not merged in.
printf '%s\n' 'do-not-keep' > "$live/libs/do-not-keep.squashfs"
rm -f "$live/pugwash"
"$PREPARE"
grep -q 'seed-pugwash' "$live/pugwash"
test ! -e "$live/libs/do-not-keep.squashfs"
test ! -d "$storage/Roms/.portmaster/.pm-old."*
test ! -d "$storage/Roms/.portmaster/.pm-stage."*

# A failed replacement leaves the invalid tree in place.
rm -f "$live/pugwash"
printf '%s\n' 'still-here' > "$live/libs/still-here.squashfs"
if ZLYME_PM_SEED=$work/bad.zip "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "corrupt seed replaced an invalid tree"
fi
# bad.zip does not exist yet; the missing seed must not publish.
grep -q 'seed is missing' "$work/err"
test ! -e "$live/pugwash"
grep -q 'still-here' "$live/libs/still-here.squashfs"
printf '%s\n' 'not a zip' > "$work/bad.zip"
if ZLYME_PM_SEED=$work/bad.zip "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "corrupt seed replaced an invalid tree"
fi
grep -q 'could not be installed' "$work/err"
test ! -e "$live/pugwash"
grep -q 'still-here' "$live/libs/still-here.squashfs"
test ! -d "$storage/Roms/.portmaster/.pm-stage."*
export ZLYME_PM_SEED=$work/seed.zip
"$PREPARE"
grep -q 'seed-pugwash' "$live/pugwash"
test ! -e "$live/libs/still-here.squashfs"

# A symlinked live path is not followed or merged. The link target stays.
linked=$work/linked-engine
mkdir -p "$linked"
printf '%s\n' 'linked-engine' > "$linked/keep"
rm -rf "$live"
ln -s "$linked" "$live"
"$PREPARE"
test -d "$live"
test ! -L "$live"
grep -q 'seed-pugwash' "$live/pugwash"
grep -q 'linked-engine' "$linked/keep"
test ! -e "$live/keep"

# A theme the user actually selected is left alone.
python3 - "$live/config/config.json" << 'PY'
import json, sys
json.dump({"theme": "Synth", "theme-scheme": "Night"}, open(sys.argv[1], "w"))
PY
"$PREPARE"
python3 - "$live/config/config.json" << 'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
assert cfg.get("theme") == "Synth", cfg
assert cfg.get("theme-scheme") == "Night", cfg
PY
test ! -e "$live/themes/Zlyme"

# Reset removes the application and keeps a port.
mkdir -p "$storage/Roms/Ports (PORTS)/fixture" "$work/cfg/portmaster-home"
printf '%s\n' '#!/bin/sh' > "$storage/Roms/Ports (PORTS)/fixture/Fixture.sh"
printf '%s\n' 'home' > "$work/cfg/portmaster-home/keep"
printf '%s\n' 'wifi' > "$work/cfg/wpa_supplicant.conf"
ZLYME_RESET_ROOT=$work \
ZLYME_PM_STORAGE=$storage \
ZLYME_PM_FLAG=$work/flag \
ZLYME_LIBRARIES_FILE=$work/libraries \
ZLYME_PM_ROOT_BIN=$ROOTBIN \
ZLYME_CFG=$work/cfg \
	"$RESET" portmaster
test ! -e "$live"
test ! -e "$work/cfg/PortMaster"
test ! -e "$work/cfg/portmaster-home"
grep -q '#!/bin/sh' "$storage/Roms/Ports (PORTS)/fixture/Fixture.sh"
grep -q 'old-storage-runtime' "$storage/PortMaster/libs/old.squashfs"
grep -q 'old-ports-runtime' "$storage/Roms/Ports (PORTS)/PortMaster/libs/ports.squashfs"
grep -q wifi "$work/cfg/wpa_supplicant.conf"

# The next prepare installs the seed again.
"$PREPARE"
test -f "$live/pugwash"
grep -q 'seed-pugwash' "$live/pugwash"
grep -q '#!/bin/sh' "$storage/Roms/Ports (PORTS)/fixture/Fixture.sh"

# A corrupt seed does not publish a live tree.
bad=$work/badstorage
mkdir -p "$bad"
printf '%s\n' "$bad" >> "$work/libraries"
printf '%s\n' "/dev/fake $bad fake rw 0 0" >> "$work/mounts"
"$ROOTBIN" set "$bad"
printf '%s\n' 'not a zip' > "$work/bad.zip"
ZLYME_PM_SEED=$work/bad.zip "$PREPARE" >"$work/out" 2>"$work/err" && fail "corrupt seed succeeded"
grep -q 'could not be installed' "$work/err"
test ! -e "$bad/Roms/.portmaster/PortMaster"
test ! -d "$bad/Roms/.portmaster/.pm-stage."* 

# Not enough space does not publish.
ZLYME_PM_SEED=$work/seed.zip ZLYME_PM_MIN_FREE_KB=999999999 \
	"$PREPARE" >"$work/out" 2>"$work/err" && fail "tiny filesystem succeeded"
grep -q 'Not enough free space' "$work/err"
test ! -e "$bad/Roms/.portmaster/PortMaster"

# Integration refresh, then a tree whose hardware patch cannot apply.
"$ROOTBIN" set "$storage"
export ZLYME_PM_MIN_FREE_KB=1
export ZLYME_PM_SEED=$work/seed.zip
"$PREPARE"
printf '%s\n' 'upstream-control' > "$live/control.txt"
printf '%s\n' 'keep-runtime' > "$live/libs/keep.squashfs"
python3 - "$live/pylibs/default_theme/theme.json" << 'PY'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
data["#info"]["default-scheme"] = "Light Mode"
data["#schemes"].pop("Zlyme", None)
json.dump(data, open(p, "w"))
PY
python3 - "$live/pylibs/harbourmaster/hardware.py" << 'PY'
import sys
open(sys.argv[1], "w").write(
    "    ('miyoo rk3566 355 v10*', 'miyoo-flip'),\n"
    '    "Anbernic RG353 M/V/P": {"device": "rg353m"},\n'
)
open(sys.argv[1].rsplit("/", 1)[0] + "/platform.py", "w").write(
    "    'rocknix':   PlatformROCKNIX,\n"
)
PY
"$PREPARE"
grep -q 'export CFW_NAME=Zlyme' "$live/control.txt"
grep -q 'Miyoo Flip' "$live/pylibs/harbourmaster/hardware.py"
grep -q 'keep-runtime' "$live/libs/keep.squashfs"
python3 - "$live/pylibs/default_theme/theme.json" << 'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert "Zlyme" in data["#schemes"]
PY

# A live tree that still maps zlyme to PlatformROCKNIX is migrated.
# User runtimes stay.
python3 - "$live/pylibs/harbourmaster/platform.py" << 'PY'
import sys
open(sys.argv[1], "w").write(
    "class PlatformBase():\n"
    "    pass\n"
    "\n"
    "class PlatformROCKNIX(PlatformJELOS):\n"
    "    ES_NAME = 'weston'\n"
    "\n"
    "HM_PLATFORMS = {\n"
    "    'rocknix':   PlatformROCKNIX,\n"
    "    'zlyme':     PlatformROCKNIX,\n"
    "}\n"
)
PY
"$PREPARE"
python3 - "$live/pylibs/harbourmaster/platform.py" "$live/libs/keep.squashfs" << 'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text()
assert "class PlatformBase" in text
assert text.index("class PlatformBase") < text.index("class PlatformZlyme(PlatformBase):")
assert text.index("class PlatformZlyme(PlatformBase):") < text.index("HM_PLATFORMS")
assert "'zlyme':     PlatformZlyme," in text
assert "'zlyme':     PlatformROCKNIX," not in text
assert "ES_NAME = 'weston'" in text
assert pathlib.Path(sys.argv[2]).read_text() == "keep-runtime\n"
PY
cp -f "$live/pylibs/harbourmaster/platform.py" "$work/good-platform.py"

# A PlatformZlyme that subclasses JELOS is rejected and the live file stays.
python3 - "$live/pylibs/harbourmaster/platform.py" << 'PY'
import sys
open(sys.argv[1], "w").write(
    "class PlatformZlyme(PlatformJELOS):\n"
    "    pass\n"
    "\n"
    "HM_PLATFORMS = {\n"
    "    'rocknix':   PlatformROCKNIX,\n"
    "    'zlyme':     PlatformZlyme,\n"
    "}\n"
)
PY
if "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "JELOS subclass was accepted"
fi
grep -q 'could not be applied' "$work/err"
grep -q 'class PlatformZlyme(PlatformJELOS):' "$live/pylibs/harbourmaster/platform.py"

# A missing platform.py does not replace the other live files.
rm -f "$live/pylibs/harbourmaster/platform.py"
saved_hw=$(sha256sum "$live/pylibs/harbourmaster/hardware.py")
if "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "missing platform.py was accepted"
fi
grep -q 'could not be applied' "$work/err"
test ! -e "$live/pylibs/harbourmaster/platform.py"
test "$(sha256sum "$live/pylibs/harbourmaster/hardware.py")" = "$saved_hw"
grep -q 'keep-runtime' "$live/libs/keep.squashfs"
cp -f "$work/good-platform.py" "$live/pylibs/harbourmaster/platform.py"

# A second prepare of an unchanged tree does not rewrite integration files.
hw=$live/pylibs/harbourmaster/hardware.py
plat=$live/pylibs/harbourmaster/platform.py
theme=$live/pylibs/default_theme/theme.json
mod=$live/mod_Zlyme.txt
cfgjson=$live/config/config.json
cfgcontrol=$work/cfg/PortMaster/control.txt
printf '%s\n' 'catalogue-bytes' > "$live/config/runtimes.json"
printf '%s\n' 'runtime-bytes' > "$live/runtimes/runtime-bytes.bin"
before=$(sha256sum "$live/config/runtimes.json" "$live/runtimes/runtime-bytes.bin" "$live/libs/keep.squashfs")
stamp() { stat -c %y "$1"; }
s_hw=$(stamp "$hw")
s_plat=$(stamp "$plat")
s_theme=$(stamp "$theme")
s_control=$(stamp "$live/control.txt")
s_mod=$(stamp "$mod")
s_cfg=$(stamp "$cfgjson")
s_cfgcontrol=$(stamp "$cfgcontrol")
sleep 1
"$PREPARE"
test "$(stamp "$hw")" = "$s_hw"
test "$(stamp "$plat")" = "$s_plat"
test "$(stamp "$theme")" = "$s_theme"
test "$(stamp "$live/control.txt")" = "$s_control"
test "$(stamp "$mod")" = "$s_mod"
test "$(stamp "$cfgjson")" = "$s_cfg"
test "$(stamp "$cfgcontrol")" = "$s_cfgcontrol"
after=$(sha256sum "$live/config/runtimes.json" "$live/runtimes/runtime-bytes.bin" "$live/libs/keep.squashfs")
test "$before" = "$after"

# A renamed ROCKNIX anchor must fail before any other live file is replaced.
saved_plat=$(cat "$plat")
saved_hw=$(sha256sum "$hw")
saved_theme=$(sha256sum "$theme")
saved_control=$(sha256sum "$live/control.txt")
saved_mod=$(sha256sum "$mod")
s_hw=$(stamp "$hw")
s_theme=$(stamp "$theme")
s_control=$(stamp "$live/control.txt")
s_mod=$(stamp "$mod")
s_cfg=$(stamp "$cfgjson")
python3 - "$plat" << 'PY'
import sys
path = sys.argv[1]
text = open(path).read().replace("'rocknix'", "'renamed'")
text = text.replace("'zlyme'", "'not-zlyme'")
open(path, "w").write(text)
PY
if "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "missing platform anchor was accepted"
fi
grep -q 'could not be applied' "$work/err"
grep -q "'renamed'" "$plat"
grep -q "'not-zlyme'" "$plat"
test "$(sha256sum "$hw")" = "$saved_hw"
test "$(sha256sum "$theme")" = "$saved_theme"
test "$(sha256sum "$live/control.txt")" = "$saved_control"
test "$(sha256sum "$mod")" = "$saved_mod"
test "$(stamp "$hw")" = "$s_hw"
test "$(stamp "$theme")" = "$s_theme"
test "$(stamp "$live/control.txt")" = "$s_control"
test "$(stamp "$mod")" = "$s_mod"
test "$(stamp "$cfgjson")" = "$s_cfg"
printf '%s\n' "$saved_plat" > "$plat"

# A theme that cannot take the Zlyme scheme does not publish the other files.
saved_theme_body=$(cat "$theme")
s_hw=$(stamp "$hw")
saved_hw=$(sha256sum "$hw")
python3 - "$theme" << 'PY'
import json, sys
json.dump({"#info": {"name": "broken"}, "#schemes": {}}, open(sys.argv[1], "w"))
PY
if "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "incompatible theme was accepted"
fi
grep -q 'could not be applied' "$work/err"
test "$(sha256sum "$hw")" = "$saved_hw"
test "$(stamp "$hw")" = "$s_hw"
python3 - "$theme" << 'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert "Zlyme" not in data.get("#schemes", {})
PY
printf '%s\n' "$saved_theme_body" > "$theme"
# The user-selected scheme from earlier in this file was replaced when the
# tree was reinstalled. Set it again and prove a later prepare keeps it.
python3 - "$cfgjson" << 'PY'
import json, sys
json.dump({"theme": "Synth", "theme-scheme": "Night"}, open(sys.argv[1], "w"))
PY
"$PREPARE"
python3 - "$cfgjson" << 'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
assert cfg.get("theme") == "Synth", cfg
assert cfg.get("theme-scheme") == "Night", cfg
PY

printf '%s\n' 'not-hardware' > "$live/pylibs/harbourmaster/hardware.py"
if "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "incompatible hardware was accepted"
fi
grep -q 'could not be applied' "$work/err"
grep -q 'not-hardware' "$live/pylibs/harbourmaster/hardware.py"
grep -q 'keep-runtime' "$live/libs/keep.squashfs"

# Upstream restart: the flag survives until the wrapper has prepared again.
printf '%s\n' 'seed-pugwash' > "$live/pugwash"
# Restore a patchable tree so prepare can succeed inside the launcher.
"$ROOTBIN" set "$storage"
python3 - "$live/pylibs/harbourmaster/hardware.py" << 'PY'
import sys
open(sys.argv[1], "w").write(
    "    ('miyoo rk3566 355 v10*', 'miyoo-flip'),\n"
    '    "Anbernic RG353 M/V/P": {"device": "rg353m"},\n'
)
PY
cat > "$work/pugwash-fake" << EOF
#!/bin/sh
if [ ! -f "$work/saw-reboot" ]; then
	: > "$work/saw-reboot"
	: > .pugwash-reboot
	exit 0
fi
: > "$work/second-start"
exit 0
EOF
chmod 0755 "$work/pugwash-fake"
cat > "$work/prepare-count" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/prepare.log"
exec "$PREPARE" "\$@"
EOF
chmod 0755 "$work/prepare-count"
: > "$work/prepare.log"
ZLYME_PM_PREPARE=$work/prepare-count \
ZLYME_PM_PUGWASH=$work/pugwash-fake \
	"$LAUNCH"
test -f "$work/second-start"
test ! -f "$live/.pugwash-reboot"
test "$(wc -l < "$work/prepare.log")" -ge 2

# An explicit missing disk does not reset the other card.
mkdir -p "$sd2"
printf '%s\n' "$storage" "$sd2" > "$work/libraries"
"$ROOTBIN" set "$sd2"
test -d "$sd2"
printf '%s\n' "$storage" > "$work/libraries"
if ZLYME_RESET_ROOT=$work \
	ZLYME_PM_STORAGE=$storage \
	ZLYME_PM_FLAG=$work/flag \
	ZLYME_LIBRARIES_FILE=$work/libraries \
	ZLYME_PM_ROOT_BIN=$ROOTBIN \
	ZLYME_CFG=$work/cfg \
	"$RESET" portmaster >"$work/out" 2>"$work/err"; then
	fail "missing disk was reset"
fi
grep -q 'not inserted' "$work/err"
test -f "$live/pugwash"

# BusyBox tar does not open .xz. Exercise expand_fonts with a real
# xz payload and with decompress/extract failures. Do not use tar's
# own compression detection.
command -v xz >/dev/null 2>&1 || fail "xz is required for the font regression"
fontfix=$work/fontfix
mkdir -p "$fontfix/src" "$fontfix/bin"
printf '%s\n' 'sentinel-font' > "$fontfix/src/NotoSansJP-Regular.ttf"
tar -C "$fontfix/src" -cf "$fontfix/fonts.tar" NotoSansJP-Regular.ttf
xz -c "$fontfix/fonts.tar" > "$fontfix/NotoSans.tar.xz"
rm -f "$fontfix/fonts.tar"

font_tree() {
	name=$1
	dir=$fontfix/$name
	rm -rf "$dir"
	mkdir -p "$dir/pylibs/resources"
	cp -f "$fontfix/NotoSans.tar.xz" "$dir/pylibs/resources/NotoSans.tar.xz"
	printf '%s\n' "$dir"
}

okdir=$(font_tree ok)
"$PREPARE" expand-fonts "$okdir"
test -f "$okdir/pylibs/resources/NotoSansJP-Regular.ttf"
grep -q 'sentinel-font' "$okdir/pylibs/resources/NotoSansJP-Regular.ttf"
test ! -f "$okdir/pylibs/resources/NotoSans.tar.xz"
test -f "$okdir/resources/NotoSansJP-Regular.ttf"
find "$okdir" -name '.fonts.*' | grep -q . && fail "temporary font tar was left behind"

cat > "$fontfix/bin/xz" << 'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$fontfix/bin/xz"
xzdir=$(font_tree xzfail)
if PATH="$fontfix/bin:$PATH" "$PREPARE" expand-fonts "$xzdir"; then
	fail "failed xz decompression continued"
fi
test -f "$xzdir/pylibs/resources/NotoSans.tar.xz"
test ! -f "$xzdir/pylibs/resources/NotoSansJP-Regular.ttf"
find "$xzdir" -name '.fonts.*' | grep -q . && fail "xz failure left a temporary tar"

cat > "$fontfix/bin/tar" << 'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$fontfix/bin/tar"
rm -f "$fontfix/bin/xz"
tardir=$(font_tree tarfail)
if PATH="$fontfix/bin:$PATH" "$PREPARE" expand-fonts "$tardir"; then
	fail "failed tar extraction continued"
fi
test -f "$tardir/pylibs/resources/NotoSans.tar.xz"
test ! -f "$tardir/pylibs/resources/NotoSansJP-Regular.ttf"
find "$tardir" -name '.fonts.*' | grep -q . && fail "tar failure left a temporary tar"

# Publish and rollback failures. A dedicated library keeps the storage
# tree used above intact.
pub=$work/publishlib
mkdir -p "$pub"
printf '%s\n' "$pub" >> "$work/libraries"
printf '%s\n' "/dev/fake $pub fake rw 0 0" >> "$work/mounts"
"$ROOTBIN" set "$pub"
"$PREPARE"
publive=$pub/Roms/.portmaster/PortMaster
test -f "$publive/pugwash"
find "$pub/Roms/.portmaster" -name '.pm-old.*' -print | grep -q . && fail "successful publish left a backup"
printf '%s\n' 'user-runtime-keep' > "$publive/libs/user.squashfs"
rm -f "$publive/pugwash"
if ZLYME_PM_FAIL_PUBLISH=1 "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "injected publish failure was ignored"
fi
grep -q 'could not be installed' "$work/err"
if grep -q 'remains at' "$work/err"; then
	fail "successful rollback reported a preserved backup"
fi
grep -q 'user-runtime-keep' "$publive/libs/user.squashfs"
test ! -e "$publive/pugwash"
find "$pub/Roms/.portmaster" -name '.pm-old.*' -print | grep -q . && fail "successful rollback left a backup"
if ZLYME_PM_FAIL_PUBLISH=1 "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "repeated publish failure was ignored"
fi
grep -q 'user-runtime-keep' "$publive/libs/user.squashfs"
find "$pub/Roms/.portmaster" -name '.pm-old.*' -print | grep -q . && fail "repeated rollback left a backup"
if ZLYME_PM_FAIL_PUBLISH=1 ZLYME_PM_FAIL_ROLLBACK=1 "$PREPARE" >"$work/out" 2>"$work/err"; then
	fail "injected rollback failure was ignored"
fi
held=$(sed -n 's/.*previous installation remains at //p' "$work/err")
test -n "$held"
case "$held" in
	/*) ;;
	*) fail "preserved backup path is not absolute: $held" ;;
esac
test -d "$held"
grep -q 'user-runtime-keep' "$held/libs/user.squashfs"
test ! -e "$publive"
test ! -e "$publive/libs/user.squashfs"
find "$pub/Roms/.portmaster" -name '.pm-old.*' -print | grep -q . || fail "rollback failure deleted the backup"

echo "portmaster prepare ok"
