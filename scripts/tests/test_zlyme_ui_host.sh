#!/bin/sh
# Host execution of the same zlyme-ui shell the target package builds.
# Requires host SDL 3, SDL3_image, FreeType, a C++17 compiler, and cmake.
# It is not in the source CI image. No null decoder is used for visual evidence.
set -eu
mode=${1:-all}
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui host: $*" >&2; exit 1; }
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"
command -v timeout >/dev/null 2>&1 || fail "timeout is required"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p /tmp/zlyme-ui-visual
visual_dir=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
echo "zlyme-ui visual evidence: $visual_dir"
if [ "$mode" = --compile-only ]; then
	sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" "$work/zlyme-ui"
	echo "native modules compile and link ok"
	exit 0
fi
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"
image_pc=$ZLYME_UI_HOST_IMAGE_PC
[ -n "$image_pc" ] || fail "host SDL3_image is required; build the selected source into a host prefix (no sudo needed)"
command -v strings >/dev/null 2>&1 || fail "strings is required"
strings "$work/zlyme-ui" | grep -F 'ZLYME_UI_SCRIPT' >/dev/null || fail "host build omitted the script interpreter"
strings "$work/zlyme-ui" | grep -F 'script shell failed' >/dev/null || fail "host build omitted script shell execution"
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left /tmp/joypad.config'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_max=223'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_max=239'
printf '%s\n' 'x_zero=103'
printf '%s\n' 'y_zero=139'
printf '%s\n' 'active-left'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_saved_zero=103'
printf '%s\n' 'x_runtime_zero=103'
printf '%s\n' 'x_max=223'
printf '%s\n' 'x_source=saved'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_saved_zero=139'
printf '%s\n' 'y_runtime_zero=139'
printf '%s\n' 'y_max=239'
printf '%s\n' 'y_source=saved'
printf '%s\n' 'persistent-right /tmp/joypad_right.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-right'
printf '%s\n' 'x_min=17'
printf '%s\n' 'x_saved_zero=112'
printf '%s\n' 'x_runtime_zero=112'
printf '%s\n' 'x_max=203'
printf '%s\n' 'x_source=runtime'
printf '%s\n' 'y_min=49'
printf '%s\n' 'y_saved_zero=138'
printf '%s\n' 'y_runtime_zero=138'
printf '%s\n' 'y_max=226'
printf '%s\n' 'y_source=runtime'
printf '%s\n' 'persistent-deadzone /tmp/deadzone.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-deadzone-left'
printf '%s\n' '8'
printf '%s\n' 'active-deadzone-right'
printf '%s\n' '8'
EOF
chmod +x "$work/zlyme-audio" "$work/zlyme-brightness" "$work/zlyme-input" "$work/zlyme-gamepad-cal"
printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"
: > "$work/about-helpers.log"
for tool in zlyme-wifi zlyme-ssh-auth zlyme-samba-auth zlyme-syncthing-gui busybox; do
	cat > "$work/$tool" <<EOF
#!/bin/sh
printf '%s %s\n' "$tool" "\$*" >> "$work/about-helpers.log"
case "\$1" in
	link) printf 'wifi=disconnected\n' ;;
	status)
		if [ "$tool" = zlyme-wifi ]; then
			printf 'wifi=disconnected\nip_address=192.0.2.8\n'
		else
			printf 'empty\n'
		fi
		;;
	about) printf 'gui-user\n(set)\n' ;;
	*)
		if [ "$tool" = busybox ]; then
			printf 'BusyBox v0.0.0\n'
		fi
		;;
esac
exit 0
EOF
	chmod 0755 "$work/$tool"
done
# The first fake still prints a show record for any verb. Later controller
# graphics tests install a dispatcher that answers sticks and deadzone.
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/frame.png" >"$work/out" 2>"$work/err"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=pad \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/pad.png" >"$work/pad.out" 2>"$work/pad.err"
grep -q 'screen status volume=40 brightness=5' "$work/pad.err" || fail "pad input did not open status"
grep -q 'screen library' "$work/err" || fail "the system list was not shown"
grep -q 'screen status volume=40 brightness=5' "$work/err" || fail "status was not shown ($(cat "$work/err"))"
[ -s "$work/frame.png" ] || fail "screenshot was not written"
if grep -E '^(zlyme-wifi status|busybox |zlyme-ssh-auth |zlyme-samba-auth |zlyme-syncthing-gui )' \
	"$work/about-helpers.log" >/dev/null
then
	fail "About helpers ran before the About page opened ($(cat "$work/about-helpers.log"))"
fi
mkdir -p "$work/card/Roms/A}}{{ (GB)" "$work/other/Roms/A}}{{ (GB)"
printf 'fixture\n' > "$work/card/Roms/A}}{{ (GB)/a}}{{b.gb"
printf 'other\n' > "$work/other/Roms/A}}{{ (GB)/a}}{{b.gb"
printf 'no\n' > "$work/card/Roms/A}}{{ (GB)/note.txt"
printf 'no\n' > "$work/card/Roms/A}}{{ (GB)/.hidden.gb"
printf '%s\n' "$work/card" "$work/other" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=library \
	ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_BIOS_GENERATION="$work/generation" \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/games.png" >"$work/lib.out" 2>"$work/lib.err"
grep -q 'screen library rows=1 row=0 window=0 painted=1' "$work/lib.err" || fail "library list was not painted ($(cat "$work/lib.err"))"
grep -q 'screen games rows=2 row=0 window=0 painted=2' "$work/lib.err" || fail "game list was not painted ($(cat "$work/lib.err"))"
mkdir -p "$work/wide/Roms/Game Boy (GB)"
i=0
while [ "$i" -lt 2000 ]; do
	printf 'x\n' > "$work/wide/Roms/Game Boy (GB)/g$(printf '%04d' "$i").gb"
	i=$((i + 1))
done
printf '%s\n' "$work/wide" > "$work/wide-libraries"
printf '%s\n' 2 > "$work/wide-gen"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=scroll \
	ZLYME_LIBRARIES_FILE="$work/wide-libraries" \
	ZLYME_BIOS_GENERATION="$work/wide-gen" \
	timeout 20 "$work/zlyme-ui" --shell --demo >"$work/wide.out" 2>"$work/wide.err"
grep -q 'screen games rows=2000 row=30 window=24 painted=7' "$work/wide.err" || fail "large list was not bounded ($(tail -n 5 "$work/wide.err"))"
grep -q 'shell exit status 0' "$work/lib.err" || fail "library demo did not exit"
[ -s "$work/games.png" ] || fail "games screenshot was not written"
cp "$work/games.png" "$visual_dir/smoke-games.png"
cp "$work/frame.png" "$visual_dir/status.png"

token=0123456789abcdef0123456789abcdef
printf '%s\n' "$token" > "$work/token"
mkdir -p "$work/paks/GB.pak" "$work/paks/PICO.pak" "$work/cores" "$work/user-cores"
printf '%s\n' '#!/bin/sh' 'exec ra-run -L "$CORES_PATH/${EMU_EXE}_libretro.so" "$1"' > "$work/paks/GB.pak/launch.sh"
cp "$work/paks/GB.pak/launch.sh" "$work/paks/PICO.pak/launch.sh"
chmod 0755 "$work/paks/GB.pak/launch.sh" "$work/paks/PICO.pak/launch.sh"
: > "$work/cores/gambatte_libretro.so"
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = getSystemVolume ]; then
	sleep 0.4
	printf '%s\n' 40
	exit 0
fi
if [ "$1" = setSystemVolume ]; then
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
if [ "$1" = get ] && [ "$2" = ssh ]; then
	exit 1
fi
if [ "$1" = get ] && [ "$2" = syncthing ]; then
	printf '%s\n' on
	exit 0
fi
if [ "$1" = get ]; then
	printf '%s\n' off
	exit 0
fi
if [ "$1" = set ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-ctl"
runtime=$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh

run_script() {
	name=$1
	card=$2
	libs=$3
	gen=$4
	vol=$5
	script=$6
	input=$7
	shift 7
	if [ "${1:-}" = --usb-transfer ]; then
		set -- setsid --wait "$work/zlyme-ui" --shell "$@"
	else
		set -- "$work/zlyme-ui" --shell "$@"
	fi
	rm -f "$work/next" "$work/next.meta"
	PATH="$work:$PATH" \
		ZLYME_OSD_FILE="$work/osd" \
		ZLYME_STICK_OUT="${ZLYME_STICK_OUT:-$work/stick-out}" \
		ZLYME_UI_TOOL_ROOT="$work" \
		ZLYME_SYSTEMS_DIR="${ZLYME_UI_SYSTEMS:-$ROOT/package/system/zlyme-systems}" \
		ZLYME_UI_PREFS="${ZLYME_UI_PREFS:-$work/prefs-unused.tsv}" \
		ZLYME_UI_RECENTS="${ZLYME_UI_RECENTS:-$work/recents-unused.tsv}" \
		ZLYME_EXEC_CONFIRMED="${ZLYME_EXEC_CONFIRMED:-$work/no-exec-receipt}" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_APPEARANCE="$work/appearance.tsv" \
		ZLYME_UI_INSTALLED_THEMES="$work/themes" \
		ZLYME_ARTBOOK_DIR="${ZLYME_ARTBOOK_DIR:-$work/artbook}" \
		ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
		ZLYME_UI_INPUT="$input" \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_UI_PLAYLIST_HOLD="${ZLYME_UI_PLAYLIST_HOLD:-}" \
		ZLYME_LIBRARIES_FILE="$libs" \
		ZLYME_BIOS_GENERATION="$gen" \
		ZLYME_LIBRARY_VOLUMES="$vol" \
		ZLYME_PICO_LIBRARIES="$libs" \
		ZLYME_EMU_PAK_ROOT="$work/paks" \
		ZLYME_RA_SYSTEM_CORES="$work/cores" \
		ZLYME_RA_USER_CORES="$work/user-cores" \
		ZLYME_PICO_RUNTIME="$work/pico-runtime.sh" \
		ZLYME_UI_LAUNCH_TOKEN="$token" \
		ZLYME_UI_POWER_DIR="${ZLYME_UI_POWER_DIR:-}" \
		ZLYME_UI_LAUNCH_TOKEN_FILE="$work/token" \
		ZLYME_UI_CLOCK="${ZLYME_UI_CLOCK:-}" \
		ZLYME_UI_STATUS_INTERVAL_MS="${ZLYME_UI_STATUS_INTERVAL_MS:-}" \
		ZLYME_UI_BACKUP_TIMEOUT_MS="${ZLYME_UI_BACKUP_TIMEOUT_MS:-}" \
		ZLYME_LAUNCH_FILE="$work/next" \
		ZLYME_BOOTCFG_FILE="$work/bootcfg.snap" \
		CARD="$card" GEN="$gen" VOL="$vol" LIBS="$libs" RUNTIME="$runtime" \
		timeout --foreground 40 "$@" >"$work/$name.out" 2>"$work/$name.err" && rc=0 || rc=$?
	if [ "$rc" -ne 0 ]; then
		cp "$work/$name.err" /tmp/zlyme-host-last.err
		fail "$name exit $rc ($(tail -n 30 "$work/$name.err"))"
	fi
}

printf '%s\t%s\n' "$work/card" uuid-about > "$work/about-vol"
cat > "$work/about-open.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=ready
quit
EOF
: > "$work/about-helpers.log"
run_script about-open "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-open.txt" key
grep -q '^zlyme-wifi status' "$work/about-helpers.log" || fail "About did not read Wi-Fi status"
grep -q '^busybox' "$work/about-helpers.log" || fail "About did not read BusyBox"
grep -q '^zlyme-ssh-auth status' "$work/about-helpers.log" || fail "About did not read SSH password presence"
grep -q '^zlyme-samba-auth status' "$work/about-helpers.log" || fail "About did not read Samba password presence"
grep -q '^zlyme-syncthing-gui about' "$work/about-helpers.log" || fail "About did not read Syncthing account presence"

# Leaving About while a helper is still running must not stall the frame thread.
for tool in zlyme-wifi zlyme-ssh-auth zlyme-samba-auth zlyme-syncthing-gui busybox; do
	cat > "$work/$tool" <<EOF
#!/bin/sh
printf '%s %s\n' "$tool" "\$*" >> "$work/about-helpers.log"
sleep 2
exit 1
EOF
	chmod 0755 "$work/$tool"
done
cat > "$work/about-leave.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=loading
key back
wait screen=settings focus=content
key confirm
wait screen=about about=loading
key back
wait screen=settings focus=content
quit
EOF
: > "$work/about-helpers.log"
run_script about-leave "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-leave.txt" key

# A failed helper becomes ready without hanging the page.
cat > "$work/about-unavailable.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=ready
quit
EOF
run_script about-unavailable "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-unavailable.txt" key

mkdir -p "$work/about-scroll"
cat > "$work/about-scroll.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=ready row=0 window=0
markup $visual_dir/about-top.rml
boxes $visual_dir/about-top.boxes
shot $visual_dir/about-top.png
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
wait screen=about row=11 window=6
markup $visual_dir/about-bottom.rml
boxes $visual_dir/about-bottom.boxes
shot $visual_dir/about-bottom.png
key back
wait screen=settings focus=content row=5 window=0
markup $visual_dir/settings-after-about.rml
boxes $visual_dir/settings-after-about.boxes
shot $visual_dir/settings-after-about.png
quit
EOF
run_script about-scroll "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-scroll.txt" key
grep -F 'Version' "$visual_dir/about-top.rml" >/dev/null || fail "About top did not render Version"
if grep -F 'Syncthing password' "$visual_dir/about-top.rml" >/dev/null; then
	fail "About top already rendered the last row"
fi
grep -F 'Syncthing password' "$visual_dir/about-bottom.rml" >/dev/null || fail "About bottom did not render the last row"
if grep -F '>Version<' "$visual_dir/about-bottom.rml" >/dev/null; then
	fail "About bottom still rendered the first row"
fi
grep -F 'Network' "$visual_dir/settings-after-about.rml" >/dev/null || fail "Settings after About did not render Network"
grep -F '>About<' "$visual_dir/settings-after-about.rml" >/dev/null || fail "Settings after About did not render About"
python3 - "$visual_dir/about-bottom.boxes" "$visual_dir/about-bottom.png" "$visual_dir/about-top.boxes" << 'PY'
import sys
from pathlib import Path

def load(path):
    boxes = {}
    for line in Path(path).read_text().splitlines():
        parts = line.split()
        if len(parts) == 5:
            boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes

def inside(inner, outer):
    return (inner[0] >= outer[0] and inner[1] >= outer[1] and
            inner[0] + inner[2] <= outer[0] + outer[2] and
            inner[1] + inner[3] <= outer[1] + outer[3])

bottom = load(sys.argv[1])
top = load(sys.argv[3])
page = bottom.get("about")
body = bottom.get("about-body")
help_box = bottom.get("help-0")
if page is None or body is None:
    raise SystemExit("About page boxes missing")
if help_box is None:
    raise SystemExit("About bottom help is missing")
rows = [bottom[name] for name in bottom if name.startswith("value-row-")]
if len(rows) != 6:
    raise SystemExit("About bottom did not keep six visible rows")
last = max(rows, key=lambda box: box[1])
if not inside(last, page) or last[1] + last[3] > body[1] + body[3]:
    raise SystemExit("About last visible row is outside the page viewport")
if not inside(help_box, page):
    raise SystemExit("About help is outside the page viewport")
top_rows = [top[name] for name in top if name.startswith("value-row-")]
if len(top_rows) != 6:
    raise SystemExit("About top did not keep six visible rows")
print("about-bottom", last, "help", help_box, "page", page)
PY
python3 - "$visual_dir/settings-after-about.boxes" "$visual_dir/settings-after-about.png" << 'PY'
import sys
from pathlib import Path

def load(path):
    boxes = {}
    for line in Path(path).read_text().splitlines():
        parts = line.split()
        if len(parts) == 5:
            boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes

def inside(inner, outer):
    return (inner[0] >= outer[0] and inner[1] >= outer[1] and
            inner[0] + inner[2] <= outer[0] + outer[2] and
            inner[1] + inner[3] <= outer[1] + outer[3])

boxes = load(sys.argv[1])
page = boxes.get("settings")
help_box = boxes.get("help-0")
if page is None:
    raise SystemExit("Settings page box missing after About")
if help_box is None:
    raise SystemExit("Settings help is missing after About")
rows = [boxes[name] for name in boxes if name.startswith("row-")]
if len(rows) != 6:
    raise SystemExit("Settings after About did not keep six visible rows")
last = max(rows, key=lambda box: box[1])
if not inside(last, page):
    raise SystemExit("Settings last row is outside the page viewport")
if not inside(help_box, page):
    raise SystemExit("Settings help is outside the page viewport")
print("settings-after-about", last, "help", help_box, "page", page)
PY

assert_no_launch() {
	label=$1
	if [ -e "$work/next" ] || [ -e "$work/next.meta" ]; then
		fail "$label left a launch file ($(cat "$work/next" 2>/dev/null); $(cat "$work/next.meta" 2>/dev/null))"
	fi
}
assert_launch() {
	label=$1
	rom=$2
	[ -s "$work/next" ] || fail "$label wrote no launch record"
	[ -s "$work/next.meta" ] || fail "$label wrote no launch metadata"
	grep -F 'ZLYME1' "$work/next" >/dev/null || fail "$label record is not ZLYME1 ($(cat "$work/next"))"
	grep -F "$rom" "$work/next" >/dev/null || fail "$label record names another game ($(cat "$work/next"))"
	grep -F "$rom" "$work/next.meta" >/dev/null || fail "$label metadata names another game ($(cat "$work/next.meta"))"
}

feature_batch() {
	f=$work/features
	mkdir -p "$f/SD1/Roms/Game Boy (GB)" "$f/SD2/Roms/Game Boy (GB)" "$work/themes"
	cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/tide" "$work/themes/tide"
	cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor" "$work/themes/harbor"
	printf '%s\n' "$f/SD1" "$f/SD2" > "$f/libs"
	printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
	printf '1\n' > "$f/gen"
	touch "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" "$f/SD1/Roms/Game Boy (GB)/Élan.gb" \
		"$f/SD2/Roms/Game Boy (GB)/Élan.gb"
	cat > "$f/games" << EOF
wait screen=library ready=1
wait theme=default
shot $visual_dir/feature-default.png
pad aux
wait picker=keyboard
pad right
pad right
pad right
pad right
pad confirm
pad aux
wait screen=search searchcount=2
boxes $visual_dir/feature-search.boxes
pad down
wait row=1
pad search
wait screen=details held=0
pad back
wait screen=search row=1
pad back
wait screen=library row=0
pad confirm
wait screen=games ready=1 row=0
pad aux
wait picker=keyboard
pad confirm
pad aux
wait screen=search
pad aux
wait picker=alphabet
pad right
pad right
pad right
pad right
pad confirm
wait screen=search picker=none
pad back
wait screen=games
pad back
wait screen=library
pad left
pad down
pad down
wait screen=settings focus=rail
pad right
pad down
pad down
pad confirm
wait screen=appearance
pad right
pad confirm
wait theme=harbor
shot $visual_dir/feature-harbor.png
boxes $visual_dir/feature-harbor.boxes
pad right
pad confirm
wait theme=tide
shot $visual_dir/feature-tide.png
pad back
wait screen=settings row=2
quit
EOF
	# Keep this visual baseline independent of Art Book fixtures created earlier
	# by the full suite. The black-background assertion below stays unchanged.
	mkdir -p "$f/empty-artbook"
	ZLYME_ARTBOOK_DIR="$f/empty-artbook" \
		run_script features-games "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/games" pad
	grep -F 'ident=Roms/Game Boy (GB)/Élan.gb@uuid-b' "$work/features-games.err" >/dev/null ||
		fail "search did not open Details for the matching second card"
	python3 - "$visual_dir" <<'PY'
from pathlib import Path
from PIL import Image
import sys
root = Path(sys.argv[1])
def bg(name):
    return Image.open(root / name).convert("RGB").getpixel((631, 329))
assert bg("feature-default.png") == (0, 0, 0), bg("feature-default.png")
assert bg("feature-tide.png") == (9, 23, 27), bg("feature-tide.png")
assert bg("feature-harbor.png") == (13, 20, 28), bg("feature-harbor.png")
harbor = {line[0]: tuple(map(int, line[1:])) for line in
          map(str.split, (root / "feature-harbor.boxes").read_text().splitlines()) if len(line) == 5}
assert harbor["rail"][0] > harbor["stage"][0], harbor
boxes = {line[0]: tuple(map(int, line[1:])) for line in
         map(str.split, (root / "feature-search.boxes").read_text().splitlines()) if len(line) == 5}
for row in range(2):
    _, y, _, h = boxes[f"search-row-{row}"]
    _, name_y, _, name_h = boxes[f"search-name-{row}"]
    _, source_y, _, source_h = boxes[f"search-source-{row}"]
    assert y <= name_y < name_y + name_h <= source_y < source_y + source_h <= y + h
PY
	mv "$work/themes/tide" "$work/tide-outside"
	ln -s "$work/tide-outside" "$work/themes/tide"
	printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/fallback"
	run_script features-fallback "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/fallback" key
	grep -q tide "$work/appearance.tsv" || fail "fallback overwrote the saved theme"

	cat > "$work/zlyme-wifi" <<'EOF'
#!/bin/sh
case "$1" in
link) printf 'wifi=%s\n' "$(cat "$0.link")" ;;
country) printf 'IT\n' ;;
profiles) printf 'network id / ssid / bssid / flags\n7\tHome\tany\t\n' ;;
scan-details) printf 'bssid / frequency / signal level / flags / ssid\n00:11:22:33:44:55\t2412\t-42\t[WPA2]\tLocal\n' ;;
status)
	printf 'wpa_state=COMPLETED\n'
	printf 'id=7\n'
	printf 'ssid=%s\n' "$(cat "$0.ssid" 2>/dev/null || echo Home)" ;;
reconnect)
	[ "$2" = 7 ] && [ "$3" = Home ] || exit 1
	printf 'connected\n' > "$0.link"
	printf 'Home\n' > "$0.ssid" ;;
connect-psk)
	[ "$2" = Local ] || exit 1
	IFS= read -r psk
	[ "$psk" = aaaaaaaa ] || exit 1
	printf '%s\n' "$psk" > "$0.psk-seen"
	printf 'connected\n' > "$0.link"
	printf 'Local\n' > "$0.ssid" ;;
connect)
	[ "$2" = OpenNet ] || exit 1
	printf 'connected\n' > "$0.link"
	printf 'OpenNet\n' > "$0.ssid" ;;
disconnect) printf 'disconnected\n' > "$0.link" ;;
*) exit 1 ;;
esac
EOF
	printf 'disconnected\n' > "$work/zlyme-wifi.link"
	cat > "$work/zlyme-audio" <<'EOF'
#!/bin/sh
case "$1" in
get) [ ! -f "$0.no-get" ] && cat "$0.pref" ;;
status) printf 'sink: codec\nstate: available\n' ;;
list) printf 'codec\tSpeaker\nhdmi\tHDMI (unavailable: no output)\n' ;;
set)
	printf '%s\n' "$2" >> "$0.writes"
	[ "$2" = codec ] || exit 1
	printf 'codec\n' > "$0.pref" ;;
*) exit 1 ;;
esac
EOF
	printf 'auto\n' > "$work/zlyme-audio.pref"
	chmod +x "$work/zlyme-audio" "$work/zlyme-wifi"
	cat > "$f/settings" <<EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings row=0
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi networks
key down
key down
key down
key confirm
wait settings-result=verified
key back
wait settings=Network
key back
wait screen=settings row=0
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Audio
key down
key right
key confirm
wait settings-result=verified
key right
key confirm
wait settings-result=failed
shell touch "$work/zlyme-audio.no-get"
key confirm
wait settings-result=failed
quit
EOF
	run_script features-settings "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/settings" key
	grep -qx connected "$work/zlyme-wifi.link" || fail "saved profile was not associated"
	grep -qx codec "$work/zlyme-audio.pref" || fail "failed HDMI write did not retain the verified sink"
	[ "$(wc -l < "$work/zlyme-audio.writes")" -eq 2 ] || fail "unreadable sink preference still permitted a write"
	mkdir -p "$f/owner"
	cat > "$f/owner/wpa_cli" <<'EOF'
#!/bin/sh
shift 4
if [ "$1" = list_networks ]; then
	printf 'network id / ssid / bssid / flags\n7\t01\tany\t\n'
else
	printf '%s\n' "$*" > "$0.unexpected"
	exit 1
fi
EOF
	chmod +x "$f/owner/wpa_cli"
	# Production reconnect is the isolated fixture
	# scripts/tests/test_zlyme_wifi_reconnect.sh. This host UI suite
	# keeps the mock reconnect path and does not call the production helper.
	cat > "$work/zlyme-usb-transfer" <<'EOF'
#!/bin/sh
case "$1" in
status)
	state=$(cat "$0.state")
	printf 'state=%s\n' "$state"
	case "$state" in
	waiting) printf 'host=unbound\nresponder=running\n' ;;
	bound) printf 'host=configured\nresponder=running\n' ;;
	esac ;;
start-owned) printf 'waiting\n' > "$0.state" ;;
stop-owned)
	if [ -f "$0.failed" ]; then
		rm "$0.failed"
		exit 1
	fi
	# Stop verified the caller under its lock. An unrelated PAK can
	# start before the frontend's subsequent status sample.
	touch "$0.stopped"
	printf 'bound\n' > "$0.state" ;;
*) exit 1 ;;
esac
EOF
	chmod +x "$work/zlyme-usb-transfer"
	printf 'off\n' > "$work/zlyme-usb-transfer.state"
	touch "$work/zlyme-usb-transfer.failed"
	cat > "$f/usb" <<EOF
wait screen=usb usb=off
shot $visual_dir/usb-off.png
key confirm
wait usb=waiting
shell printf 'bound\n' > "$work/zlyme-usb-transfer.state"
wait usb=bound
key back
wait screen=usb usb=failed
key back
wait usb=off
EOF
	run_script features-usb "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/usb" key --usb-transfer
	[ -f "$visual_dir/usb-off.png" ] || fail "USB Transfer did not capture the Games-style screen"
	[ -f "$work/zlyme-usb-transfer.stopped" ] || fail "USB tool returned before verified Stop"
	grep -qx bound "$work/zlyme-usb-transfer.state" || fail "USB tool disturbed the next owner's transfer"
	# Malformed custom layout falls back without rewriting the saved theme.
	mkdir -p "$work/themes/broken"
	cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/broken/"
	printf 'id=broken\nname=Broken\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/broken/theme.manifest"
	printf '<rml><body><div id="shell"></div></body></rml>\n' > "$work/themes/broken/shell.rml"
	printf 'theme\tbroken\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
	printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/broken"
	run_script features-broken "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/broken" key
	grep -q broken "$work/appearance.tsv" || fail "malformed theme overwrote the saved preference"
	mkdir -p "$work/themes/commented"
	cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/commented/"
	printf 'id=commented\nname=Commented\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/commented/theme.manifest"
	python3 - "$work/themes/commented/shell.rml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text().replace('id="rail"', 'id="rail-x"', 1)
path.write_text("<!-- id=\"rail\" -->\n" + text)
PY
	printf 'theme\tcommented\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
	printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/commented"
	run_script features-commented "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/commented" key
	mkdir -p "$work/themes/escape"
	cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/escape/"
	printf 'id=escape\nname=Escape\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/escape/theme.manifest"
	python3 - "$work/themes/escape/shell.rml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
path.write_text(path.read_text().replace('src="rail-games.png"', 'src="/storage/.config/wpa_supplicant.conf"', 1))
PY
	printf 'theme\tescape\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
	printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/escape"
	run_script features-escape "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/escape" key
	mkdir -p "$work/themes/dupid"
	cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/dupid/"
	printf 'id=dupid\nname=Dup\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/dupid/theme.manifest"
	python3 - "$work/themes/dupid/shell.rml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
path.write_text(path.read_text().replace('id="stage"', 'id="rail"', 1))
PY
	printf 'theme\tdupid\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
	printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/dupid"
	run_script features-dupid "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/dupid" key
	mkdir -p "$work/themes/cssabs"
	cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/cssabs/"
	printf 'id=cssabs\nname=CssAbs\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/cssabs/theme.manifest"
	printf '\nbody { background-image: url(/etc/passwd); }\n' >> "$work/themes/cssabs/shell.rcss"
	printf 'theme\tcssabs\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
	printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/cssabs"
	run_script features-cssabs "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/cssabs" key

	# Favorites use the existing collection file and keep the ROM.
	cat > "$f/favorite" <<EOF
wait screen=library ready=1
key confirm
wait screen=games
key search
wait screen=details
key aux
wait screen=details
key back
key back
wait screen=library
quit
EOF
	run_script features-favorite "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/favorite" key
	grep -F 'Roms/Game Boy (GB)/0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
		fail "favorite was not written to the library collection"
	[ -f "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" ] || fail "favorite write removed the ROM"
	rm -f "$f/SD1/Collections/Favorites.txt"
	cat > "$f/fav-swap" <<EOF
wait screen=library ready=1
key confirm
wait screen=games
key search
wait screen=details
shell printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL"
key aux
wait picker=confirm
quit
EOF
	run_script features-fav-swap "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/fav-swap" key
	[ ! -f "$f/SD1/Collections/Favorites.txt" ] ||
		fail "a replaced volume still wrote a favorite"
	printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"

	# Confirm rechecks the stored line, including an absolute path, and fails closed on edit.
	printf '%s\n' "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" > "$f/SD1/Collections/Favorites.txt"
	cat > "$f/unfav" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm
key confirm
wait picker=none
quit
EOF
	run_script features-unfav "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav" key
	grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" &&
		fail "absolute favorite line was not removed"
	[ -f "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" ] || fail "favorite removal deleted the ROM"
	printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' 'Roms/Game Boy (GB)/Élan.gb' > "$f/SD1/Collections/Favorites.txt"
	cat > "$f/unfav-edit" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm
shell printf '%s\n' 'Roms/Game Boy (GB)/Élan.gb' > "\$CARD/Collections/Favorites.txt"
key confirm
wait picker=confirm
quit
EOF
	run_script features-unfav-edit "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-edit" key
	grep -qx 'Roms/Game Boy (GB)/Élan.gb' "$f/SD1/Collections/Favorites.txt" ||
		fail "an edited favorite line was removed"
	printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' > "$f/SD1/Collections/Favorites.txt"
	cat > "$f/unfav-vol" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm
shell printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL"
key confirm
wait picker=confirm
quit
EOF
	run_script features-unfav-vol "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-vol" key
	grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
		fail "a replaced volume still removed the favorite"
	printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
	printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' 'Roms/Game Boy (GB)/Élan.gb' > "$f/SD1/Collections/Favorites.txt"
	hold=$f/collection-hold
	rm -f "$hold"
	cat > "$f/unfav-race" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm
shell ( while [ ! -f "\$ZLYME_UI_COLLECTION_HOLD" ]; do sleep 0.05; done; printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' 'Roms/Game Boy (GB)/Élan.gb' 'missing-keep.bin' > "\$CARD/Collections/Favorites.txt"; rm -f "\$ZLYME_UI_COLLECTION_HOLD" ) &
key confirm
wait picker=confirm
quit
EOF
	HOLD=$hold ZLYME_UI_COLLECTION_HOLD=$hold \
		run_script features-unfav-race "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-race" key
	grep -qx 'missing-keep.bin' "$f/SD1/Collections/Favorites.txt" ||
		fail "an unrelated collection edit was overwritten"
	grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
		fail "a concurrent collection edit removed the selected line"
	printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' > "$f/SD1/Collections/Favorites.txt"
	hold=$f/collection-vol-hold
	rm -f "$hold"
	cat > "$f/unfav-vol-race" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm
shell ( while [ ! -f "\$ZLYME_UI_COLLECTION_HOLD" ]; do sleep 0.05; done; printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL"; rm -f "\$ZLYME_UI_COLLECTION_HOLD" ) &
key confirm
wait picker=confirm
quit
EOF
	HOLD=$hold ZLYME_UI_COLLECTION_HOLD=$hold \
		run_script features-unfav-vol-race "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-vol-race" key
	grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
		fail "a volume change during publication still removed the favorite"
	printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
	chmod 555 "$f/SD1/Collections"
	cat > "$f/unfav-fail" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm
key confirm
wait picker=confirm
quit
EOF
	run_script features-unfav-fail "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-fail" key
	chmod 755 "$f/SD1/Collections"
	grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
		fail "a failed favorite publication removed the line"

	# Search context survives a launch return when the catalog identity still matches.
	printf 'query=elan\nrow=1\nlibrary=%s\nrelative=Roms/Game Boy (GB)/Élan.gb\nvolume=uuid-b\norigin_screen=2\norigin_row=-1\norigin_focus=1\norigin_system=0\norigin_place=2\norigin_tag=GB\norigin_held=1\n' "$f/SD2" > "$work/ui-search"
	printf 'library=%s\nrelative=Roms/Game Boy (GB)/Élan.gb\nvolume=uuid-b\ntag=GB\n' "$f/SD2" > "$work/ui-return"
	cat > "$f/restore" <<EOF
wait screen=search searchcount=2 row=1
key back
wait screen=games row=-1 held=1
quit
EOF
	ZLYME_UI_SESSION=1 ZLYME_UI_RETURN="$work/ui-return" ZLYME_UI_SEARCH="$work/ui-search" \
		run_script features-restore "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/restore" key

	# New secured network: passphrase travels on stdin, never argv.
	cat > "$work/zlyme-bluetooth" <<'EOF'
#!/bin/sh
case "$1" in
status) printf 'bluetooth=disconnected\n' ;;
paired) printf 'address\tconnected\tname\nAA:BB:CC:DD:EE:FF\tfalse\tPad\n' ;;
scan) printf 'address\tpaired\ttrusted\tconnected\tname\n11:22:33:44:55:66\tfalse\tfalse\tfalse\tHeadset\n' ;;
pair) [ "$2" = 11:22:33:44:55:66 ] || exit 1 ;;
connect|disconnect) exit 0 ;;
*) exit 1 ;;
esac
EOF
	chmod +x "$work/zlyme-bluetooth"
	printf 'disconnected\n' > "$work/zlyme-wifi.link"
	cat > "$f/join" <<EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings row=0
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi networks
wait settings-result=read
key down
key down
key confirm
wait settings-result=verified
key down
key down
key down
key down
key down
key confirm
wait picker=keyboard
key confirm
key confirm
key confirm
key confirm
key confirm
key confirm
key confirm
key confirm
key down
key down
key down
key down
key right
key right
key right
key right
key right
key right
key right
key confirm
wait settings-result=verified
key back
wait settings=Network
key down
key confirm
wait settings=Bluetooth
key down
key down
key confirm
wait settings-result=verified
quit
EOF
	run_script features-join "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/join" key
	grep -qx aaaaaaaa "$work/zlyme-wifi.psk-seen" || fail "secured join did not read the passphrase from stdin"
	grep -q aaaaaaaa "$work/features-join.err" && fail "passphrase leaked into the shell log"

	# Native Overlays uses zlyme-overlays, not minui-list or minui-presenter.
	mkdir -p "$work/ov-raw/GB/480p/Author" "$f/SD1/Roms/Game Boy (GB)"
	printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"}]}' > "$work/ov-tree.json"
	python3 - "$work/ov-raw/GB/480p/Author/Vanilla.png" <<'PY'
import struct, zlib, sys
def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
ihdr = struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(b'\x00\xff\x00\x00')) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
PY
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$work/zlyme-overlays"
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$work/zlyme-overlay"
	chmod 0755 "$work/zlyme-overlays" "$work/zlyme-overlay"
	cat > "$f/overlays" <<EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key confirm
wait screen=overlays
wait overlays=ready
shot $visual_dir/overlays.png
key confirm
wait overlays=ready
key confirm
wait overlays=ready
key confirm
wait overlays=ready
key confirm
wait overlays=ready
key confirm
wait screen=tools
quit
EOF
	export ZLYME_OVERLAYS_TREE="$work/ov-tree.json"
	export ZLYME_OVERLAYS_RAW="$work/ov-raw"
	export ZLYME_OVERLAYS_CACHE="$work/ov-cache"
	export ZLYME_OVERLAY_BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay"
	export ZLYME_OVERLAY_DB="$work/ov.tsv"
	run_script features-overlays "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/overlays" key
	unset ZLYME_OVERLAYS_TREE ZLYME_OVERLAYS_RAW ZLYME_OVERLAYS_CACHE ZLYME_OVERLAY_BIN ZLYME_OVERLAY_DB
	[ -f "$f/SD1/Overlays/GB/Author_Vanilla.png" ] || fail "native Overlays did not install the fixture"
	grep -R minui-list "$work/features-overlays.err" && fail "native Overlays invoked minui-list"
	echo "feature batch: themes, Games, Settings and USB Transfer ok"
}

correction_batch() {
	mkdir -p "$work/corr-card/Roms/Game Boy (GB)" "$work/power-flags"
	printf 'a\n' > "$work/corr-card/Roms/Game Boy (GB)/alpha.gb"
	printf '%s\n' "$work/corr-card" > "$work/corr-libs"
	printf '%s\n' 1 > "$work/corr-gen"
	printf '%s\t%s\n' "$work/corr-card" uuid-corr > "$work/corr-vol"
	cat > "$work/power-nav.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick row=0 power=none
key down
key down
key down
key down
wait screen=quick row=7 power=none
key confirm
wait err=1 power=none
key confirm
wait err=0 power=none
key right
wait row=8
key confirm
wait power=ask-shutdown hint=Confirm
key back
wait power=none screen=quick row=8
key left
key right
key down
wait power=none
quit
EOF
	ZLYME_UI_POWER_DIR="$work/power-flags" \
		run_script power-nav "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/power-nav.txt" key
	[ ! -e "$work/power-flags/poweroff" ] || fail "navigation or Sleep armed shutdown"
	[ ! -e "$work/power-flags/reboot" ] || fail "navigation or Sleep armed reboot"
	[ ! -e /tmp/poweroff ] || fail "host test created /tmp/poweroff"
	[ ! -e /tmp/reboot ] || fail "host test created /tmp/reboot"
	cat > "$work/power-arm.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key down
key down
key down
key down
key right
wait row=8 power=none
key confirm
wait power=ask-shutdown
key confirm
EOF
	ZLYME_UI_POWER_DIR="$work/power-flags" \
		run_script power-arm "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/power-arm.txt" key
	[ -f "$work/power-flags/poweroff" ] || fail "confirmed shutdown did not arm the session flag"
	[ ! -e "$work/power-flags/reboot" ] || fail "shutdown also armed reboot"
	[ ! -L "$work/power-flags/poweroff" ] || fail "shutdown flag is a symlink"
	rm -f "$work/power-flags/poweroff"
	cat > "$work/power-reboot.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1
key menu
wait screen=quick
key down
key down
key down
key down
key right
key right
wait row=9
key confirm
wait power=ask-reboot
key left
wait power=none row=8
key right
wait row=9 power=none
key confirm
wait power=ask-reboot
key confirm
EOF
	ZLYME_UI_POWER_DIR="$work/power-flags" \
		run_script power-reboot "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/power-reboot.txt" key
	[ -f "$work/power-flags/reboot" ] || fail "confirmed reboot did not arm the session flag"
	[ ! -e "$work/power-flags/poweroff" ] || fail "reboot also armed shutdown"

	mkdir -p "$work/ov-raw/GB/480p/Author" "$work/ov-raw/GBA/480p/Author" "$work/corr-card/Roms/Game Boy (GB)"
	printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"},{"path":"GBA/480p/Author/Vanilla.png","type":"blob"}]}' > "$work/ov-tree.json"
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$work/zlyme-overlays.real"
	chmod 0755 "$work/zlyme-overlays.real"
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$work/zlyme-overlay"
	chmod 0755 "$work/zlyme-overlay"
	cat > "$work/zlyme-overlays" << EOF
#!/bin/sh
if [ "\$1" = list ]; then
	sleep 30 &
	child=\$!
	printf '%s\n' "\$child" > "$work/ov-sleep.pid"
	parent=\$\$
	(
		while kill -0 "\$parent" 2>/dev/null; do
			sleep 0.2
		done
		kill "\$child" 2>/dev/null || true
	) &
	wait "\$child"
	exit 0
fi
exec "$work/zlyme-overlays.real" "\$@"
EOF
	chmod 0755 "$work/zlyme-overlays"
	cat > "$work/ov-cancel.txt" << 'EOF'
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key confirm
wait screen=overlays
wait overlays=ready orow=0
key down
wait orow=1
key up
wait orow=0
key confirm
wait overlays=busy
key down
wait orow=1
key back
wait overlays=ready
key back
wait screen=tools
quit
EOF
	ZLYME_OVERLAYS_TREE="$work/ov-tree.json" \
	ZLYME_OVERLAYS_CACHE="$work/ov-cache" \
	ZLYME_OVERLAY_BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" \
		run_script ov-cancel "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/ov-cancel.txt" key
	if [ -f "$work/ov-sleep.pid" ]; then
		_sleep=$(cat "$work/ov-sleep.pid")
		if kill -0 "$_sleep" 2>/dev/null; then
			sleep 1
		fi
		if kill -0 "$_sleep" 2>/dev/null; then
			kill "$_sleep" 2>/dev/null || true
			fail "cancelled overlay list left a sleep running"
		fi
	fi
	rm -f "$work/zlyme-overlays"
	cp "$work/zlyme-overlays.real" "$work/zlyme-overlays"
	chmod 0755 "$work/zlyme-overlays"
	cat > "$work/ov-miss.txt" << 'EOF'
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key confirm
wait screen=overlays overlays=ready
key back
wait screen=tools
quit
EOF
	ZLYME_OVERLAYS_TREE="$work/missing-tree.json" \
	ZLYME_OVERLAYS_CACHE="$work/ov-cache-miss" \
		run_script ov-miss "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/ov-miss.txt" key
	echo "correction batch: power handoff and overlay cancel ok"
}

if [ "$mode" = --corrections ]; then
	correction_batch
	exit 0
fi

if [ "$mode" = --features ]; then
	feature_batch
	exit 0
fi

# A. Keyboard: a replaced card must not launch the game now sitting on the old row.
# Recovery and the later launch stay in that same process.
mkdir -p "$work/a-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/a-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/a-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/a-card" > "$work/a-libs"
printf '%s\n' 1 > "$work/a-gen"
printf '%s\t%s\n' "$work/a-card" uuid-a > "$work/a-vol"
cat > "$work/a-key.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key menu
wait screen=quick
shell rm -f "$CARD/Roms/Game Boy (GB)/alpha.gb" && printf '%s\t%s\n' "$CARD" uuid-b > "$VOL" && printf '%s\n' 2 > "$GEN"
wait serial>=2 ready=1
batch
key menu
key confirm
end
wait screen=details held=1
check-absent /dev/null
key back
wait screen=games held=1
key down
wait screen=games held=0 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
EOF
# check-absent uses the launch path substituted below.
sed "s#/dev/null#$work/next#" "$work/a-key.txt" > "$work/a-key-run.txt"
run_script a-key "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/a-key-run.txt" key
assert_launch "keyboard recovery" "beta.gb"
grep -F 'uuid-b' "$work/next.meta" >/dev/null || fail "deliberate launch kept the old volume ($(cat "$work/next.meta"))"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "deliberate launch recorded the removed game in the record"
grep -F 'alpha.gb' "$work/next.meta" >/dev/null && fail "deliberate launch recorded the removed game"

# A. The same close-and-confirm batch from the controller.
mkdir -p "$work/p-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/p-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/p-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/p-card" > "$work/p-libs"
printf '%s\n' 1 > "$work/p-gen"
printf '%s\t%s\n' "$work/p-card" uuid-p > "$work/p-vol"
sed "s#/dev/null#$work/next#; s/^key /pad /" "$work/a-key.txt" > "$work/a-pad.txt"
run_script a-pad "$work/p-card" "$work/p-libs" "$work/p-gen" "$work/p-vol" "$work/a-pad.txt" pad
assert_launch "pad recovery" "beta.gb"
grep -F 'uuid-b' "$work/next.meta" >/dev/null || fail "pad launch kept the old volume ($(cat "$work/next.meta"))"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "pad launch recorded the removed game in the record"
grep -F 'alpha.gb' "$work/next.meta" >/dev/null && fail "pad launch recorded the removed game"

# B. Repeated collection lines stay distinct, then a replacement volume does not confirm the old index.
mkdir -p "$work/c-card/Roms/Game Boy (GB)" "$work/c-card/Collections"
printf 'a\n' > "$work/c-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/c-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' 'Roms/Game Boy (GB)/alpha.gb' 'Roms/Game Boy (GB)/beta.gb' 'Roms/Game Boy (GB)/alpha.gb' > "$work/c-card/Collections/Mine.txt"
printf '%s\n' "$work/c-card" > "$work/c-libs"
printf '%s\n' 1 > "$work/c-gen"
printf '%s\t%s\n' "$work/c-card" uuid-c > "$work/c-vol"
cat > "$work/c-repeat.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1 row=0
key down
key down
wait screen=collection row=2
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
EOF
run_script c-repeat "$work/c-card" "$work/c-libs" "$work/c-gen" "$work/c-vol" "$work/c-repeat.txt" key
assert_launch "repeated collection entry" "alpha.gb"
grep -F 'beta.gb' "$work/next" >/dev/null && fail "the repeated entry launched beta in the record"
grep -F 'beta.gb' "$work/next.meta" >/dev/null && fail "the repeated entry launched beta"
cat > "$work/c-replace.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key search
wait screen=details held=0
shell printf '%s\n' 'Roms/Game Boy (GB)/beta.gb' > "\$CARD/Collections/Mine.txt" && printf '%s\t%s\n' "\$CARD" uuid-new > "\$VOL" && printf '%s\n' 2 > "\$GEN"
wait serial>=2 ready=1
key back
wait screen=collection
key confirm
check-absent $work/next
key down
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
EOF
run_script c-replace "$work/c-card" "$work/c-libs" "$work/c-gen" "$work/c-vol" "$work/c-replace.txt" key
assert_launch "collection confirm" "beta.gb"
grep -F 'uuid-new' "$work/next.meta" >/dev/null || fail "collection confirm kept the old volume"

# C. Pico probe: failure, retry, removal without a new generation, and an abandoned result.
mkdir -p "$work/pico-card/Roms/Pico-8 (PICO)" "$work/pico-card/Bios/PICO"
printf 'cart\n' > "$work/pico-card/Roms/Pico-8 (PICO)/cart.p8"
printf 'bin\n' > "$work/pico-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico-card" > "$work/pico-libs"
printf '%s\n' 1 > "$work/pico-gen"
printf '%s\t%s\n' "$work/pico-card" uuid-pico > "$work/pico-vol"
printf '%s\n' 'return 1' > "$work/pico-runtime.sh"
cat > "$work/pico-fail.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
check-absent $work/next
shell cp "\$RUNTIME" "\$ZLYME_PICO_RUNTIME" && printf '%s\n' bin > "\$CARD/Bios/PICO/pico8_64" && printf '%s\n' dat > "\$CARD/Bios/PICO/pico8.dat"
key confirm
wait probe=ready
key confirm
EOF
run_script pico-retry "$work/pico-card" "$work/pico-libs" "$work/pico-gen" "$work/pico-vol" "$work/pico-fail.txt" key
assert_launch "retried Pico launch" "cart.p8"
grep -F 'emulator=-' "$work/next.meta" >/dev/null || {
	cp "$work/pico-retry.err" /tmp/zlyme-pico-retry.err
	fail "a retried Pico launch did not use the fresh pair ($(cat "$work/next.meta" 2>/dev/null))"
}
cp "$runtime" "$work/pico-runtime.sh"
rm -f "$work/pico-card/Bios/PICO/pico8.dat" "$work/pico-card/Bios/PICO/pico8_64"
printf 'bin\n' > "$work/pico-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico-card/Bios/PICO/pico8.dat"
cat > "$work/pico-drop.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
key back
wait screen=games
shell rm -f "\$CARD/Bios/PICO/pico8_64" "\$CARD/Bios/PICO/pico8.dat"
key search
wait screen=details
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
check-absent $work/next
quit
EOF
run_script pico-drop "$work/pico-card" "$work/pico-libs" "$work/pico-gen" "$work/pico-vol" "$work/pico-drop.txt" key
if [ -e "$work/next" ] || [ -e "$work/next.meta" ]; then
	cp "$work/next.meta" /tmp/zlyme-pico-drop.meta 2>/dev/null || true
	cp "$work/pico-drop.err" /tmp/zlyme-pico-drop.err
	fail "an abandoned Pico result launched after the pair was removed ($(cat "$work/next" 2>/dev/null); $(cat "$work/next.meta" 2>/dev/null))"
fi

# Another game must not consume the result started for the first cart.
mkdir -p "$work/pico2-card/Roms/Pico-8 (PICO)" "$work/pico2-card/Bios/PICO"
printf 'a\n' > "$work/pico2-card/Roms/Pico-8 (PICO)/alpha.p8"
printf 'b\n' > "$work/pico2-card/Roms/Pico-8 (PICO)/beta.p8"
printf 'bin\n' > "$work/pico2-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico2-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico2-card" > "$work/pico2-libs"
printf '%s\n' 1 > "$work/pico2-gen"
printf '%s\t%s\n' "$work/pico2-card" uuid-pico2 > "$work/pico2-vol"
cp "$runtime" "$work/pico-runtime.sh"
cat > "$work/pico-other.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key back
wait screen=games
key down
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
EOF
run_script pico-other "$work/pico2-card" "$work/pico2-libs" "$work/pico2-gen" "$work/pico2-vol" "$work/pico-other.txt" key
assert_launch "other cart" "beta.p8"
grep -F 'alpha.p8' "$work/next" >/dev/null && fail "the other cart consumed alpha's result in the record"
grep -F 'alpha.p8' "$work/next.meta" >/dev/null && fail "the other cart consumed alpha's result"
grep -F 'emulator=-' "$work/next.meta" >/dev/null || fail "the other cart did not use native"

# A finished native result must not launch a different backend.
mkdir -p "$work/pico3-card/Roms/Pico-8 (PICO)" "$work/pico3-card/Bios/PICO"
printf 'cart\n' > "$work/pico3-card/Roms/Pico-8 (PICO)/cart.p8"
printf 'bin\n' > "$work/pico3-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico3-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico3-card" > "$work/pico3-libs"
printf '%s\n' 1 > "$work/pico3-gen"
printf '%s\t%s\n' "$work/pico3-card" uuid-pico3 > "$work/pico3-vol"
cat > "$work/pico-backend.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
shell printf '%s\n' core > "$work/user-cores/fake08_libretro.so"
key up
key up
key up
key up
key up
key right
key down
key down
key down
key down
key confirm
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
EOF
run_script pico-backend "$work/pico3-card" "$work/pico3-libs" "$work/pico3-gen" "$work/pico3-vol" "$work/pico-backend.txt" key
assert_launch "selected backend" "cart.p8"
grep -F 'emulator=fake08' "$work/next.meta" >/dev/null || fail "the selected backend did not launch ($(cat "$work/next.meta" 2>/dev/null))"
grep -F 'emulator=-' "$work/next.meta" >/dev/null && fail "the native result launched the other backend"

# D. Quick Menu: a press during the opening read, per-row results, a failed get, and return.
cat > "$work/quick.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key right
wait qresult=volume 40 readback qsaved=saved 40
key down
key down
key down
key confirm
wait qresult=readback failed qsaved=readback failed
key up
key up
key up
wait qresult=volume 40 readback qsaved=saved 40
key back
wait screen=games row=0
quit
EOF
run_script quick "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick.txt" key
grep -F ' qd=1 ' "$work/quick.err" >/dev/null || fail "a press during the opening read was not queued ($(tail -n 20 "$work/quick.err"))"
grep -F 'qline=volume 40 readback' "$work/quick.err" >/dev/null || fail "the volume row did not keep its result"
grep -F 'qline=readback failed' "$work/quick.err" >/dev/null || fail "a failed service read did not reach the screen"
grep -F 'screen games' "$work/quick.err" >/dev/null || fail "quick menu did not return to the game list"

# A catalog change while the rail has focus must not restore the old row number.
mkdir -p "$work/stale-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-card" > "$work/stale-libs"
printf '%s\n' 1 > "$work/stale-gen"
printf '%s\t%s\n' "$work/stale-card" uuid-stale > "$work/stale-vol"
cat > "$work/stale.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key down
wait row=1
key left
wait focus=rail screen=games
shell printf 'n\n' > "$CARD/Roms/Game Boy (GB)/aaa.gb" && printf '%s\n' 2 > "$GEN"
wait serial>=2 row=2
batch
key back
key confirm
end
EOF
run_script stale "$work/stale-card" "$work/stale-libs" "$work/stale-gen" "$work/stale-vol" "$work/stale.txt" key
assert_launch "stale row" "beta.gb"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "back from the rail launched the old row"
grep -F 'aaa.gb' "$work/next" >/dev/null && fail "back from the rail launched the inserted game"
sed 's/^key /pad /' "$work/stale.txt" > "$work/stale-pad.txt"
mkdir -p "$work/stale-pad-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-pad-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-pad-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-pad-card" > "$work/stale-pad-libs"
printf '%s\n' 1 > "$work/stale-pad-gen"
printf '%s\t%s\n' "$work/stale-pad-card" uuid-stale-pad > "$work/stale-pad-vol"
run_script stale-pad "$work/stale-pad-card" "$work/stale-pad-libs" "$work/stale-pad-gen" "$work/stale-pad-vol" "$work/stale-pad.txt" pad
assert_launch "stale row pad" "beta.gb"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "a pad back from the rail launched the old row"
mkdir -p "$work/stale-settings-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-settings-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-settings-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-settings-card" > "$work/stale-settings-libs"
printf '%s\n' 1 > "$work/stale-settings-gen"
printf '%s\t%s\n' "$work/stale-settings-card" uuid-stale-settings > "$work/stale-settings-vol"
cat > "$work/stale-settings.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key down
wait row=1
key left
wait focus=rail screen=games
key down
key down
wait screen=settings focus=rail
shell printf 'n\n' > "$CARD/Roms/Game Boy (GB)/aaa.gb" && printf '%s\n' 2 > "$GEN"
wait serial>=2
key up
key up
wait screen=games focus=rail
batch
key right
key confirm
end
EOF
run_script stale-settings "$work/stale-settings-card" "$work/stale-settings-libs" "$work/stale-settings-gen" "$work/stale-settings-vol" "$work/stale-settings.txt" key
assert_launch "stale settings" "beta.gb"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "returning from settings launched the old row"
sed 's/^key /pad /' "$work/stale-settings.txt" > "$work/stale-settings-pad.txt"
mkdir -p "$work/stale-settings-pad-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-settings-pad-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-settings-pad-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-settings-pad-card" > "$work/stale-settings-pad-libs"
printf '%s\n' 1 > "$work/stale-settings-pad-gen"
printf '%s\t%s\n' "$work/stale-settings-pad-card" uuid-stale-settings-pad > "$work/stale-settings-pad-vol"
run_script stale-settings-pad "$work/stale-settings-pad-card" "$work/stale-settings-pad-libs" "$work/stale-settings-pad-gen" "$work/stale-settings-pad-vol" "$work/stale-settings-pad.txt" pad
assert_launch "stale settings pad" "beta.gb"
cat > "$work/quick-leave.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key right
key back
wait screen=games
key menu
wait screen=quick
wait qresult=volume 40 readback qsaved=saved 40
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
key back
quit
EOF
run_script quick-leave "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-leave.txt" key
grep -F ' qd=1 ' "$work/quick-leave.err" >/dev/null || fail "the volume press was not kept while Quick was closed"
[ -e "$work/next" ] && fail "leaving Quick or confirming a power tile wrote a launch"
cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
if [ "$1" = enable ] || [ "$1" = disable ]; then
	: > "$0.toggled"
	exit 0
fi
if [ "$1" = link ]; then
	if [ -f "$0.toggled" ]; then
		printf 'wifi=off\n'
	else
		printf 'wifi=connected\n'
	fi
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-bluetooth" << 'EOF'
#!/bin/sh
if [ "$1" = enable ] || [ "$1" = disable ] || [ "$1" = adapter-on ] || [ "$1" = adapter-off ]; then
	: > "$0.toggled"
	exit 0
fi
if [ "$1" = status ]; then
	if [ -f "$0.toggled" ]; then
		printf 'bluetooth=disconnected\n'
	else
		printf 'bluetooth=connected\n'
	fi
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-wifi" "$work/zlyme-bluetooth"
cat > "$work/quick-radio.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key down
key down
wait row=2 qeffective=connected
key confirm
wait row=2 qeffective=off qsaved=saved off
key right
key confirm
wait row=3 qeffective=disconnected
key down
key right
wait row=6 qsaved=saved on qwifi=off
check-absent $work/next
quit
EOF
run_script quick-radio "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio.txt" key
grep -F 'qwifi=off' "$work/quick-radio.err" >/dev/null || fail "Wi-Fi off did not stay the live link result"
grep -F 'associated' "$work/quick-radio.err" >/dev/null && fail "a radio confirm stored an association word"
grep -F 'adapter unread' "$work/quick-radio.err" >/dev/null && fail "a radio confirm stored adapter unread"
sed 's/^key /pad /' "$work/quick.txt" > "$work/quick-pad.txt"
run_script quick-pad "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-pad.txt" pad
grep -F ' qd=1 ' "$work/quick-pad.err" >/dev/null || fail "a pad press during the opening read was not queued"
grep -F 'qline=readback failed' "$work/quick-pad.err" >/dev/null || fail "a pad press did not keep the failed service read"

# A confirm while an abandoned probe is still blocked must start another check, not a launch.
mkdir -p "$work/pico4-card/Roms/Pico-8 (PICO)" "$work/pico4-card/Bios/PICO"
printf 'cart\n' > "$work/pico4-card/Roms/Pico-8 (PICO)/cart.p8"
printf 'bin\n' > "$work/pico4-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico4-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico4-card" > "$work/pico4-libs"
printf '%s\n' 1 > "$work/pico4-gen"
printf '%s\t%s\n' "$work/pico4-card" uuid-pico4 > "$work/pico4-vol"
rm -f "$work/pico-gate" "$work/pico-release"
mkfifo "$work/pico-gate"
cat > "$work/pico-runtime.sh" << EOF
zlyme_pico_any() {
	if [ -f "$work/pico-release" ]; then
		return 0
	fi
	read -r _ < "$work/pico-gate" || return 2
	return 0
}
zlyme_pico_find() { return 0; }
EOF
cat > "$work/pico-overlap.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
wait probe=running
key back
wait screen=games probe=running
key search
wait screen=details held=0 probe=running
key down
key down
key down
key down
key down
key confirm
wait overlap>=1 probe=running
check-absent $work/next
shell : > "$work/pico-release" && printf '%s\n' go > "$work/pico-gate"
wait probe=ready
key confirm
EOF
run_script pico-overlap "$work/pico4-card" "$work/pico4-libs" "$work/pico4-gen" "$work/pico4-vol" "$work/pico-overlap.txt" key
grep -F ' run=1 ' "$work/pico-overlap.err" | grep -F ' ov=1 ' >/dev/null || fail "the replacement confirm was not taken while the probe was running"
assert_launch "abandoned probe retry" "cart.p8"
grep -F 'emulator=-' "$work/next.meta" >/dev/null || fail "a confirm during an abandoned probe did not launch ($(cat "$work/next.meta" 2>/dev/null))"

# Representative names and a generated, original image for real PNG decoding.
# The odd-name and selection fixtures above remain unchanged.
mkdir -p "$work/visual-card/Roms/Game Boy (GB)" \
	"$work/visual-card/Roms/Super Nintendo Entertainment System (SFC)" \
	/tmp/zlyme-ui-visual
printf 'x\n' > "$work/visual-card/Roms/Game Boy (GB)/Super Mario Land.gb"
printf 'x\n' > "$work/visual-card/Roms/Game Boy (GB)/Tetris.gb"
mkdir -p "$work/artbook"
python3 - "$work/artbook/(GB).png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
w, h = 640, 480
pixels = bytearray()
for y in range(h):
    pixels.append(0)
    pixels.extend((20, 40, 80) * w)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
mkdir -p "$work/visual-card/Roms/Game Boy (GB)/.media"
python3 - "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" <<'PY'
import struct
import sys
import zlib

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

# A synthetic geometric cover, not a copied ROM cover or firmware asset.
# The pane is 232x320, so a 116x320 cover has to letterbox.
w, h = 116, 320
pixels = bytearray()
for y in range(h):
    pixels.append(0)
    for x in range(w):
        color = (79, 81, 49)
        if (x - 154) ** 2 + (y - 66) ** 2 < 33 ** 2:
            color = (236, 177, 91)
        if y > min(70 + abs(x - 64) * 2, 96 + abs(x - 170) * 2):
            color = (24, 37, 49)
        pixels.extend(color)
with open(sys.argv[1], "wb") as out:
    out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) +
              chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b""))
PY
printf 'x\n' > "$work/visual-card/Roms/Super Nintendo Entertainment System (SFC)/Super Mario World.sfc"
mkdir -p /tmp/zlyme-ui-visual/fixture
cp "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" \
	/tmp/zlyme-ui-visual/fixture/super-mario-land.png
printf '%s\n' "$work/visual-card" > "$work/visual-libs"
printf '%s\n' 1 > "$work/visual-gen"
printf '%s\t%s\n' "$work/visual-card" uuid-visual > "$work/visual-vol"
cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
cat "\$0.out"
EOF
cat > "$work/zlyme-bluetooth" << EOF
#!/bin/sh
cat "\$0.out"
EOF
cat > "$work/zlyme-led" << EOF
#!/bin/sh
if [ -f "\$0.fail" ]; then
	exit 1
fi
cat "\$0.out"
EOF
chmod 0755 "$work/zlyme-wifi" "$work/zlyme-bluetooth" "$work/zlyme-led"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
cat > "$work/rail.txt" << EOF
wait screen=library focus=content row=0 stable=1 wifi=connected bt=disconnected bat=82 charge=0
shell printf 'wifi=off\\n' > "$work/zlyme-wifi.out"
shell printf 'bluetooth=unknown\\n' > "$work/zlyme-bluetooth.out"
shell printf 'capacity=10\\ncharging=1\\n' > "$work/zlyme-led.out"
wait screen=library focus=content row=0 stable=1 wifi=off bt=unknown bat=10 charge=1
check-absent $work/next
quit
EOF
# A failed battery command must not hide a valid radio reading.
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
: > "$work/zlyme-led.fail"
cat > "$work/rail-fail.txt" << EOF
wait wifi=connected bt=disconnected bat=unknown charge=unknown
quit
EOF
ZLYME_UI_STATUS_INTERVAL_MS=80 \
	run_script rail-fail "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/rail-fail.txt" key
rm -f "$work/zlyme-led.fail"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
ZLYME_UI_STATUS_INTERVAL_MS=80 \
	run_script rail "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/rail.txt" key
slot_dir=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
cat > "$work/rail-slots.txt" << EOF
wait screen=library stable=1 wifi=connected bt=disconnected
boxes $slot_dir/both-known.boxes
shot $slot_dir/both-known.png
shell printf '%s\n' 'wifi=unknown' > "$work/zlyme-wifi.out"
wait wifi=unknown bt=disconnected
boxes $slot_dir/wifi-unknown.boxes
shot $slot_dir/wifi-unknown.png
shell printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=unknown' > "$work/zlyme-bluetooth.out"
wait wifi=connected bt=unknown
boxes $slot_dir/bt-unknown.boxes
shot $slot_dir/bt-unknown.png
shell printf '%s\n' 'wifi=unavailable' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=unavailable' > "$work/zlyme-bluetooth.out"
wait wifi=unavailable bt=unavailable
boxes $slot_dir/both-unavailable.boxes
shot $slot_dir/both-unavailable.png
shell printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=disconnected' > "$work/zlyme-bluetooth.out"
wait wifi=connected bt=disconnected
boxes $slot_dir/restored.boxes
shot $slot_dir/restored.png
quit
EOF
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
ZLYME_UI_STATUS_INTERVAL_MS=80 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script rail-slots "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/rail-slots.txt" key
python3 -c 'import PIL' || fail "python3-pil is required for the radio-slot pixel check"
python3 - "$slot_dir" << 'PY'
import sys
from PIL import Image
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5:
            continue
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes
def near(label, got, exp):
    if got is None:
        raise SystemExit("%s missing" % label)
    for actual, wanted in zip(got, exp):
        if abs(actual - wanted) > 1:
            raise SystemExit("%s %s != %s" % (label, got, exp))
wifi = (6, 418, 22, 22)
bt = (36, 418, 22, 22)
for name in ("both-known", "wifi-unknown", "bt-unknown", "both-unavailable", "restored"):
    boxes = load(name + ".boxes")
    near(name + " wifi", boxes.get("wifi-icon"), wifi)
    near(name + " bt", boxes.get("bt-icon"), bt)
def box_visible(name, box):
    image = Image.open(root + "/" + name).convert("RGB")
    x, y, w, h = box
    visible = 0
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            if max(image.getpixel((xx, yy))) >= 16:
                visible += 1
    return visible
# A known icon has ink somewhere in its reserved box. An unknown slot is blank
# across the whole box, so a different glyph is not required to cover the center.
if box_visible("both-known.png", wifi) < 8 or box_visible("both-known.png", bt) < 8:
    raise SystemExit("known radios did not draw")
if box_visible("wifi-unknown.png", wifi) != 0 or box_visible("wifi-unknown.png", bt) < 8:
    raise SystemExit("wifi unknown shifted or drew a false icon")
if box_visible("bt-unknown.png", wifi) < 8 or box_visible("bt-unknown.png", bt) != 0:
    raise SystemExit("bluetooth unknown shifted or drew a false icon")
if box_visible("both-unavailable.png", wifi) != 0 or box_visible("both-unavailable.png", bt) != 0:
    raise SystemExit("unavailable radios drew icons")
if box_visible("restored.png", wifi) < 8 or box_visible("restored.png", bt) < 8:
    raise SystemExit("restored radios did not draw")
print("radio slots held")
PY
echo "zlyme-ui radio slots: $slot_dir"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
cat > "$work/visual.txt" << EOF
wait screen=library ready=1 focus=content wifi=connected bt=disconnected bat=82 charge=0
boxes $visual_dir/systems.boxes
shot $visual_dir/systems.png
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $visual_dir/games.boxes
shot $visual_dir/games.png
key left
wait screen=games focus=rail row=0
shot $visual_dir/rail-games.png
key down
key down
wait screen=settings focus=rail
key right
wait screen=settings focus=content
boxes $visual_dir/settings.boxes
shot $visual_dir/settings.png
key menu
wait screen=quick focus=content
shot $visual_dir/quick-pending.png
wait qsaved0=saved 40 qsaved1=saved 5 qeff2=connected qeff3=disconnected qsaved4=readback failed qsaved5=saved off qsaved6=saved on
boxes $visual_dir/quick.boxes
shot $visual_dir/quick.png
key back
wait screen=settings focus=content
key left
key up
key up
key right
wait screen=games focus=content row=0
key search
wait screen=details held=0
boxes $visual_dir/details.boxes
shot $visual_dir/details.png
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script visual "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" "$work/visual.txt" key
grep -F 'Using SDL renderer: opengl' "$work/visual.err" >/dev/null || fail "the layout frames did not use the OpenGL renderer"
[ -s "$visual_dir/systems.png" ] || fail "systems screenshot was not written"
[ -s "$visual_dir/games.png" ] || fail "games screenshot was not written"
[ -s "$visual_dir/details.png" ] || fail "details screenshot was not written"

# Test a few discriminating pixels of the actual settled software-rendered
# frame: selection, tinted rail glyph, real cover decoding and modal surface.
# This is not a full screenshot equivalence claim.
cat > "$work/visual-check.cpp" <<'CPP'
#include <SDL3/SDL.h>
#include <SDL3_image/SDL_image.h>
#include <cstdlib>
#include <cstdio>

static bool near_pixel(SDL_Surface* surface, int x, int y, int red, int green, int blue) {
    Uint8 r = 0, g = 0, b = 0, a = 0;
    return SDL_ReadSurfacePixel(surface, x, y, &r, &g, &b, &a) &&
           std::abs(int(r) - red) <= 8 && std::abs(int(g) - green) <= 8 &&
           std::abs(int(b) - blue) <= 8;
}

int main(int argc, char** argv) {
    if (argc != 4)
        return 2;
    SDL_Surface* systems = IMG_Load(argv[1]);
    SDL_Surface* games = IMG_Load(argv[2]);
    SDL_Surface* details = IMG_Load(argv[3]);
    bool ok = systems && games && details;
    if (ok) {
        ok = systems->w == 640 && systems->h == 480 &&
             games->w == 640 && games->h == 480 && details->w == 640 && details->h == 480;
        int glyph = 0;
        for (int y = 18; y < 52; ++y)
            for (int x = 15; x < 49; ++x)
                if (near_pixel(games, x, y, 250, 124, 8))
                    ++glyph;
        // Options is a single-column list. The selected row is the orange bar.
        int action_run = 0;
        int longest_action = 0;
        for (int y = 40; y < 420; ++y) {
            if (near_pixel(details, 200, y, 250, 124, 8) &&
                near_pixel(details, 400, y, 250, 124, 8)) {
                ++action_run;
                if (action_run > longest_action)
                    longest_action = action_run;
            } else {
                action_run = 0;
            }
        }
        ok = ok && near_pixel(systems, 380, 24, 250, 124, 8) &&
             near_pixel(games, 380, 60, 250, 124, 8) &&
             glyph >= 24 && near_pixel(games, 470, 90, 79, 81, 49) &&
             longest_action >= 40;
        if (longest_action < 40)
            std::fprintf(stderr, "options selection did not fill a list row (%d px)\n", longest_action);
    }
    if (systems) SDL_DestroySurface(systems);
    if (games) SDL_DestroySurface(games);
    if (details) SDL_DestroySurface(details);
    if (!ok)
        std::fprintf(stderr, "visual geometry or decoded pixel check failed\n");
    return ok ? 0 : 1;
}
CPP
# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror $(pkg-config --cflags sdl3 "$image_pc") \
	-o "$work/visual-check" "$work/visual-check.cpp" $(pkg-config --libs sdl3 "$image_pc")
"$work/visual-check" "$visual_dir/systems.png" "$visual_dir/games.png" "$visual_dir/details.png" || fail "visual pixel checks failed; inspect $visual_dir"
python3 - "$visual_dir" << 'PY'
import sys
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5 or parts[1] == "missing":
            continue
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes
def near(label, got, exp, tol=1):
    if got is None:
        raise SystemExit("%s missing" % label)
    for actual, wanted in zip(got, exp):
        if abs(actual - wanted) > tol:
            raise SystemExit("%s %s != %s" % (label, got, exp))
systems = load("systems.boxes")
games = load("games.boxes")
quick = load("quick.boxes")
details = load("details.boxes")
settings = load("settings.boxes")
near("rail", systems["rail"], (0, 0, 64, 480))
near("stage", systems["stage"], (64, 0, 576, 480))
near("canvas", systems["canvas"], (64, 0, 576, 448))
near("footer", systems["footer"], (72, 448, 560, 32))
near("library", systems["library"], (72, 8, 320, 432))
near("system-list", systems["system-list"], (72, 8, 320, 432))
near("clock", systems["rail-clock"], (0, 392, 64, 22))
near("wifi", systems["wifi-icon"], (6, 418, 22, 22))
near("battery", systems["battery-icon"], (2, 446, 22, 22))
near("heading", games["heading-row"], (72, 8, 320, 42))
near("games", games["games"], (72, 50, 320, 378))
near("game-list", games["game-list"], (72, 50, 320, 378))
near("game-row", games["row-0"], (72, 50, 320, 54))
near("game-art", games["game-art"], (458, 80, 116, 320))
near("system-art", systems["system-art"], (0, 0, 640, 480))
near("quick", quick["quick"], (72, 8, 560, 436))
near("volume", quick["q-slider-0"], (72, 8, 560, 52))
near("brightness", quick["q-slider-1"], (72, 68, 560, 52))
near("radios", quick["q-row-0"], (72, 128, 560, 100))
near("services", quick["q-row-1"], (72, 236, 560, 100))
near("power", quick["q-row-2"], (72, 344, 560, 100))
near("settings-row", settings["row-0"], (72, 50, 560, 54))
tiles = [quick["q-tile-0"], quick["q-tile-1"]]
if abs(tiles[0][2] - tiles[1][2]) > 1:
    raise SystemExit("radio tiles differ %s" % (tiles,))
if tiles[0][0] + tiles[0][2] + 8 != tiles[1][0] and abs((tiles[0][0] + tiles[0][2] + 8) - tiles[1][0]) > 1:
    raise SystemExit("radio gap %s" % (tiles,))
track = quick["q-track-0"]
lane = quick["q-thumb-lane-0"]
thumb = quick["q-thumb-0"]
if lane[2] != track[2] - 18 and abs(lane[2] - (track[2] - 18)) > 1:
    raise SystemExit("thumb lane %s track %s" % (lane, track))
travel = track[2] - 18
expect = track[0] + int(round(0.40 * travel))
if abs(thumb[0] - expect) > 1 or thumb[0] < track[0] or thumb[0] + thumb[2] > track[0] + track[2] + 1:
    raise SystemExit("40%% thumb %s track %s" % (thumb, track))
near("options-row", details["value-row-0"], (72, 50, 560, 54))
print("layout boxes ok", "thumb", thumb, "track", track)
PY

# Rendered aspect ratios, not header parsing. Pane is 232x320 at absolute 400,80.
art_fit_dir=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
python3 - "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
def png(path, w, h, color):
    pixels = bytearray()
    for _y in range(h):
        pixels.append(0)
        pixels.extend(color * w)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
png(sys.argv[1], 320, 116, (40, 90, 140))
PY
cat > "$work/art-landscape.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/landscape.boxes
quit
EOF
run_script art-landscape "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" \
	"$work/art-landscape.txt" key
python3 - "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
w, h = 40, 40
pixels = bytearray()
for _y in range(h):
    pixels.append(0)
    pixels.extend((180, 70, 40) * w)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
cat > "$work/art-square.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/square.boxes
quit
EOF
run_script art-square "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" \
	"$work/art-square.txt" key
printf 'not-an-image\n' > "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png"
cat > "$work/write-landscape-art.py" << 'PY'
import struct, sys, zlib
path = sys.argv[1]
w, h = 320, 116
pixels = bytearray()
for _y in range(h):
    pixels.append(0)
    pixels.extend((40, 90, 140) * w)
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
cat > "$work/art-bad.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/bad.boxes
shell python3 "$work/write-landscape-art.py" "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png"
key back
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/recover.boxes
quit
EOF
run_script art-bad "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" \
	"$work/art-bad.txt" key
python3 - "$art_fit_dir" << 'PY'
import sys
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5:
            continue
        boxes[parts[0]] = None if parts[1] == "missing" else tuple(int(part) for part in parts[1:])
    return boxes
def near(label, got, exp, tol=1):
    if got is None:
        raise SystemExit("%s missing" % label)
    for actual, wanted in zip(got, exp):
        if abs(actual - wanted) > tol:
            raise SystemExit("%s %s != %s" % (label, got, exp))
near("landscape", load("landscape.boxes").get("game-art"), (400, 198, 232, 84))
near("square", load("square.boxes").get("game-art"), (400, 124, 232, 232))
bad = load("bad.boxes").get("game-art")
if bad is not None and (bad[2] > 1 or bad[3] > 1):
    raise SystemExit("malformed artwork kept a visible pane %s" % (bad,))
near("recover", load("recover.boxes").get("game-art"), (400, 198, 232, 84))
print("rendered artwork ratios ok")
PY

fidelity_dir=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = setSystemVolume ]; then
	sleep 1.2
	exit 0
fi
printf '%s\n' 40
exit 0
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 7
exit 0
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-brightness"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
cat > "$work/quick-known.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick focus=content hint=Adjust qsaved0=saved 40 qsaved1=saved 7 qeff2=connected qeff3=disconnected qsaved4=readback failed qsaved5=saved off qsaved6=saved on
shot $fidelity_dir/quick-known.png
key down
key down
wait row=2 focus=content hint=Toggle qsaved=saved off qeff2=connected qshow=Off · connected
shot $fidelity_dir/quick-radio.png
shot $fidelity_dir/quick-mismatch.png
key down
wait row=4 qsaved=readback failed hint=Toggle
shot $fidelity_dir/quick-failed.png
key left
wait focus=rail screen=quick hint=Select
shot $fidelity_dir/quick-rail.png
key right
key up
key up
key up
wait row=0 focus=content hint=Adjust qsaved=saved 40
key right
shot $fidelity_dir/quick-pending.png
wait row=0 qresult=volume 40 readback qsaved=saved 40 hint=Adjust
shot $fidelity_dir/quick-recovered.png
check-absent $work/next
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_STATUS_INTERVAL_MS=80 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script quick-known "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" "$work/quick-known.txt" key
grep -F 'Using SDL renderer: opengl' "$work/quick-known.err" >/dev/null || fail "the quick frames did not use the OpenGL renderer"
printf 'wifi=off\n' > "$work/zlyme-wifi.out"
cat > "$work/quick-blocked.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick qeff2=off qsaved6=saved on qsaved0=saved 40 qsaved1=saved 7
key down
key down
key down
key right
key right
wait row=6 focus=content qwifi=off qsaved=saved on
shot $fidelity_dir/quick-blocked.png
check-absent $work/next
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_STATUS_INTERVAL_MS=80 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script quick-blocked "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" "$work/quick-blocked.txt" key
cat > "$work/quick-check.cpp" << 'CPP'
#include <SDL3/SDL.h>
#include <SDL3_image/SDL_image.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <vector>

static bool near_pixel(SDL_Surface* surface, int x, int y, int red, int green, int blue, int slack = 8) {
    Uint8 r = 0, g = 0, b = 0, a = 0;
    return SDL_ReadSurfacePixel(surface, x, y, &r, &g, &b, &a) &&
           std::abs(int(r) - red) <= slack && std::abs(int(g) - green) <= slack &&
           std::abs(int(b) - blue) <= slack;
}

static bool row_has_content(SDL_Surface* surface, int y) {
    int hits = 0;
    for (int x = 90; x < 620; x += 4)
        if (!near_pixel(surface, x, y, 0, 0, 0, 18))
            ++hits;
    return hits > 20;
}

struct Band {
    int start = 0;
    int end = 0;
};

static std::vector<Band> content_bands(SDL_Surface* surface) {
    std::vector<Band> bands;
    bool inside = false;
    for (int y = 0; y < surface->h; ++y) {
        const bool on = row_has_content(surface, y);
        if (on && !inside) {
            bands.push_back({y, y});
            inside = true;
        } else if (on && inside) {
            bands.back().end = y;
        } else if (!on && inside) {
            inside = false;
        }
    }
    return bands;
}

static bool black_row(SDL_Surface* surface, int y, int x0, int x1) {
    int black = 0;
    int n = 0;
    for (int x = x0; x < x1; ++x) {
        ++n;
        if (near_pixel(surface, x, y, 0, 0, 0, 12))
            ++black;
    }
    return n > 0 && black * 100 / n > 75;
}

int main(int argc, char** argv) {
    if (argc != 8)
        return 2;
    SDL_Surface* known = IMG_Load(argv[1]);
    SDL_Surface* radio = IMG_Load(argv[2]);
    SDL_Surface* blocked = IMG_Load(argv[3]);
    SDL_Surface* pending = IMG_Load(argv[4]);
    SDL_Surface* failed = IMG_Load(argv[5]);
    SDL_Surface* rail = IMG_Load(argv[6]);
    SDL_Surface* recovered = IMG_Load(argv[7]);
    bool ok = known && radio && blocked && pending && failed && rail && recovered;
    const int expect_y[] = {8, 68, 128, 236, 344};
    const int expect_h[] = {52, 52, 100, 100, 100};
    if (ok) {
        ok = known->w == 640 && known->h == 480;
        auto bands = content_bands(known);
        bands.erase(std::remove_if(bands.begin(), bands.end(), [](const Band& band) { return band.start >= 448; }), bands.end());
        ok = ok && bands.size() == 5;
        if (bands.size() == 5) {
            for (int i = 0; i < 5; ++i) {
                if (std::abs(bands[i].start - expect_y[i]) > 2 || std::abs((bands[i].end - bands[i].start + 1) - expect_h[i]) > 3)
                    ok = false;
                if (i > 0 && std::abs(bands[i].start - bands[i - 1].end - 1 - 8) > 2)
                    ok = false;
            }
            int corrupt = 0;
            for (int y = bands[2].start + 16; y < bands[2].end - 16; ++y)
                if (black_row(known, y, 110, 250))
                    ++corrupt;
            if (corrupt)
                ok = false;
            const int mid = bands[0].start + 26;
            int track_left = -1;
            int track_right = -1;
            for (int x = 200; x < 560; ++x) {
                const bool meter = near_pixel(known, x, mid, 250, 124, 8, 24) || near_pixel(known, x, mid, 58, 58, 59, 18);
                if (meter && track_left < 0)
                    track_left = x;
                if (meter)
                    track_right = x;
            }
            const int track = track_right - track_left;
            if (track < 290 || track > 325)
                ok = false;
            std::fprintf(stderr, "rows");
            for (const Band& band : bands)
                std::fprintf(stderr, " %d-%d", band.start, band.end);
            std::fprintf(stderr, " track %d-%d corrupt %d\n", track_left, track_right, corrupt);
        }
        const bool radio_on = bands.size() == 5 && near_pixel(radio, 200, bands[2].start + 40, 250, 124, 8);
        const bool radio_focus = bands.size() == 5 && near_pixel(radio, 73, bands[2].start + 40, 242, 243, 245);
        const bool blocked_tile = bands.size() == 5 && near_pixel(blocked, 520, bands[3].start + 40, 53, 38, 26, 20);
        // 40% of the 310 px track is about 124 px. x=300 sits inside that fill
        // when the meter starts near x=237, and stays gray once the fill is hidden.
        const bool pending_clear = bands.size() == 5 && !near_pixel(pending, 300, bands[0].start + 26, 250, 124, 8, 24);
        const bool failed_plain = bands.size() == 5 && !near_pixel(failed, 160, bands[3].start + 40, 250, 124, 8, 24);
        const bool rail_plain = bands.size() == 5 && !near_pixel(rail, 73, bands[0].start + 20, 250, 124, 8, 24);
        const bool recovered_fill = bands.size() == 5 && near_pixel(recovered, 300, bands[0].start + 26, 250, 124, 8, 24);
        ok = ok && radio_on && radio_focus && blocked_tile && pending_clear && failed_plain && rail_plain && recovered_fill;
        if (!ok)
            std::fprintf(stderr, "quick radio=%d focus=%d blocked=%d pending=%d failed=%d rail=%d recovered=%d\n",
                         radio_on, radio_focus, blocked_tile, pending_clear, failed_plain, rail_plain, recovered_fill);
    }
    SDL_DestroySurface(known);
    SDL_DestroySurface(radio);
    SDL_DestroySurface(blocked);
    SDL_DestroySurface(pending);
    SDL_DestroySurface(failed);
    SDL_DestroySurface(rail);
    SDL_DestroySurface(recovered);
    return ok ? 0 : 1;
}
CPP
c++ -std=c++17 -Wall -Wextra -Werror $(pkg-config --cflags sdl3 "$image_pc") \
	-o "$work/quick-check" "$work/quick-check.cpp" $(pkg-config --libs sdl3 "$image_pc")
"$work/quick-check" "$fidelity_dir/quick-known.png" "$fidelity_dir/quick-radio.png" \
	"$fidelity_dir/quick-blocked.png" "$fidelity_dir/quick-pending.png" \
	"$fidelity_dir/quick-failed.png" "$fidelity_dir/quick-rail.png" \
	"$fidelity_dir/quick-recovered.png" || fail "quick menu pixel checks failed; inspect $fidelity_dir"
echo "zlyme-ui quick frames: $fidelity_dir"

# A failed adjustment must not survive a later successful open.
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	if [ -f "$0.getfail" ]; then
		exit 1
	fi
	cat "$0.out"
	exit 0
fi
if [ "$1" = adjust ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	exit 0
fi
if [ "$1" = unblank ] || [ "$1" = blank ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-brightness"
printf '%s\n' 5 > "$work/zlyme-brightness.out"
cat > "$work/quick-refresh.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick qsaved1=saved 5
key down
wait row=1 qshow=50%
shell touch "$work/zlyme-brightness.fail"
key right
wait row=1 qshow=Failed
key back
wait screen=library
shell rm -f "$work/zlyme-brightness.fail" && printf '%s\n' 7 > "$work/zlyme-brightness.out"
key menu
wait screen=quick
key down
wait row=1 qsaved=saved 7 qresult=current qshow=70%
key up
shell rm -f "$work/zlyme-audio"
key right
wait row=0 qsaved=unavailable qshow=Unavailable
key back
quit
EOF
run_script quick-refresh "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-refresh.txt" key
cat > "$work/quick-readback.txt" << EOF
wait screen=library ready=1
key menu
key down
wait row=1 qshow=70%
shell touch "$work/zlyme-brightness.getfail"
key right
wait row=1 qsaved=readback failed qshow=Failed qresult=readback failed
key back
quit
EOF
run_script quick-readback "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-readback.txt" key

# Saved intent and the live radio are separate words.
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	if [ -f "$0.fail-$2" ]; then
		exit 1
	fi
	if [ -f "$0.count-$2" ]; then
		n=$(cat "$0.count-$2")
		n=$((n + 1))
		printf '%s\n' "$n" > "$0.count-$2"
		limit=$(cat "$0.limit-$2")
		if [ "$n" -gt "$limit" ]; then
			exit 1
		fi
	fi
	cat "$0.$2"
	exit 0
fi
if [ "$1" = set ]; then
	printf '%s\n' "$3" > "$0.$2"
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
if [ "$1" = link ]; then
	cat "$0.out"
	exit 0
fi
if [ "$1" = enable ] || [ "$1" = disable ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-bluetooth" << 'EOF'
#!/bin/sh
if [ "$1" = status ]; then
	printf '%s\n' bluetooth=disconnected
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/zlyme-ctl" "$work/zlyme-wifi" "$work/zlyme-bluetooth"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
printf '%s\n' off > "$work/zlyme-ctl.bluetooth"
printf '%s\n' off > "$work/zlyme-ctl.ssh"
printf '%s\n' off > "$work/zlyme-ctl.samba"
printf '%s\n' off > "$work/zlyme-ctl.syncthing"
printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
cat > "$work/quick-radio-words.txt" << EOF
wait screen=library ready=1
key menu
key down
key down
wait row=2 qshow=Connected qsaved=saved on qeff2=connected
key back
shell printf '%s\n' 'wifi=disconnected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=On · disconnected qsaved=saved on
key back
shell printf '%s\n' 'wifi=off' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=On · off qsaved=saved on
key back
shell printf '%s\n' off > "$work/zlyme-ctl.wifi" && printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off · connected qsaved=saved off qeff2=connected
key back
shell printf '%s\n' 'wifi=off' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off qsaved=saved off
key back
shell printf '%s\n' 'wifi=unknown' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off · unknown qsaved=saved off
key back
shell printf '%s\n' on > "$work/zlyme-ctl.wifi"
key menu
key down
key down
wait row=2 qshow=On · unknown qsaved=saved on
key back
shell printf '%s\n' off > "$work/zlyme-ctl.wifi" && printf '%s\n' 'wifi=unavailable' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off · unavailable qsaved=saved off
key back
shell touch "$work/zlyme-ctl.fail-wifi" && printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Failed qsaved=readback failed
key back
shell rm -f "$work/zlyme-ctl.fail-wifi" && printf '%s\n' on > "$work/zlyme-ctl.wifi"
key menu
key down
key down
wait row=2 qshow=Connected qresult=current
key confirm
wait row=2 qshow=Failed
key back
shell rm -f "$work/zlyme-wifi.fail" && printf '%s\n' on > "$work/zlyme-ctl.wifi" && printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Connected qsaved=saved on
shell printf '%s\n' 0 > "$work/zlyme-ctl.count-wifi" && printf '%s\n' 1 > "$work/zlyme-ctl.limit-wifi"
key confirm
wait row=2 qsaved=readback failed qshow=Failed
check-absent $work/next
quit
EOF
# The confirm toggles Wi-Fi. enable fails, so the command result stays Failed
# even though link can still be read.
touch "$work/zlyme-wifi.fail"
run_script quick-radio-words "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio-words.txt" key

# A delayed successful helper stays pending, then publishes the live result.
# Closing Quick Menu does not cancel that accepted operation. A second
# confirm cannot start another transition while the first is still running.
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	cat "$0.$2"
	exit 0
fi
if [ "$1" = set ]; then
	printf '%s\n' "$3" > "$0.$2"
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
if [ "\$1" = link ]; then
	if [ "\$(cat "$work/zlyme-ctl.wifi")" = off ]; then
		printf 'wifi=off\n'
	else
		printf 'wifi=connected\n'
	fi
	exit 0
fi
if [ "\$1" = enable ] || [ "\$1" = disable ]; then
	n=\$(cat "$work/zlyme-wifi.calls" 2>/dev/null || printf '0')
	n=\$((n + 1))
	printf '%s\n' "\$n" > "$work/zlyme-wifi.calls"
	sleep 0.4
	if [ "\$1" = disable ]; then
		printf '%s\n' off > "$work/zlyme-ctl.wifi"
	else
		printf '%s\n' on > "$work/zlyme-ctl.wifi"
	fi
	: > "$work/zlyme-wifi.done"
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-ctl" "$work/zlyme-wifi"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
printf '%s\n' 0 > "$work/zlyme-wifi.calls"
rm -f "$work/zlyme-wifi.done"
cat > "$work/quick-radio-delay.txt" << EOF
wait screen=library ready=1
key menu
key down
key down
wait row=2 qshow=Connected
key confirm
wait row=2 qshow=Pending
key confirm
key back
wait screen=library
shell i=0; while [ ! -f "$work/zlyme-wifi.done" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i + 1)); done; test -f "$work/zlyme-wifi.done"
key menu
wait screen=quick
key down
key down
wait row=2 qshow=Off qsaved=saved off qeffective=off
check-absent $work/next
quit
EOF
run_script quick-radio-delay "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio-delay.txt" key
[ "$(cat "$work/zlyme-wifi.calls")" = 1 ] || fail "a second radio confirm started another transition"

# Normal init diagnostics longer than 64 bytes must not be reported as failure.
cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
if [ "\$1" = link ]; then
	if [ "\$(cat "$work/zlyme-ctl.wifi")" = off ]; then
		printf 'wifi=off\n'
	else
		printf 'wifi=connected\n'
	fi
	exit 0
fi
if [ "\$1" = enable ] || [ "\$1" = disable ]; then
	printf '%s\n' 'Starting wlan0: OK'
	printf '%s\n' 'Waiting for wlan0: OK'
	printf '%s\n' 'WiFi: already running'
	printf '%s\n' 'Starting wpa_supplicant on wlan0: OK'
	printf '%s\n' 'Starting udhcpc on wlan0: OK'
	if [ "\$1" = disable ]; then
		printf '%s\n' off > "$work/zlyme-ctl.wifi"
	else
		printf '%s\n' on > "$work/zlyme-ctl.wifi"
	fi
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-wifi"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
cat > "$work/quick-radio-diag.txt" << EOF
wait screen=library ready=1
key menu
key down
key down
wait row=2 qshow=Connected
key confirm
wait row=2 qshow=Off qsaved=saved off qeffective=off
check-absent $work/next
quit
EOF
run_script quick-radio-diag "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio-diag.txt" key
diag_bytes=$(printf '%s\n' 'Starting wlan0: OK' 'Waiting for wlan0: OK' 'WiFi: already running' 'Starting wpa_supplicant on wlan0: OK' 'Starting udhcpc on wlan0: OK' | wc -c)
[ "$diag_bytes" -gt 64 ] || fail "the diagnostic fixture did not exceed 64 bytes"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
printf '%s\n' off > "$work/zlyme-ctl.bluetooth"
printf '%s\n' off > "$work/zlyme-ctl.ssh"
printf '%s\n' off > "$work/zlyme-ctl.samba"
printf '%s\n' off > "$work/zlyme-ctl.syncthing"

cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = getSystemVolume ]; then
	cat "$0.out"
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/zlyme-audio"
printf '%s\n' 0 > "$work/zlyme-audio.out"
cat > "$work/quick-ends.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0 qshow=0%
key back
shell printf '%s\n' 100 > "$work/zlyme-audio.out"
key menu
wait screen=quick row=0 qshow=100%
quit
EOF
run_script quick-ends "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-ends.txt" key

layout_dir=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = getSystemVolume ]; then
	cat "$0.out"
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/zlyme-audio"
{
	printf '%s\n' 'wait screen=library ready=1'
	for percent in 0 1 2 5 6 40 70 94 95 97 99 100; do
		printf 'shell printf %%s\\\\n %s > "%s"\n' "$percent" "$work/zlyme-audio.out"
		printf '%s\n' 'key menu' "wait screen=quick row=0 qshow=${percent}%" "boxes $layout_dir/thumb-${percent}.boxes" 'key back' 'wait screen=library'
	done
	printf '%s\n' 'quit'
} > "$work/layout-thumbs.txt"
ZLYME_UI_RENDER_DRIVER=opengl \
	run_script layout-thumbs "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/layout-thumbs.txt" key
printf '%s\n' 40 > "$work/zlyme-audio.out"
cat > "$work/layout-wide.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0 qshow=40%
boxes $layout_dir/wide.boxes
shot $layout_dir/wide-quick.png
quit
EOF
ZLYME_UI_ROOT_WIDTH=960 ZLYME_UI_ROOT_HEIGHT=480 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script layout-wide "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/layout-wide.txt" key
cat > "$work/layout-four.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0 qshow=40%
boxes $layout_dir/four.boxes
shot $layout_dir/four-quick.png
key back
wait screen=library
boxes $layout_dir/four-library.boxes
shot $layout_dir/four-library.png
quit
EOF
ZLYME_UI_ROOT_WIDTH=800 ZLYME_UI_ROOT_HEIGHT=600 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script layout-four "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/layout-four.txt" key
python3 - "$layout_dir" << 'PY'
import sys
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5 or parts[1] == "missing":
            continue
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes
def place(name):
    boxes = load(name)
    track = boxes["q-track-0"]
    thumb = boxes["q-thumb-0"]
    if thumb[0] < track[0] or thumb[0] + thumb[2] > track[0] + track[2] + 1:
        raise SystemExit("%s thumb outside %s %s" % (name, thumb, track))
    travel = track[2] - 18
    if travel <= 0:
        raise SystemExit("%s no travel" % name)
    return (thumb[0] - track[0]) / float(travel), track[2], thumb
prev = -1.0
for percent in (0, 1, 2, 5, 6, 40, 70, 94, 95, 97, 99, 100):
    fraction, width, thumb = place("thumb-%s.boxes" % percent)
    if fraction + 0.02 < prev:
        raise SystemExit("thumb moved backward at %s (%s after %s)" % (percent, fraction, prev))
    target = percent / 100.0
    if abs(fraction - target) > 0.03:
        raise SystemExit("thumb %s at %s expected %s width %s" % (percent, fraction, target, width))
    prev = fraction
    print("thumb", percent, round(fraction, 4), "track", width, thumb)
wide = load("wide.boxes")
four = load("four.boxes")
base = load("thumb-40.boxes")
if wide["q-slider-0"][2] <= base["q-slider-0"][2]:
    raise SystemExit("wide slider did not grow %s" % (wide["q-slider-0"],))
if four["canvas"][3] <= base["canvas"][3]:
    raise SystemExit("taller canvas did not grow %s" % (four["canvas"],))
if abs(four["library"][2] - 320) > 1 or abs(wide["rail"][2] - 64) > 1:
    raise SystemExit("intentional sizes changed")
wfrac = (wide["q-thumb-0"][0] - wide["q-track-0"][0]) / float(wide["q-track-0"][2] - 18)
ffrac = (four["q-thumb-0"][0] - four["q-track-0"][0]) / float(four["q-track-0"][2] - 18)
if abs(wfrac - 0.40) > 0.03 or abs(ffrac - 0.40) > 0.03:
    raise SystemExit("resized 40%% thumb wide %s four %s" % (wfrac, ffrac))
print("wide track", wide["q-track-0"], "four track", four["q-track-0"])
PY
echo "zlyme-ui layout: $layout_dir"

tour=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
mkdir -p "$tour/card/Roms/Game Boy (GB)" "$tour/card/Collections"
long="A Very Long Game Title That Must Stay On One Row"
printf 'x\n' > "$tour/card/Roms/Game Boy (GB)/${long}.gb"
printf 'x\n' > "$tour/card/Roms/Game Boy (GB)/Short.gb"
printf '%s\n' "Roms/Game Boy (GB)/${long}.gb" > "$tour/card/Collections/Favorites.txt"
printf '%s\n' "$tour/card" > "$work/tour-libs"
printf '%s\n' 1 > "$work/tour-gen"
printf '%s\t%s\n' "$tour/card" uuid-tour > "$work/tour-vol"
cat > "$work/tour.txt" << EOF
wait screen=library ready=1
shot $tour/systems.png
boxes $tour/systems.boxes
key confirm
wait screen=collections ready=1
shot $tour/collections.png
key confirm
wait screen=collection ready=1
shot $tour/collection.png
key back
key back
key down
key confirm
wait screen=games ready=1
shot $tour/games-long.png
key left
wait focus=rail screen=games
shot $tour/rail-focus.png
key down
key down
key right
wait screen=settings focus=content
key down
key down
key confirm
wait screen=appearance
shot $tour/appearance.png
key down
key down
key down
key right
key right
key confirm
wait screen=appearance
shot $tour/appearance-night.png
key right
key confirm
wait screen=appearance
shot $tour/appearance-paper.png
key up
key up
key right
key confirm
wait screen=appearance
shot $tour/appearance-dejavu.png
key down
key down
key left
key left
key left
key confirm
wait screen=appearance
key up
key up
key left
key confirm
wait screen=appearance
key back
key down
key down
key down
key confirm
wait screen=about
shot $tour/about.png
key back
key left
key down
key right
wait screen=quick focus=content
shot $tour/quick.png
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script tour "$tour/card" "$work/tour-libs" "$work/tour-gen" "$work/tour-vol" "$work/tour.txt" key
mkdir -p "$tour/empty/Roms"
printf '%s\n' "$tour/empty" > "$work/empty-libs"
printf '%s\n' 1 > "$work/empty-gen"
printf '%s\t%s\n' "$tour/empty" uuid-empty > "$work/empty-vol"
cat > "$work/empty.txt" << EOF
wait screen=library ready=1
shot $tour/empty-library.png
quit
EOF
ZLYME_UI_RENDER_DRIVER=opengl \
	run_script empty "$tour/empty" "$work/empty-libs" "$work/empty-gen" "$work/empty-vol" "$work/empty.txt" key
PATH="$work:$PATH" ZLYME_UI_TOOL_ROOT="$work" ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" ZLYME_UI_RENDER_DRIVER=opengl \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$tour/status.png" >"$work/status.out" 2>"$work/status.err"
grep -F 'Using SDL renderer: opengl' "$work/status.err" >/dev/null || fail "status frame did not use OpenGL"
grep -q 'screen status' "$work/status.err" || fail "status screen was not reached"
echo "zlyme-ui tour: $tour"

mkdir -p "$work/pref-card/Roms/Game Boy (GB)" "$work/pref-card/Collections" "$work/prefdir" "$work/pref-systems"
cp -a "$ROOT/package/system/zlyme-systems/." "$work/pref-systems/"
printf '%s\n' 'GB mgba' >> "$work/pref-systems/emu-alts.txt"
: > "$work/user-cores/mgba_libretro.so"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Beta.gb"
printf '%s\n' 'Roms/Game Boy (GB)/Alpha.gb' > "$work/pref-card/Collections/Mine.txt"
printf '%s\n' "$work/pref-card" > "$work/pref-libs"
printf '%s\n' 4 > "$work/pref-gen"
printf '%s\t%s\n' "$work/pref-card" uuid-pref > "$work/pref-vol"
cat > "$work/pref-open.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-open "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-open.txt" key
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "opening Details wrote a preference"
[ ! -e "$work/zlyme-prefs.txt" ] || fail "the legacy preference file was created"
cat > "$work/pref-save.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
key down
key down
key down
key down
key confirm
wait pstate=saved pemu=mgba
key back
key down
key search
wait screen=details row=1 pstate=default pemu=gambatte
key back
key up
key search
wait screen=details row=0 pstate=saved pemu=mgba
key back
key back
key up
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key search
wait screen=details pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-save "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-save.txt" key
grep -F 'uuid-pref' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved preference has no volume"
grep -F 'Roms/Game Boy (GB)/Alpha.gb' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved preference has no relative path"
grep -F 'mgba' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved emulator was not written"
grep -F 'Beta.gb' "$work/prefdir/prefs.tsv" >/dev/null && fail "the other game was written into the preference"
cat > "$work/pref-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-restart.txt" key
mkdir -p "$work/pref-remount/Roms/Game Boy (GB)"
printf 'x\n' > "$work/pref-remount/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/pref-remount/Roms/Game Boy (GB)/Beta.gb"
printf '%s\n' "$work/pref-remount" > "$work/pref-remount-libs"
printf '%s\t%s\n' "$work/pref-remount" uuid-pref > "$work/pref-remount-vol"
cat > "$work/pref-remount.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-remount "$work/pref-remount" "$work/pref-remount-libs" "$work/pref-gen" "$work/pref-remount-vol" "$work/pref-remount.txt" key
printf '%s\t%s\n' "$work/pref-card" uuid-other > "$work/pref-other-vol"
printf '%s\n' 5 > "$work/pref-gen"
cat > "$work/pref-replace.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-replace "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-other-vol" "$work/pref-replace.txt" key
grep -F 'uuid-pref' "$work/prefdir/prefs.tsv" >/dev/null || fail "replacing the card rewrote the old preference"
printf '%s\n' 4 > "$work/pref-gen"
printf '%s\t%s\n' "$work/pref-card" uuid-pref > "$work/pref-vol"
cat > "$work/pref-launch.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
key down
key down
key down
key down
key down
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-launch.txt" key
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null || fail "the explicit preference was not in the launch metadata"
grep -F 'emulator=-' "$work/next.meta" >/dev/null && fail "an explicit preference launched as the legacy default"
cat > "$work/pref-default-launch.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details row=1 pstate=default pemu=gambatte
key down
key down
key down
key down
key down
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-default-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-default-launch.txt" key
grep -F 'emulator=-' "$work/next.meta" >/dev/null || fail "a game without a preference did not keep emulator=-"
grep -F 'Beta.gb' "$work/prefdir/prefs.tsv" >/dev/null && fail "launching the default wrote a preference"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-direct.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-direct "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-direct.txt" key
assert_launch "direct Games launch" "Alpha.gb"
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null || fail "direct launch ignored the saved emulator"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-search-launch.txt" << EOF
wait screen=library ready=1
key aux
wait picker=keyboard
key confirm
key aux
wait screen=search
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-search-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-search-launch.txt" key
assert_launch "direct Search launch" "Alpha.gb"
mkdir -p "$work/pref-card/Collections"
printf '%s\n' 'Roms/Game Boy (GB)/Alpha.gb' > "$work/pref-card/Collections/Favorites.txt"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-fav-launch.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-fav-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-fav-launch.txt" key
assert_launch "direct Favorites launch" "Alpha.gb"
rm -f "$work/pref-card/Collections/Favorites.txt" "$work/next" "$work/next.meta"
cat > "$work/pref-collection-launch.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-collection-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-collection-launch.txt" key
assert_launch "direct Collection launch" "Alpha.gb"
cat > "$work/pref-gov.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details
key down
key right
key down
key down
key down
key confirm
wait pstate=saved
key back
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-gov "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-gov.txt" key
grep -F 'governor=auto' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved governor was not written ($(cat "$work/prefdir/prefs.tsv"))"
grep -F 'governor=auto' "$work/next.meta" >/dev/null || fail "direct launch omitted the saved governor ($(cat "$work/next.meta"))"
cat > "$work/pref-system.txt" << EOF
wait screen=library ready=1
key down
key search
wait screen=details
key right
key down
key down
key down
key confirm
wait pstate=saved
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-system "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-system.txt" key
grep -F 'Roms/Game Boy (GB)' "$work/prefdir/prefs.tsv" >/dev/null || fail "the system preference was not written"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
printf 'zlyme-prefs 1\n%s\t%s\t%s\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' mgba \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
cat > "$work/pref-inherit.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
key down
key down
key down
key confirm
wait screen=details pstate=inherited pemu=gambatte
key back
wait screen=games
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-inherit "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-inherit.txt" key
assert_launch "inherit launch" "Alpha.gb"
grep -F 'governor=play' "$work/next.meta" >/dev/null || fail "Inherit dropped the system governor ($(cat "$work/next.meta"))"
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null && fail "Inherit kept the ROM emulator override ($(cat "$work/next.meta"))"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' mgba 'governor=play' > "$work/prefdir/prefs.tsv"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-inherit-launch.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-inherit-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-inherit-launch.txt" key
assert_launch "inherited emulator launch" "Alpha.gb"
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null || fail "inherited emulator was not launched ($(cat "$work/next.meta"))"
grep -F 'governor=play' "$work/next.meta" >/dev/null || fail "inherited governor was not launched ($(cat "$work/next.meta"))"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-save-inherit-gov.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details
key right
key down
key down
key down
key down
key confirm
wait pstate=saved
key back
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-save-inherit-gov "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-save-inherit-gov.txt" key
assert_launch "emulator-only save launch" "Beta.gb"
grep -F 'governor=play' "$work/next.meta" >/dev/null || fail "saving an emulator dropped the inherited governor ($(cat "$work/next.meta"))"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
cat > "$work/pref-save-clean.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details
key down
key down
key down
key down
key confirm
wait screen=details
key back
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-save-clean "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-save-clean.txt" key
grep -F 'Alpha.gb' "$work/prefdir/prefs.tsv" >/dev/null && fail "Save without a draft wrote a ROM override ($(cat "$work/prefdir/prefs.tsv"))"
mkdir -p "$work/pref-card/Roms/Game Boy (GB)/Folder"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Folder/Nested.gb"
cat > "$work/pref-folder.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key down
key search
wait screen=details
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=details options=folder folder=Roms/Game Boy (GB)/Folder
key right
key down
key down
key down
key confirm
wait pstate=saved
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-folder "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-folder.txt" key
grep -F 'Roms/Game Boy (GB)/Folder' "$work/prefdir/prefs.tsv" >/dev/null ||
	fail "the folder preference was not written ($(cat "$work/prefdir/prefs.tsv"))"
rm -f "$work/pref-card/Roms/Game Boy (GB)/Folder/Nested.gb"
mkdir -p "$work/pref-sd2/Roms/Game Boy (GB)"
printf 'x\n' > "$work/pref-sd2/Roms/Game Boy (GB)/Other.gb"
printf '%s\n%s\n' "$work/pref-card" "$work/pref-sd2" > "$work/pref-both-libs"
printf '%s\t%s\n%s\t%s\n' "$work/pref-card" uuid-pref "$work/pref-sd2" uuid-sd2 > "$work/pref-both-vol"
cat > "$work/pref-library-pick.txt" << EOF
wait screen=library ready=1
key down
key search
wait screen=details options=library libraries=pref-card|pref-sd2
key confirm
wait screen=details options=system library=pref-card
shell touch "$work/pref-library-pick.done"
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-library-pick "$work/pref-card" "$work/pref-both-libs" "$work/pref-gen" "$work/pref-both-vol" "$work/pref-library-pick.txt" key
[ -f "$work/pref-library-pick.done" ] || fail "library Confirm left Options before the chosen library opened"
mkdir -p "$work/pref-card/Collections"
cat > "$work/pref-collection.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details
key down
key down
key down
key down
key down
key down
key confirm
wait picker=keyboard
key confirm
key aux
wait picker=none
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-collection "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-collection.txt" key
grep -F 'Alpha.gb' "$work/pref-card/Collections/a.txt" >/dev/null ||
	fail "the named collection did not receive the game ($(ls "$work/pref-card/Collections"))"
python3 - "$work/prefdir/prefs.tsv" << 'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
original = path.read_bytes()
path.write_bytes(b"zlyme-prefs 1\nuuid-pref\tRoms/Game Boy (GB)/Alpha.gb\tgone\nend\n")
path.with_name("gone-before").write_bytes(path.read_bytes())
PY
cat > "$work/pref-unavailable.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=unavailable pemu=gone
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
key up
key up
key up
key up
key up
key right
key down
key down
key down
key down
key confirm
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-unavailable "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-unavailable.txt" key
grep -F 'gambatte' "$work/prefdir/prefs.tsv" >/dev/null || fail "the replacement backend was not saved"
saved=$(cat "$work/prefdir/prefs.tsv")
chmod 0555 "$work/prefdir"
cat > "$work/pref-fail.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved
key right
key down
key down
key down
key down
key confirm
wait pstate=notsaved
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-fail "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-fail.txt" key || {
	chmod 0755 "$work/prefdir"
	fail "preference failure script did not finish"
}
chmod 0755 "$work/prefdir"
[ "$saved" = "$(cat "$work/prefdir/prefs.tsv")" ] || fail "a failed save replaced the live preference"
printf '%s\n' 9 > "$work/pref-gen"
cat > "$work/pref-stale.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved
shell printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL" && printf '%s\n' 10 > "\$GEN"
wait serial>=2 held=1
key right
key down
key down
key down
key down
key confirm
wait held=1
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-stale "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-stale.txt" key
printf '%s\n' 4 > "$work/pref-gen"
printf '%s\t%s\n' "$work/pref-card" uuid-pref > "$work/pref-vol"
[ "$saved" = "$(cat "$work/prefdir/prefs.tsv")" ] || fail "a stale publication wrote a preference"
[ ! -e "$work/zlyme-prefs.txt" ] || fail "a native preference wrote the legacy file"
mkfifo "$work/pref-gate"
cat > "$work/pref-order.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
key left
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell printf x > "$work/pref-gate"
wait pstate=saved pemu=gambatte
key back
key down
key search
wait screen=details row=1
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-gate" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-order "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-order.txt" key
grep -F 'Roms/Game Boy (GB)/Alpha.gb' "$work/prefdir/prefs.tsv" >/dev/null || fail "the ordered save dropped Alpha"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the older mGBA save replaced the later Gambatte choice"
grep -F 'Roms/Game Boy (GB)/Beta.gb' "$work/prefdir/prefs.tsv" >/dev/null || fail "the second game's save was overwritten"
cat > "$work/pref-order-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-order-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-order-restart.txt" key
mkfifo "$work/pref-exit-gate"
cat > "$work/pref-exit.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
key right
key down
key down
key down
key down
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-exit-gate" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-exit "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-exit.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "shutdown discarded the accepted save"
rm -f "$work/pref-held"
mkfifo "$work/pref-both-gate"
cat > "$work/pref-both.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ ! -f "$work/pref-held" ]; do i=\$((i+1)); [ "\$i" -lt 400 ] || exit 1; done
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key back
key up
key search
wait screen=details row=0 pstate=saving pemu=mgba
key right
key down
key down
key down
key down
key confirm
wait screen=details row=0 pstate=saving pemu=gambatte
shell printf x > "$work/pref-both-gate"
wait pstate=saved pemu=gambatte
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-both-gate" \
	ZLYME_UI_PREFS_HELD="$work/pref-held" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-both "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-both.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "game A did not keep its latest choice"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "mgba" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "game B did not keep its own choice"
cat > "$work/pref-both-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-both-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-both-restart.txt" key
rm -f "$work/pref-held"
mkfifo "$work/pref-stale-gate"
cat > "$work/pref-held-stale.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ ! -f "$work/pref-held" ]; do i=\$((i+1)); [ "\$i" -lt 400 ] || exit 1; done
shell printf '%s\n' 77 > "$work/pref-gen"
shell printf x > "$work/pref-stale-gate"
wait pstate=notsaved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-stale-gate" \
	ZLYME_UI_PREFS_HELD="$work/pref-held" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-held-stale "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-held-stale.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a stale held request saved against the new publication"
printf '%s\n' 4 > "$work/pref-gen"
rm -f "$work/pref-held"
mkfifo "$work/pref-fail-gate"
cat > "$work/pref-one-fail.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ ! -f "$work/pref-held" ]; do i=\$((i+1)); [ "\$i" -lt 400 ] || exit 1; done
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
key left
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell rm -f "$work/pref-card/Roms/Game Boy (GB)/Alpha.gb"
shell printf x > "$work/pref-fail-gate"
key back
key up
key search
wait screen=details row=0 pstate=notsaved pemu=mgba
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-fail-gate" \
	ZLYME_UI_PREFS_HELD="$work/pref-held" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-one-fail "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-one-fail.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the failed game was rewritten"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the successful game was erased by the failed game"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Alpha.gb"

printf 'zlyme-prefs 1\n%s\t%s\t%s\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte \
	uuid-pref 'Roms/Game Boy (GB)/Beta.gb' gambatte > "$work/prefdir/prefs.tsv"
mkdir -p "$work/pref-sync"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-before.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
key back
key up
key search
wait screen=details row=0 pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-before "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-before.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "mgba" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the request captured before the second game was lost"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice queued before dequeue did not coalesce"

printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-after-capture.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-after-capture "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-after-capture.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice accepted after capture did not replace the executing save"
cat > "$work/pref-after-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-after-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-after-restart.txt" key
printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-prepared.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-prepared "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-prepared.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice accepted during publication preparation was lost"
printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-published.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-published "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-published.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice accepted after publication was certified by the older save"
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-published-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-after-restart.txt" key

mkdir -p "$work/id-dash/Roms/Game Boy (GB)" "$work/id-empty/Roms/Game Boy (GB)" \
	"$work/id-a/Roms/Game Boy (GB)" "$work/id-b/Roms/Game Boy (GB)"
printf 'x\n' > "$work/id-dash/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/id-empty/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/id-a/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/id-b/Roms/Game Boy (GB)/Alpha.gb"
printf '%s\n' "$work/id-dash" > "$work/id-dash-libs"
printf '%s\t%s\n' "$work/id-dash" - > "$work/id-dash-vol"
printf '%s\n' 4 > "$work/id-gen"
rm -f "$work/prefdir/prefs.tsv"
cat > "$work/pref-dash.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
key back
key search
wait screen=details pstate=default pemu=gambatte
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-dash "$work/id-dash" "$work/id-dash-libs" "$work/id-gen" "$work/id-dash-vol" "$work/pref-dash.txt" key
[ ! -e "$work/next" ] || fail "a missing volume id launched"
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "a missing volume id was written"
cat > "$work/pref-dash-restart.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-dash-restart "$work/id-dash" "$work/id-dash-libs" "$work/id-gen" "$work/id-dash-vol" "$work/pref-dash-restart.txt" key
printf '%s\n' "$work/id-empty" > "$work/id-empty-libs"
printf '%s\t%s\n' /unused-library uuid-other > "$work/id-empty-vol"
cat > "$work/pref-empty.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-empty "$work/id-empty" "$work/id-empty-libs" "$work/id-gen" "$work/id-empty-vol" "$work/pref-empty.txt" key
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "an absent volume id was written"
printf '%s\n%s\n' "$work/id-a" "$work/id-b" > "$work/id-both-libs"
printf '%s\t%s\n%s\t%s\n' "$work/id-a" shared-uuid "$work/id-b" shared-uuid > "$work/id-both-vol"
cat > "$work/pref-ambiguous.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
key back
key down
key search
wait screen=details row=1 pstate=default pemu=gambatte
key back
key up
key search
wait screen=details row=0 pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-ambiguous "$work/id-a" "$work/id-both-libs" "$work/id-gen" "$work/id-both-vol" "$work/pref-ambiguous.txt" key
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "an ambiguous volume id was written"

printf 'zlyme-recents 1\n%s\t%s\t%s\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' aa \
	uuid-other 'Roms/Game Boy (GB)/Alpha.gb' bb > "$work/prefdir/recents.tsv"
rm -f "$work/prefdir/prefs.tsv"
cat > "$work/pref-recents.txt" << EOF
wait screen=library ready=1 recents=1
key confirm
wait screen=recents row=0
key search
wait screen=details pemu=gambatte
key back
wait screen=recents row=0
key down
wait screen=recents row=1
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_RECENTS="$work/prefdir/recents.tsv" \
	ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-recents "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-recents.txt" key
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-recents-launch.txt" << EOF
wait screen=library ready=1 recents=1
key confirm
wait screen=recents row=0
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_RECENTS="$work/prefdir/recents.tsv" \
	ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-recents-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-recents-launch.txt" key
assert_launch "direct Recents launch" "Alpha.gb"

mkdir -p "$work/shift-card/Roms/Game Boy (GB)"
printf 'x\n' > "$work/shift-card/Roms/Game Boy (GB)/Alpha.gb"
printf '%s\n' "$work/shift-card" > "$work/shift-libs"
printf '%s\n' 4 > "$work/shift-gen"
printf '%s\t%s\n' "$work/shift-card" uuid-shift > "$work/shift-vol"
printf 'zlyme-recents 1\n%s\t%s\t%s\nend\n' \
	uuid-shift 'Roms/Game Boy (GB)/Alpha.gb' aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa > "$work/shift-recents.tsv"
rm -f "$work/shift-held"
mkfifo "$work/shift-gate"
cat > "$work/shift-recents.txt" << EOF
wait screen=library ready=1 recents=0 row=0 focus=content
shell i=0; while [ ! -f "$work/shift-held" ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key left
wait focus=rail row=0
shell printf x > "$work/shift-gate"
wait recents=1 focus=rail row=1
key right
wait focus=content row=1
key confirm
wait screen=games row=0
quit
EOF
ZLYME_UI_RECENTS="$work/shift-recents.tsv" ZLYME_UI_RECENTS_GATE="$work/shift-gate" \
	ZLYME_UI_RECENTS_HELD="$work/shift-held" \
	run_script shift-recents "$work/shift-card" "$work/shift-libs" "$work/shift-gen" "$work/shift-vol" \
	"$work/shift-recents.txt" key

# Session error modal: consume the record, block navigation, dismiss, then Details, Quick Menu, and return.
mkdir -p "$work/err-card/Roms/Game Boy (GB)"
printf 'game\n' > "$work/err-card/Roms/Game Boy (GB)/alpha.gb"
printf '%s\n' "$work/err-card" > "$work/err-libs"
printf '%s\n' 1 > "$work/err-gen"
printf '%s\t%s\n' "$work/err-card" uuid-err > "$work/err-vol"
printf 'zlyme-ui-error 1\nkind=launch-rejected\nend\n' > "$work/ui-error"
err_boxes=$(mktemp -d /tmp/zlyme-ui-visual/frames.XXXXXXXX)
cat > "$work/session-error.txt" << EOF
wait screen=library ready=1 err=1 errmsg=Launch rejected
boxes $err_boxes/session-error.boxes
key down
wait screen=library row=0 err=1
key menu
wait screen=library err=1
key confirm
wait screen=library err=0
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key menu
wait screen=quick
key menu
wait screen=details
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_ERROR="$work/ui-error" ZLYME_UI_RETURN="$work/no-ui-return" \
	run_script session-error "$work/err-card" "$work/err-libs" "$work/err-gen" "$work/err-vol" \
	"$work/session-error.txt" key
[ ! -e "$work/ui-error" ] || fail "the session error record was left in place"
python3 - "$err_boxes/session-error.boxes" << 'PY' || fail "the session error panel was not rendered"
import sys
boxes = {}
for line in open(sys.argv[1], encoding="utf-8"):
    parts = line.split()
    if len(parts) == 5:
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
panel = boxes.get("session-error-panel")
overlay = boxes.get("session-error")
if overlay is None or panel is None:
    raise SystemExit("session error boxes missing")
if overlay[2] < 640 or overlay[3] < 480:
    raise SystemExit("session error overlay is not the 640x480 frame")
if panel[2] != 480 or panel[3] <= 0:
    raise SystemExit("session error panel geometry is wrong")
PY

printf 'zlyme-ui-error 1\nkind=pak-failed\nend\n' > "$work/ui-error"
printf 'library=%s\nrelative=%s\nvolume=%s\ntag=%s\ngeneration=%s\n' \
	"$work/err-card" 'Roms/Game Boy (GB)/alpha.gb' uuid-err GB 1 > "$work/ui-return"
cat > "$work/session-error-return.txt" << 'EOF'
wait err=1 errmsg=Game could not start
wait screen=games held=0 err=1
key confirm
wait screen=games held=0 err=0
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_ERROR="$work/ui-error" ZLYME_UI_RETURN="$work/ui-return" \
	run_script session-error-return "$work/err-card" "$work/err-libs" "$work/err-gen" "$work/err-vol" \
	"$work/session-error-return.txt" key
[ ! -e "$work/ui-error" ] || fail "the pak-failed record was left in place"
assert_no_launch "session error dismiss on Games"

printf '#!/bin/sh\nexit 0\n' > "$work/musicplayer.elf"
chmod 0755 "$work/musicplayer.elf"
printf 'zlyme-ui-error 1\nkind=pak-failed\nend\n' > "$work/ui-error"
printf 'kind=tool\nexe=%s\n' "$work/parity-tools/Music Player.pak/launch.sh" > "$work/ui-return"
mkdir -p "$work/parity-tools/Music Player.pak"
printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/Music Player.pak/launch.sh"
chmod 0755 "$work/parity-tools/Music Player.pak/launch.sh"
cat > "$work/session-tool-error.txt" << 'EOF'
wait ready=1 err=1
wait errmsg=Tool could not start. Confirm opens the native page.
key confirm
wait screen=music
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_ERROR="$work/ui-error" ZLYME_UI_RETURN="$work/ui-return" \
	ZLYME_TOOLS_ROOT="$work/parity-tools" \
	run_script session-tool-error "$work/err-card" "$work/err-libs" "$work/err-gen" "$work/err-vol" \
	"$work/session-tool-error.txt" key
[ ! -e "$work/ui-return" ] || fail "the tool return record was left in place"
[ ! -e "$work/ui-error" ] || fail "the tool pak-failed record was left in place"

# An m3u stays one row. Details lists only validated discs. Launch keeps
# the playlist path unless a disc is selected. A cue does not list its tracks as discs.
mkdir -p "$work/m3u-card/Roms/Sony PlayStation (PS)" "$work/paks/PS.pak"
printf 'disc1\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\nMissing.img\n../escape.img\n/tmp/abs.img\n' \
	> "$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u"
printf 'FILE "Track.bin" BINARY\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Game.cue"
printf 'track\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Track.bin"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$work/paks/PS.pak/launch.sh"
chmod 0755 "$work/paks/PS.pak/launch.sh"
: > "$work/cores/pcsx_rearmed_libretro.so"
printf '%s\n' "$work/m3u-card" > "$work/m3u-libs"
printf '%s\n' 1 > "$work/m3u-gen"
printf '%s\t%s\n' "$work/m3u-card" uuid-m3u > "$work/m3u-vol"
cat > "$work/m3u.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=-
key back
wait screen=games
key down
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
shot $visual_dir/m3u-details.png
boxes $visual_dir/m3u-details.boxes
wait pstate=default pemu=pcsx_rearmed
key down
key down
key down
key down
key down
key confirm
EOF
run_script m3u "$work/m3u-card" "$work/m3u-libs" "$work/m3u-gen" "$work/m3u-vol" "$work/m3u.txt" key
assert_launch "m3u playlist" "$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u"
grep -F 'rom='"$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u" "$work/next.meta" >/dev/null \
	|| fail "the m3u launch metadata named another disc ($(cat "$work/next.meta"))"
[ -s "$visual_dir/m3u-details.png" ] || fail "the m3u details screenshot was not written"
echo "zlyme-ui m3u details: $visual_dir/m3u-details.png"
cat > "$work/m3u-disc.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key down
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
key down
key down
key down
key down
key down
key down
key right
key up
key confirm
EOF
run_script m3u-disc "$work/m3u-card" "$work/m3u-libs" "$work/m3u-gen" "$work/m3u-vol" "$work/m3u-disc.txt" key
assert_launch "m3u selected disc" "$work/m3u-card/Roms/Sony PlayStation (PS)/Disc1.img"
grep -F 'relative=Roms/Sony PlayStation (PS)/Disc1.img' "$work/next.meta" >/dev/null \
	|| fail "the selected disc launch did not keep the disc identity ($(cat "$work/next.meta"))"
rm -f "$work/next" "$work/next.meta"
cat > "$work/m3u-back.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key down
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
key down
key down
key down
key down
key down
key down
key right
key back
wait screen=games
key confirm
EOF
run_script m3u-back "$work/m3u-card" "$work/m3u-libs" "$work/m3u-gen" "$work/m3u-vol" "$work/m3u-back.txt" key
assert_launch "m3u after leaving Options" "$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u"
grep -F 'Disc1.img' "$work/next" >/dev/null && fail "a leftover disc selection launched a member after Back"

# A long playlist keeps Launch and Back inside the 640×480 panel.
mkdir -p "$work/long-card/Roms/Sony PlayStation (PS)"
i=1
: > "$work/long-card/Roms/Sony PlayStation (PS)/Long.m3u"
while [ "$i" -le 8 ]; do
	printf 'disc\n' > "$work/long-card/Roms/Sony PlayStation (PS)/D$i.img"
	printf 'D%s.img\n' "$i" >> "$work/long-card/Roms/Sony PlayStation (PS)/Long.m3u"
	i=$((i + 1))
done
printf '%s\n' "$work/long-card" > "$work/long-libs"
printf '%s\n' 1 > "$work/long-gen"
printf '%s\t%s\n' "$work/long-card" uuid-long > "$work/long-vol"
cat > "$work/long.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=D1.img|D2.img|D3.img|D4.img|D5.img|D6.img|D7.img|D8.img
boxes $visual_dir/m3u-long.boxes
shot $visual_dir/m3u-long.png
key back
wait screen=games
quit
EOF
run_script m3u-long "$work/long-card" "$work/long-libs" "$work/long-gen" "$work/long-vol" "$work/long.txt" key
assert_no_launch "long m3u details"
python3 - "$visual_dir/m3u-long.boxes" << 'PY' || fail "Launch or Back left the 640×480 display"
import sys
boxes = {}
for line in open(sys.argv[1]):
    parts = line.split()
    if len(parts) == 5:
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
found = False
for name, box in boxes.items():
    if name.startswith("value-row") or name.startswith("row"):
        found = True
        x, y, w, h = box
        if y < 0 or y + h > 480 or x < 0 or x + w > 640:
            raise SystemExit(name + " left the display")
if not found:
    raise SystemExit("options rows missing")
PY
[ -s "$visual_dir/m3u-long.png" ] || fail "the long m3u details screenshot was not written"
echo "zlyme-ui m3u long details: $visual_dir/m3u-long.png"

# A later publication of the same root and UUID must not keep the old disc list.
mkdir -p "$work/fresh-card/Roms/Sony PlayStation (PS)"
printf 'disc1\n' > "$work/fresh-card/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/fresh-card/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\n' > "$work/fresh-card/Roms/Sony PlayStation (PS)/List.m3u"
printf '%s\n' "$work/fresh-card" > "$work/fresh-libs"
printf '%s\n' 1 > "$work/fresh-gen"
printf '%s\t%s\n' "$work/fresh-card" uuid-fresh > "$work/fresh-vol"
cat > "$work/fresh.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
shot $visual_dir/m3u-fresh-before.png
shell printf 'Disc2.img\nDisc1.img\n' > "\$CARD/Roms/Sony PlayStation (PS)/List.m3u" && printf '%s\n' 2 > "\$GEN"
wait screen=details held=0 discs=Disc2.img|Disc1.img
shot $visual_dir/m3u-fresh-after.png
key back
wait screen=games
quit
EOF
run_script m3u-fresh "$work/fresh-card" "$work/fresh-libs" "$work/fresh-gen" "$work/fresh-vol" "$work/fresh.txt" key
assert_no_launch "fresh m3u details"
[ -s "$visual_dir/m3u-fresh-after.png" ] || fail "the refreshed m3u details screenshot was not written"
echo "zlyme-ui m3u fresh details: $visual_dir/m3u-fresh-after.png"

# A finished worker for the previous playlist must not replace the new selection.
mkdir -p "$work/swap-card/Roms/Sony PlayStation (PS)"
printf 'a1\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/A1.img"
printf 'a2\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/A2.img"
printf 'b1\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/B1.img"
printf 'A1.img\nA2.img\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/Alpha.m3u"
printf 'B1.img\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/Beta.m3u"
printf '%s\n' "$work/swap-card" > "$work/swap-libs"
printf '%s\n' 1 > "$work/swap-gen"
printf '%s\t%s\n' "$work/swap-card" uuid-swap > "$work/swap-vol"
cat > "$work/swap.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0
key back
wait screen=games
key down
key search
wait screen=details held=0 discs=B1.img
shot $visual_dir/m3u-swap.png
key back
wait screen=games
quit
EOF
run_script m3u-swap "$work/swap-card" "$work/swap-libs" "$work/swap-gen" "$work/swap-vol" "$work/swap.txt" key
assert_no_launch "swapped m3u details"
[ -s "$visual_dir/m3u-swap.png" ] || fail "the swapped m3u details screenshot was not written"
echo "zlyme-ui m3u swap details: $visual_dir/m3u-swap.png"

# A remounted card with a new UUID must not restore the previous disc list from the path.
mkdir -p "$work/remount-card/Roms/Sony PlayStation (PS)"
printf 'old\n' > "$work/remount-card/Roms/Sony PlayStation (PS)/Old.img"
printf 'new\n' > "$work/remount-card/Roms/Sony PlayStation (PS)/New.img"
printf 'Old.img\n' > "$work/remount-card/Roms/Sony PlayStation (PS)/List.m3u"
printf '%s\n' "$work/remount-card" > "$work/remount-libs"
printf '%s\n' 1 > "$work/remount-gen"
printf '%s\t%s\n' "$work/remount-card" uuid-old > "$work/remount-vol"
cat > "$work/remount.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=Old.img
shell printf 'New.img\n' > "\$CARD/Roms/Sony PlayStation (PS)/List.m3u" && printf '%s\t%s\n' "\$CARD" uuid-new > "\$VOL" && printf '%s\n' 2 > "\$GEN"
wait screen=details held=1 discs=-
shot $visual_dir/m3u-remount.png
key back
wait screen=games held=1
quit
EOF
run_script m3u-remount "$work/remount-card" "$work/remount-libs" "$work/remount-gen" "$work/remount-vol" "$work/remount.txt" key
assert_no_launch "remounted m3u details"
[ -s "$visual_dir/m3u-remount.png" ] || fail "the remounted m3u details screenshot was not written"
echo "zlyme-ui m3u remount details: $visual_dir/m3u-remount.png"

# A stalled Alpha read must not keep Beta from showing its own members.
mkdir -p "$work/hold-card/Roms/Sony PlayStation (PS)"
printf 'a1\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/A1.img"
printf 'b1\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/B1.img"
printf 'A1.img\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/Alpha.m3u"
printf 'B1.img\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/Beta.m3u"
printf '%s\n' "$work/hold-card" > "$work/hold-libs"
printf '%s\n' 1 > "$work/hold-gen"
printf '%s\t%s\n' "$work/hold-card" uuid-hold > "$work/hold-vol"
printf '%s\n' "$work/hold-card/Roms/Sony PlayStation (PS)/Alpha.m3u" > "$work/hold-alpha"
cat > "$work/hold.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=pending
key back
wait screen=games
key down
key search
wait screen=details held=0 discs=B1.img
shot $visual_dir/m3u-overlap.png
shell rm -f "\$HOLD"
wait screen=details held=0 discs=B1.img
shot $visual_dir/m3u-overlap-after.png
key back
wait screen=games
quit
EOF
HOLD="$work/hold-alpha" ZLYME_UI_PLAYLIST_HOLD="$work/hold-alpha" \
	run_script m3u-overlap "$work/hold-card" "$work/hold-libs" "$work/hold-gen" "$work/hold-vol" "$work/hold.txt" key
assert_no_launch "overlap m3u details"
[ -s "$visual_dir/m3u-overlap.png" ] || fail "the overlap m3u details screenshot was not written"
[ -s "$visual_dir/m3u-overlap-after.png" ] || fail "the released overlap screenshot was not written"
echo "zlyme-ui m3u overlap details: $visual_dir/m3u-overlap.png"

# Storage Settings reads the published library snapshot.
mkdir -p "$work/store-card/Roms/Game Boy (GB)" "$work/store-other/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/store-card/Roms/Game Boy (GB)/a.gb"
printf 'rom\n' > "$work/store-other/Roms/Game Boy (GB)/b.gb"
printf '%s\n' "$work/store-card" > "$work/store-libs"
printf '%s\n' 1 > "$work/store-gen"
printf '%s\t%s\n' "$work/store-card" uuid-store > "$work/store-vol"
cat > "$work/store.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store
shot $visual_dir/storage-present.png
boxes $visual_dir/storage-present.boxes
key menu
wait screen=quick
key back
wait screen=storage
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-present "$work/store-card" "$work/store-libs" "$work/store-gen" "$work/store-vol" "$work/store.txt" key
[ -s "$visual_dir/storage-present.png" ] || fail "the present storage screenshot was not written"

printf '%s\n' "$work/store-card" "$work/store-gone" > "$work/store-miss-libs"
printf '%s\n' 1 > "$work/store-miss-gen"
printf '%s\t%s\n%s\t%s\n' "$work/store-card" uuid-store "$work/store-gone" uuid-gone > "$work/store-miss-vol"
cat > "$work/store-miss.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store|$work/store-gone:missing:uuid-gone
shot $visual_dir/storage-missing.png
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-missing "$work/store-card" "$work/store-miss-libs" "$work/store-miss-gen" "$work/store-miss-vol" "$work/store-miss.txt" key
[ -s "$visual_dir/storage-missing.png" ] || fail "the missing storage screenshot was not written"

printf '%s\n' "$work/store-card" "$work/store-other" > "$work/store-amb-libs"
printf '%s\n' 1 > "$work/store-amb-gen"
printf '%s\t%s\n%s\t%s\n' "$work/store-card" uuid-same "$work/store-other" uuid-same > "$work/store-amb-vol"
cat > "$work/store-amb.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:ambiguous|$work/store-other:ok:ambiguous
shot $visual_dir/storage-ambiguous.png
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-ambiguous "$work/store-card" "$work/store-amb-libs" "$work/store-amb-gen" "$work/store-amb-vol" "$work/store-amb.txt" key
[ -s "$visual_dir/storage-ambiguous.png" ] || fail "the ambiguous storage screenshot was not written"

printf '%s\n' "$work/store-card" > "$work/store-chg-libs"
printf '%s\n' 1 > "$work/store-chg-gen"
printf '%s\t%s\n' "$work/store-card" uuid-store > "$work/store-chg-vol"
cat > "$work/store-chg.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store
shell printf '%s\n' "\$CARD" "$work/store-other" > "\$LIBS" && printf '%s\t%s\n%s\t%s\n' "\$CARD" uuid-store "$work/store-other" uuid-other > "\$VOL" && printf '%s\n' 2 > "\$GEN"
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store|$work/store-other:ok:uuid-other
shot $visual_dir/storage-changed.png
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-changed "$work/store-card" "$work/store-chg-libs" "$work/store-chg-gen" "$work/store-chg-vol" "$work/store-chg.txt" key
[ -s "$visual_dir/storage-changed.png" ] || fail "the changed storage screenshot was not written"

mkdir -p "$work/store-empty-sys"
cat > "$work/store-catalog.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=storage ready=1 storage=-
shot $visual_dir/storage-catalog.png
key back
wait screen=settings-page settings=System
quit
EOF
ZLYME_UI_SYSTEMS="$work/store-empty-sys" \
	run_script storage-catalog "$work/store-card" "$work/store-libs" "$work/store-gen" "$work/store-vol" "$work/store-catalog.txt" key
[ -s "$visual_dir/storage-catalog.png" ] || fail "the catalog-failure storage screenshot was not written"
echo "zlyme-ui storage: $visual_dir/storage-present.png"

# Controllers Settings reads the existing status commands off the frame thread.
mkdir -p "$work/ctrl-card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/ctrl-card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/ctrl-card" > "$work/ctrl-libs"
printf '%s\n' 1 > "$work/ctrl-gen"
printf '%s\t%s\n' "$work/ctrl-card" uuid-ctrl > "$work/ctrl-vol"
cat > "$work/ctrl.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
shot $visual_dir/controllers-list.png
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=on:virtual:composite0:cal cal=left-valid
shot $visual_dir/controllers-present.png
boxes $visual_dir/controllers-present.boxes
key menu
wait screen=quick
key back
wait screen=values
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-present "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl.txt" key
[ -s "$visual_dir/controllers-present.png" ] || fail "the present controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' unavailable
EOF
cat > "$work/ctrl-unavail.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=unavailable:cal
shot $visual_dir/controllers-unavailable.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-unavailable "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-unavail.txt" key
[ -s "$visual_dir/controllers-unavailable.png" ] || fail "the unavailable controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=0 builtin=released'
EOF
cat > "$work/ctrl-released.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=off:released:-:cal
shot $visual_dir/controllers-released.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-released "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-released.txt" key
[ -s "$visual_dir/controllers-released.png" ] || fail "the released controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
printf '%s\n' 'extra leftover line'
EOF
cat > "$work/ctrl-multi.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=unreadable:cal
shot $visual_dir/controllers-multiline.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-multiline "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-multi.txt" key
[ -s "$visual_dir/controllers-multiline.png" ] || fail "the multiline controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'not a status line'
EOF
cat > "$work/ctrl-bad.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=unreadable:cal
shot $visual_dir/controllers-malformed.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-malformed "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-bad.txt" key
[ -s "$visual_dir/controllers-malformed.png" ] || fail "the malformed controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
exit 1
EOF
cat > "$work/ctrl-fail.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=unreadable:cal
shot $visual_dir/controllers-failed.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-failed "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-fail.txt" key
[ -s "$visual_dir/controllers-failed.png" ] || fail "the failed controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf 'manage=1 builtin=virtual devices=composite0\001\n'
EOF
cat > "$work/ctrl-ctrl.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=unreadable:cal
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-control "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices='
EOF
run_script controllers-empty-devices "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual manage=0 builtin=released'
EOF
run_script controllers-duplicate "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
sleep 3
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
run_script controllers-timeout "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
i=0
while [ "$i" -lt 300 ]; do
	printf 'x'
	i=$((i + 1))
done
printf '\n'
EOF
run_script controllers-truncated "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left /tmp/joypad.config'
printf '%s\n' 'not a calibration'
printf '%s\n' 'active-left'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_saved_zero=103'
printf '%s\n' 'x_runtime_zero=103'
printf '%s\n' 'x_max=223'
printf '%s\n' 'x_source=saved'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_saved_zero=139'
printf '%s\n' 'y_runtime_zero=139'
printf '%s\n' 'y_max=239'
printf '%s\n' 'y_source=saved'
printf '%s\n' 'persistent-right /tmp/joypad_right.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-right'
printf '%s\n' 'x_min=17'
printf '%s\n' 'x_saved_zero=112'
printf '%s\n' 'x_runtime_zero=112'
printf '%s\n' 'x_max=203'
printf '%s\n' 'x_source=runtime'
printf '%s\n' 'y_min=49'
printf '%s\n' 'y_saved_zero=138'
printf '%s\n' 'y_runtime_zero=138'
printf '%s\n' 'y_max=226'
printf '%s\n' 'y_source=runtime'
printf '%s\n' 'persistent-deadzone /tmp/deadzone.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-deadzone-left'
printf '%s\n' '8'
printf '%s\n' 'active-deadzone-right'
printf '%s\n' '8'
EOF
cat > "$work/ctrl-badcal.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=on:virtual:composite0:cal cal=left-invalid
shot $visual_dir/controllers-badcal.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-badcal "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-badcal.txt" key
[ -s "$visual_dir/controllers-badcal.png" ] || fail "the malformed calibration screenshot was not written"

cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left /tmp/joypad.config'
printf '%s\n' 'active-left'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_saved_zero=103'
printf '%s\n' 'x_runtime_zero=103'
printf '%s\n' 'x_max=223'
printf '%s\n' 'x_source=saved'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_saved_zero=139'
printf '%s\n' 'y_runtime_zero=139'
printf '%s\n' 'y_max=239'
printf '%s\n' 'y_source=saved'
printf '%s\n' 'persistent-right /tmp/joypad_right.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-right'
printf '%s\n' 'x_min=17'
printf '%s\n' 'x_saved_zero=112'
printf '%s\n' 'x_runtime_zero=112'
printf '%s\n' 'x_max=203'
printf '%s\n' 'x_source=runtime'
printf '%s\n' 'y_min=49'
printf '%s\n' 'y_saved_zero=138'
printf '%s\n' 'y_runtime_zero=138'
printf '%s\n' 'y_max=226'
printf '%s\n' 'y_source=runtime'
printf '%s\n' 'persistent-deadzone /tmp/deadzone.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-deadzone-left'
printf '%s\n' '8'
printf '%s\n' 'active-deadzone-right'
printf '%s\n' '8'
EOF
cat > "$work/ctrl-emptycal.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=on:virtual:composite0:cal cal=left-invalid
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-emptycal "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-emptycal.txt" key

# The restore helper rejects CR-contaminated values. Values must not call that file valid.
printf 'x_min=2\r\nx_max=223\r\ny_min=25\r\ny_max=239\r\nx_zero=103\r\ny_zero=139\r\n' > "$work/joypad-crlf.config"
awk 'BEGIN{p=1} /^show\(\)/{exit} {print}' "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-gamepad-cal" > "$work/parse-cal.sh"
printf '\nparse_cal "$1"\n' >> "$work/parse-cal.sh"
if sh "$work/parse-cal.sh" "$work/joypad-crlf.config" >/dev/null 2>"$work/parse-cal.err"; then
	fail "the restore helper accepted a CRLF calibration file"
fi
grep -F 'invalid value for x_min' "$work/parse-cal.err" >/dev/null || fail "the restore helper did not reject the CRLF value ($(cat "$work/parse-cal.err"))"
cat > "$work/zlyme-gamepad-cal" << EOF
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left $work/joypad-crlf.config'
cat "$work/joypad-crlf.config"
printf '%s\n' 'active-left'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_saved_zero=103'
printf '%s\n' 'x_runtime_zero=103'
printf '%s\n' 'x_max=223'
printf '%s\n' 'x_source=saved'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_saved_zero=139'
printf '%s\n' 'y_runtime_zero=139'
printf '%s\n' 'y_max=239'
printf '%s\n' 'y_source=saved'
printf '%s\n' 'persistent-right /tmp/joypad_right.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-right'
printf '%s\n' 'x_min=17'
printf '%s\n' 'x_saved_zero=112'
printf '%s\n' 'x_runtime_zero=112'
printf '%s\n' 'x_max=203'
printf '%s\n' 'x_source=runtime'
printf '%s\n' 'y_min=49'
printf '%s\n' 'y_saved_zero=138'
printf '%s\n' 'y_runtime_zero=138'
printf '%s\n' 'y_max=226'
printf '%s\n' 'y_source=runtime'
printf '%s\n' 'persistent-deadzone /tmp/deadzone.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-deadzone-left'
printf '%s\n' '8'
printf '%s\n' 'active-deadzone-right'
printf '%s\n' '8'
EOF
chmod 0755 "$work/zlyme-gamepad-cal"
cat > "$work/ctrl-crlf.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values controllers=on:virtual:composite0:cal cal=left-invalid
shot $visual_dir/controllers-crlf.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-crlf "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-crlf.txt" key
[ -s "$visual_dir/controllers-crlf.png" ] || fail "the CRLF calibration screenshot was not written"
echo "zlyme-ui controllers: $visual_dir/controllers-present.png"

# Quick Menu volume and brightness adjustments are the native HUD trigger.
# Hardware volume keys stay with zlyme-keylidmon and are not a frontend event.
# The fake commands keep one stored value and change it only after a successful set.
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
store=$0.vol
[ -f "$store" ] || printf '%s\n' 40 > "$store"
if [ "$1" = getSystemVolume ]; then
	if [ -f "$0.slow" ]; then
		sleep 1
	fi
	if [ -f "$0.getfail" ]; then
		exit 1
	fi
	cat "$store"
	exit 0
fi
if [ "$1" = setSystemVolume ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	cur=$(cat "$store")
	case "$2" in
	+5) cur=$((cur + 5)) ;;
	-5) cur=$((cur - 5)) ;;
	*) exit 1 ;;
	esac
	[ "$cur" -lt 0 ] && cur=0
	[ "$cur" -gt 100 ] && cur=100
	printf '%s\n' "$cur" > "$store"
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
store=$0.step
[ -f "$store" ] || printf '%s\n' 5 > "$store"
if [ "$1" = get ]; then
	if [ -f "$0.getfail" ]; then
		exit 1
	fi
	cat "$store"
	exit 0
fi
if [ "$1" = adjust ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	cur=$(cat "$store")
	case "$2" in
	+1) cur=$((cur + 1)) ;;
	-1) cur=$((cur - 1)) ;;
	*) exit 1 ;;
	esac
	[ "$cur" -lt 0 ] && cur=0
	[ "$cur" -gt 10 ] && cur=10
	printf '%s\n' "$cur" > "$store"
	exit 0
fi
if [ "$1" = unblank ] || [ "$1" = blank ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-brightness"
rm -f "$work/zlyme-audio.fail" "$work/zlyme-audio.getfail" "$work/zlyme-audio.slow" \
	"$work/zlyme-brightness.fail" "$work/zlyme-brightness.getfail"
printf '%s\n' 40 > "$work/zlyme-audio.vol"
printf '%s\n' 5 > "$work/zlyme-brightness.step"
cat > "$work/hud.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games row=0 focus=content
key menu
wait screen=quick
key right
wait screen=quick qsaved0=saved 45
key left
wait screen=quick qsaved0=saved 40
key down
wait row=1
key right
wait screen=quick qsaved1=saved 6
key left
wait screen=quick qsaved1=saved 5
shell touch "$work/zlyme-brightness.fail"
key right
wait screen=quick qsaved1=saved 5
shell rm -f "$work/zlyme-brightness.fail"
key back
wait screen=games row=0 focus=content
wait hud=none
shell printf '%s\n' 'seq=1' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=45%
shot $visual_dir/hud-volume.png
boxes $visual_dir/hud-volume.boxes
shell sleep 2
wait hud=none
shot $visual_dir/hud-dismissed.png
quit
EOF
run_script hud "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud.txt" key
printf '%s\n' 'seq=9' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
cat > "$work/hud-restart.txt" << EOF
wait screen=library ready=1
wait hud=none
shell printf '%s\n' 'seq=10' 'kind=volume' 'value=50' 'saved=50' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=50%
quit
EOF
run_script hud-restart "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud-restart.txt" key
[ -s "$visual_dir/hud-volume.png" ] || fail "the volume HUD screenshot was not written"
[ -s "$visual_dir/hud-dismissed.png" ] || fail "the dismissed HUD screenshot was not written"
grep -F 'hud 160 361 320 79' "$visual_dir/hud-volume.boxes" >/dev/null || fail "the volume HUD box left the approved 160,40,320 placement ($(grep '^hud ' "$visual_dir/hud-volume.boxes"))"

printf '%s\n' 40 > "$work/zlyme-audio.vol"
touch "$work/zlyme-audio.slow"
cat > "$work/hud-deferred.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick
key right
wait screen=quick qsaved0=saved 45
key back
wait screen=library
wait hud=none
quit
EOF
run_script hud-deferred "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud-deferred.txt" key
grep -F ' qd=1 ' "$work/hud-deferred.err" >/dev/null || fail "a deferred HUD press was not queued ($(tail -n 20 "$work/hud-deferred.err"))"
rm -f "$work/zlyme-audio.slow"
echo "zlyme-ui hud: $visual_dir/hud-volume.png"

cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
if [ "\$1" = link ]; then
	touch "\$0.started"
	sleep 1
	touch "\$0.done"
fi
if [ "\$1" = status ]; then
	printf '%s\n' 'bssid=00:11:22:33:44:55' 'wpa_state=COMPLETED'
	exit 0
fi
printf '%s\n' 'wifi=connected'
EOF
chmod 0755 "$work/zlyme-wifi"
rm -f "$work/zlyme-wifi.started" "$work/zlyme-wifi.done"
cat > "$work/settings-page.txt" << EOF
wait screen=library ready=1
key left
wait screen=library focus=rail
key down
key down
wait screen=settings focus=rail
key right
wait screen=settings focus=content
wait screen=settings row=0
key confirm
wait screen=settings-page
shell sh -c 'i=0; while [ ! -f "\$1.started" ] && [ "\$i" -lt 8 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.started" && test ! -f "\$1.done"' sh "$work/zlyme-wifi"
key back
wait screen=settings row=0
quit
EOF
run_script settings-page "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/settings-page.txt" key
cat > "$work/settings-after-controllers.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values
key back
key back
key back
wait screen=settings row=3
quit
EOF
run_script settings-after-controllers "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/settings-after-controllers.txt" key

mkdir -p "$work/host-tools/RetroArch.pak" "$work/host-tools/Files.pak"
printf '#!/bin/sh\nexit 0\n' > "$work/host-tools/RetroArch.pak/launch.sh"
printf '#!/bin/sh\nexit 0\n' > "$work/host-tools/Files.pak/launch.sh"
cat > "$work/tools-stick.txt" << EOF
wait screen=library ready=1
stick 0 20000
wait screen=library row=0 focus=content
stick 0 0
key left
wait screen=library focus=rail
stick 0 20000
wait screen=tools focus=rail
stick 0 0
key right
wait screen=tools focus=content row=0
stick 0 20000
wait screen=tools row=1
stick 0 0
stick-off
wait screen=tools row=1
stick -20000 0
wait screen=tools focus=rail
stick 0 0
check-absent $work/next
key menu
wait screen=quick
stick 0 20000
wait screen=quick
stick 0 0
key back
wait screen=tools
quit
EOF
ZLYME_TOOLS_ROOT="$work/host-tools" \
	run_script tools-stick "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/tools-stick.txt" key
assert_no_launch "stick navigation"

cat > "$work/dir-repeat.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content row=0
dpad down
wait screen=settings row=1
sleep 350
wait screen=settings row=2
dpad-off
wait screen=settings row=2
stick 0 20000
wait screen=settings row=3
sleep 350
wait screen=settings row=4
stick 0 0
stick-off
wait screen=settings row=4
dpad down
stick 0 20000
wait screen=settings row=5
sleep 350
wait screen=settings row=5
dpad-off
stick 0 0
stick-off
wait screen=settings row=5
key up
key up
wait screen=settings row=3
dpad down
wait screen=settings row=4
key confirm
wait screen=settings-page row=0
sleep 350
wait screen=settings-page row=0
dpad-off
wait screen=settings-page row=0
quit
EOF
run_script dir-repeat "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/dir-repeat.txt" key
assert_no_launch "directional repeat"

printf 'kind=tool\nexe=%s\n' "$work/host-tools/Files.pak/launch.sh" > "$work/ui-return"
cat > "$work/tools-return.txt" << EOF
wait screen=tools focus=content row=7
boxes $visual_dir/tools-return.boxes
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_RETURN="$work/ui-return" ZLYME_TOOLS_ROOT="$work/host-tools" \
	run_script tools-return "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" \
	"$work/tools-return.txt" key
python3 - "$visual_dir/tools-return.boxes" << 'PY' || fail "Tools return left Files off screen"
import sys
rows = []
selected = None
for line in open(sys.argv[1], encoding="utf-8"):
    parts = line.split()
    if len(parts) == 5 and parts[0].startswith("row-"):
        box = tuple(int(part) for part in parts[1:])
        rows.append(box)
print("tools return rows", rows)
if len(rows) != 7:
    raise SystemExit("tools return did not keep seven visible rows")
if rows[-1][1] + rows[-1][3] > 428:
    raise SystemExit("the last visible Tools row left the page")
PY

printf '%s\n' 'seq=20' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
cat > "$work/osd-rapid.txt" << EOF
wait screen=library ready=1
wait hud=none
shell printf '%s\n' 'seq=21' 'kind=volume' 'value=50' 'saved=50' 'effective=unknown' 'status=ok' > "$work/osd"
shell printf '%s\n' 'seq=22' 'kind=volume' 'value=55' 'saved=55' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=55%
shell sleep 2
wait hud=none
shell printf '%s\n' 'seq=22' 'kind=volume' 'value=55' 'saved=55' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=none
shell printf '%s\n' 'seq=23' 'kind=brightness' 'value=failed' 'saved=-1' 'effective=unknown' 'status=failed' > "$work/osd"
wait hud=failed
key menu
wait screen=quick
wait hud=none
shell printf '%s\n' 'seq=24' 'kind=volume' 'value=60' 'saved=60' 'effective=unknown' 'status=ok' > "$work/osd"
wait screen=quick hud=none
key back
wait screen=library
wait hud=none
quit
EOF
run_script osd-rapid "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/osd-rapid.txt" key

# Entering Quick Menu while a hardware HUD is still visible must hide that
# notice in the rendered frame. Closing Quick before 1400 ms must not restore it.
printf '%s\n' 'seq=30' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
cat > "$work/hud-quick.txt" << EOF
wait screen=library ready=1
wait hud=none
shell printf '%s\n' 'seq=31' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=45%
shot $visual_dir/hud-quick-before.png
shell date +%s%3N > "$work/hud-quick.t0"
key menu
wait screen=quick
shot $visual_dir/hud-quick-open.png
wait screen=quick hud=none
key back
wait screen=library
shot $visual_dir/hud-quick-closed.png
wait hud=none
shell date +%s%3N > "$work/hud-quick.t1"
quit
EOF
run_script hud-quick "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud-quick.txt" key
python3 - "$visual_dir" "$work/hud-quick.t0" "$work/hud-quick.t1" << 'PY' || fail "Quick Menu did not suppress the hardware HUD in the rendered frame"
import sys
from PIL import Image
root, t0, t1 = sys.argv[1], sys.argv[2], sys.argv[3]

def orange_fill(path):
    image = Image.open(path).convert("RGB")
    hits = 0
    for y in range(418, 429):
        for x in range(180, 321):
            r, g, b = image.getpixel((x, y))
            if r > 180 and 80 < g < 180 and b < 60:
                hits += 1
    return hits

before = orange_fill(root + "/hud-quick-before.png")
opened = orange_fill(root + "/hud-quick-open.png")
closed = orange_fill(root + "/hud-quick-closed.png")
print("hud-quick orange", before, opened, closed)
if before < 20:
    raise SystemExit("hardware HUD fill was not in the frame before Quick Menu")
if opened != 0:
    raise SystemExit("Quick Menu still rendered the hardware HUD fill")
if closed != 0:
    raise SystemExit("the old hardware HUD returned after Quick Menu closed")
start = int(open(t0, encoding="utf-8").read().strip())
end = int(open(t1, encoding="utf-8").read().strip())
elapsed = end - start
print("hud-quick elapsed_ms", elapsed)
if elapsed >= 1400:
    raise SystemExit("elapsed %d ms" % elapsed)
PY

# Settings drafts, country preservation, and controller graphics.
mkdir -p "$work/set-card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/set-card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/set-card" > "$work/set-libs"
printf '%s\n' 1 > "$work/set-gen"
printf '%s\t%s\n' "$work/set-card" uuid-set > "$work/set-vol"
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
cfg_write() {
	[ -n "${ZLYME_CFG:-}" ] || return 0
	mkdir -p "$ZLYME_CFG/zlyme"
	printf '%s\n' "$2" > "$ZLYME_CFG/zlyme/$1"
}
if [ "$1" = get ]; then
	if [ -f "$0.fail-$2" ]; then
		exit 1
	fi
	if [ -f "$0.lie-$2" ]; then
		cat "$0.lie-$2"
		exit 0
	fi
	if [ -f "$0.$2" ]; then
		cat "$0.$2"
		exit 0
	fi
	printf '%s\n' off
	exit 0
fi
if [ "$1" = set ]; then
	printf '%s\n' "$2=$3" >> "$0.writes"
	if [ -f "$0.fail-set-$2" ]; then
		exit 1
	fi
	printf '%s\n' "$3" > "$0.$2"
	cfg_write "$2" "$3"
	exit 0
fi
if [ "$1" = apply-led ] || [ "$1" = apply-zram ] || [ "$1" = apply-refresh ] || [ "$1" = apply-hdmi-mode ]; then
	if [ -f "$0.fail-$1" ]; then
		exit 1
	fi
	exit 0
fi
if [ "$1" = hdmi-modes ]; then
	if [ -f "$0.hdmi-modes" ]; then
		cat "$0.hdmi-modes"
	fi
	exit 0
fi
if [ "$1" = apply-logs ]; then
	printf '%s\n' started > "$0.apply-logs.started"
	if [ -f "$0.hang-apply-logs" ]; then
		sleep 4
	fi
	printf '%s\n' done > "$0.apply-logs.done"
	if [ -f "$0.fail-apply-logs" ]; then
		exit 1
	fi
	exit 0
fi
if [ "$1" = apply-overlays ]; then
	printf '%s\n' apply-overlays >> "$0.overlays"
	printf '%s\n' started > "$0.apply-overlays.started"
	if [ -f "$0.hang-apply-overlays" ]; then
		sleep 16
	elif [ -f "$0.hang-apply-overlays-short" ]; then
		sleep 3
	fi
	printf '%s\n' done > "$0.apply-overlays.done"
	if [ -f "$0.fail-apply-overlays" ]; then
		exit 1
	fi
	exit 0
fi
exit 1
EOF
printf '%s\n' off > "$work/zlyme-ctl.hdmi"
printf '%s\n' battery > "$work/zlyme-ctl.led"
printf '%s\n' off > "$work/zlyme-ctl.zram"
printf '%s\n' 60 > "$work/zlyme-ctl.refresh"
: > "$work/zlyme-ctl.display_mode"
printf '%s\n' 1280x720 1920x1080 > "$work/zlyme-ctl.hdmi-modes"
printf '%s\n' off > "$work/zlyme-ctl.logs"
printf '%s\n' libmali > "$work/zlyme-ctl.gpu"
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
printf '%s\n' on > "$work/zlyme-ctl.otg"
printf '%s\n' on > "$work/zlyme-ctl.sd2"
cat > "$work/zlyme-bootcfg" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-bootcfg.calls"
case "\$1" in
capture)
	printf 'captured\n' > "\$2"
	exit 0
	;;
dirty)
	[ -f "$work/bootcfg.dirty" ] && exit 0
	exit 1
	;;
esac
exit 2
EOF
chmod 0755 "$work/zlyme-bootcfg"
: > "$work/zlyme-bootcfg.calls"
rm -f "$work/bootcfg.dirty"
cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
case "$1" in
link) printf 'wifi=disconnected\n' ;;
country)
	if [ -n "${2:-}" ]; then
		printf '%s\n' "$2" >> "$0.writes"
		printf '%s\n' "$2" > "$0.code"
		printf '%s\n' "$2"
	else
		cat "$0.code" 2>/dev/null || printf 'FR\n'
	fi ;;
profiles) printf 'network id / ssid / bssid / flags\n' ;;
status) printf 'wpa_state=DISCONNECTED\n' ;;
*) exit 1 ;;
esac
EOF
printf '%s\n' FR > "$work/zlyme-wifi.code"
chmod 0755 "$work/zlyme-ctl" "$work/zlyme-wifi"
cat > "$work/settings-draft.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
wait screen=settings row=3
key confirm
wait settings=System
shot $visual_dir/settings-hdmi-saved.png
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key right
wait settings-draft=1
shot $visual_dir/settings-hdmi-draft.png
key confirm
wait settings-result=verified
wait settings-draft=0
key confirm
wait settings-result=verified
wait settings-draft=0
key right
wait settings-draft=1
key back
wait settings-draft=0
shot $visual_dir/settings-hdmi-cancelled.png
key back
wait screen=settings row=3
key down
key confirm
wait settings=Update
key back
wait screen=settings row=4
key up
key up
key up
key up
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi networks
key down
key confirm
wait settings=Wi-Fi country
shot $visual_dir/settings-country-fr.png
key confirm
wait settings-draft=0
key right
key right
wait settings-draft=1
key confirm
wait settings-result=verified
key back
wait settings=Wi-Fi networks
key back
wait settings=Network
key back
wait screen=settings row=0
key down
key down
key down
key confirm
wait settings=System
key back
wait screen=settings row=3
shell touch "$work/zlyme-ctl.fail-hdmi"
key confirm
wait settings=System
shot $visual_dir/settings-hdmi-unavailable.png
key back
wait screen=settings row=3
shell rm -f "$work/zlyme-ctl.fail-hdmi"
key confirm
wait settings=System
shell touch "$work/zlyme-ctl.fail-apply-led"
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key right
key confirm
wait settings-result=partial
shot $visual_dir/settings-led-partial.png
quit
EOF
run_script settings-draft "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-draft.txt" key
[ "$(grep -c '^hdmi=' "$work/zlyme-ctl.writes")" -eq 1 ] || fail "unchanged HDMI Confirm wrote again"
grep -qx on "$work/zlyme-ctl.hdmi" || fail "HDMI draft was not committed"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 2 ] || fail "HDMI save and unchanged retry did not prepare overlays"
grep -q '^capture ' "$work/zlyme-bootcfg.calls" || fail "Settings entry did not capture boot state"
[ ! -f "$work/zlyme-wifi.writes" ] || [ "$(wc -l < "$work/zlyme-wifi.writes")" -eq 1 ] || fail "country Confirm wrote more than the changed code"
grep -qx US "$work/zlyme-wifi.code" || fail "saved FR country was not preserved until a listed code was chosen"
[ -s "$visual_dir/settings-hdmi-saved.png" ] || fail "HDMI saved screenshot missing"
[ -s "$visual_dir/settings-hdmi-draft.png" ] || fail "HDMI draft screenshot missing"
[ -s "$visual_dir/settings-country-fr.png" ] || fail "saved FR country screenshot missing"

printf '%s\n' libmali > "$work/zlyme-ctl.gpu"
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
printf '%s\n' on > "$work/zlyme-ctl.otg"
printf '%s\n' on > "$work/zlyme-ctl.sd2"
cat > "$work/zlyme-config-backup" << 'EOF'
#!/bin/sh
case "$1" in
status)
	if [ -f "$0.present" ]; then
		printf 'backup=present\n'
	else
		printf 'backup=absent\n'
	fi
	printf 'restore=absent\n'
	;;
backup)
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	if [ -f "$0.hang" ]; then
		sleep 8
		exit 1
	fi
	printf 'backup=staged\n' > "$0.present"
	printf 'backup=staged\n'
	printf 'scope=/storage/.config\n'
	printf 'credentials=included\n'
	;;
*) exit 1 ;;
esac
EOF
chmod 0755 "$work/zlyme-config-backup"
mkdir -p "$work/themes"
cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor" "$work/themes/harbor"
cat > "$work/settings-parity.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools focus=content
shot $visual_dir/tools.png
key left
key down
key right
wait screen=settings focus=content
key confirm
wait settings=Network
shot $visual_dir/settings-network.png
key back
key down
wait screen=settings row=1
key confirm
wait settings=Games
shot $visual_dir/settings-games.png
key back
key down
key down
key confirm
wait screen=settings-page settings=System
shot $visual_dir/settings-system.png
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings-result=verified
shot $visual_dir/settings-backup.png
key down
key confirm
wait settings=Advanced
wait settings-result=read
shot $visual_dir/settings-advanced.png
key right
key confirm
wait settings-result=verified
key back
wait settings=System
key back
wait screen=settings row=3
key up
key confirm
wait screen=appearance
key right
key confirm
wait theme=harbor
key back
wait screen=settings row=2
shot $visual_dir/settings-harbor.png
quit
EOF
run_script settings-parity "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-parity.txt" key
[ -f "$work/zlyme-config-backup.present" ] || fail "Backup now did not write the archive fixture"
grep -qx panfrost "$work/zlyme-ctl.gpu" || fail "Advanced GPU save was not recorded"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 2 ] || fail "GPU save prepared overlays"
grep -q '^capture ' "$work/zlyme-bootcfg.calls" || fail "Settings entry did not capture boot state"

# Overlay flags prepare FDTOVERLAYS. A failed prepare is partial. GPU does not.
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.fail-apply-overlays"
cat > "$work/settings-overlay.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
wait settings-result=partial
shot $visual_dir/settings-overlay-partial.png
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-overlay "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "undervolt preference was not saved after overlay failure"
[ -s "$visual_dir/settings-overlay-partial.png" ] || fail "overlay failure screenshot missing"
rm -f "$work/zlyme-ctl.fail-apply-overlays"

# Failed preference write or readback must not prepare overlays.
printf '%s\n' off > "$work/zlyme-ctl.hdmi"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
: > "$work/zlyme-ctl.fail-set-hdmi"
cat > "$work/settings-save-fail.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key right
key confirm
wait settings-result=failed
key back
wait screen=settings row=3
quit
EOF
run_script settings-save-fail "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-save-fail.txt" key
[ ! -s "$work/zlyme-ctl.overlays" ] || fail "failed preference write prepared overlays"
rm -f "$work/zlyme-ctl.fail-set-hdmi"
printf '%s\n' off > "$work/zlyme-ctl.hdmi"
printf '%s\n' off > "$work/zlyme-ctl.lie-hdmi"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
run_script settings-readback-fail "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-save-fail.txt" key
[ ! -s "$work/zlyme-ctl.overlays" ] || fail "failed saved-value readback prepared overlays"
rm -f "$work/zlyme-ctl.lie-hdmi"

# A saved overlay flag can retry preparation without rewriting the preference.
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
: > "$work/zlyme-ctl.fail-apply-overlays"
cat > "$work/settings-overlay-retry.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
wait settings-result=partial
shell rm -f "$work/zlyme-ctl.fail-apply-overlays"
key confirm
wait settings-result=verified
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-overlay-retry "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay-retry.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "overlay retry lost the saved undervolt preference"
[ "$(grep -c '^undervolt=' "$work/zlyme-ctl.writes")" -eq 1 ] || fail "overlay retry rewrote the saved preference"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 2 ] || fail "overlay retry did not prepare overlays again"

# An accepted overlay apply waits past the old 15 s frontend deadline.
# Leaving Settings does not kill that write. A second Confirm is ignored
# while the worker is still pending. Host _exit is not production shutdown.
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
rm -f "$work/zlyme-ctl.apply-overlays.started" "$work/zlyme-ctl.apply-overlays.done"
: > "$work/zlyme-ctl.hang-apply-overlays"
cat > "$work/settings-overlay-wait.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
shell sh -c 'i=0; while [ ! -f "\$1.apply-overlays.started" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.apply-overlays.started" && test ! -f "\$1.apply-overlays.done"' sh "$work/zlyme-ctl"
key confirm
shell test ! -f "$work/zlyme-ctl.apply-overlays.done"
wait settings-result=verified
shell test -f "$work/zlyme-ctl.apply-overlays.done"
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-overlay-wait "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay-wait.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "slow overlay apply lost the saved undervolt preference"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 1 ] || fail "a pending overlay apply started a second preparation"
[ -f "$work/zlyme-ctl.apply-overlays.done" ] || fail "accepted overlay apply did not wait for completion"
rm -f "$work/zlyme-ctl.hang-apply-overlays"

printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
rm -f "$work/zlyme-ctl.apply-overlays.started" "$work/zlyme-ctl.apply-overlays.done"
: > "$work/zlyme-ctl.hang-apply-overlays-short"
cat > "$work/settings-overlay-leave.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
shell sh -c 'i=0; while [ ! -f "\$1.apply-overlays.started" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.apply-overlays.started" && test ! -f "\$1.apply-overlays.done"' sh "$work/zlyme-ctl"
key back
key back
key back
key back
wait screen=library
shell test -f "$work/zlyme-ctl.apply-overlays.started"
shell test ! -f "$work/zlyme-ctl.apply-overlays.done"
shell sh -c 'i=0; while [ ! -f "\$1.apply-overlays.done" ] && [ "\$i" -lt 80 ]; do sleep 0.25; i=\$((i+1)); done; test -f "\$1.apply-overlays.done"' sh "$work/zlyme-ctl"
key left
key down
key down
key right
wait screen=settings focus=content
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Advanced
wait settings-result=read
quit
EOF
run_script settings-overlay-leave "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay-leave.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "leaving Settings lost the saved undervolt preference"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 1 ] || fail "leaving Settings started or killed the overlay apply"
[ -f "$work/zlyme-ctl.apply-overlays.done" ] || fail "leaving Settings killed the accepted overlay apply"
rm -f "$work/zlyme-ctl.hang-apply-overlays-short"

# Accepted apply-logs also waits for the boot writer.
printf '%s\n' off > "$work/zlyme-ctl.logs"
rm -f "$work/zlyme-ctl.apply-logs.started" "$work/zlyme-ctl.apply-logs.done"
: > "$work/zlyme-ctl.hang-apply-logs"
cat > "$work/settings-logs-wait.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings=Advanced
wait settings-result=read
key down
key down
key down
key down
key down
key right
key confirm
shell sh -c 'i=0; while [ ! -f "\$1.apply-logs.started" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.apply-logs.started" && test ! -f "\$1.apply-logs.done"' sh "$work/zlyme-ctl"
wait settings-result=verified
shell test -f "$work/zlyme-ctl.apply-logs.done"
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-logs-wait "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-logs-wait.txt" key
grep -qx on "$work/zlyme-ctl.logs" || fail "slow apply-logs lost the saved logs preference"
[ -f "$work/zlyme-ctl.apply-logs.done" ] || fail "accepted apply-logs did not wait for completion"
rm -f "$work/zlyme-ctl.hang-apply-logs"
printf '%s\n' off > "$work/zlyme-ctl.logs"

# Backup now must finish this operation. A pre-existing archive is not success.
touch "$work/zlyme-config-backup.present"
touch "$work/zlyme-config-backup.fail"
cat > "$work/settings-backup-fail.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings-result=failed
shot $visual_dir/settings-backup-failed.png
quit
EOF
run_script settings-backup-fail "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-backup-fail.txt" key
[ -f "$work/zlyme-config-backup.present" ] || fail "failed replacement removed the existing backup fixture"
[ -s "$visual_dir/settings-backup-failed.png" ] || fail "failed backup screenshot missing"
rm -f "$work/zlyme-config-backup.fail"

mv "$work/zlyme-config-backup" "$work/zlyme-config-backup.saved"
cat > "$work/settings-backup-missing.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings-result=failed
quit
EOF
run_script settings-backup-missing "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-backup-missing.txt" key
mv "$work/zlyme-config-backup.saved" "$work/zlyme-config-backup"

touch "$work/zlyme-config-backup.hang"
ZLYME_UI_BACKUP_TIMEOUT_MS=800 \
	run_script settings-backup-timeout "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-backup-missing.txt" key
rm -f "$work/zlyme-config-backup.hang"

# Panel refresh and HDMI resolution use the existing zlyme-ctl owner.
printf '%s\n' 60 > "$work/zlyme-ctl.refresh"
: > "$work/zlyme-ctl.display_mode"
: > "$work/zlyme-ctl.writes"
cat > "$work/settings-display-empty.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait settings-result=verified
key back
wait screen=settings row=3
quit
EOF
run_script settings-display-empty "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-display-empty.txt" key
grep -qx 1280x720 "$work/zlyme-ctl.display_mode" || fail "empty HDMI mode was not saved from the shown first mode"
: > "$work/zlyme-ctl.display_mode"
cat > "$work/settings-display.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key right
key confirm
wait settings-result=verified
key down
key right
key confirm
wait settings-result=verified
key back
wait screen=settings row=3
quit
EOF
run_script settings-display "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-display.txt" key
grep -qx 50 "$work/zlyme-ctl.refresh" || fail "panel refresh was not saved"
grep -qx 1920x1080 "$work/zlyme-ctl.display_mode" || fail "HDMI display resolution was not saved"

[ -s "$visual_dir/tools.png" ] || fail "Tools screenshot missing"
[ -s "$visual_dir/settings-network.png" ] || fail "Network screenshot missing"
[ -s "$visual_dir/settings-games.png" ] || fail "Games Settings screenshot missing"
[ -s "$visual_dir/settings-system.png" ] || fail "System screenshot missing"
[ -s "$visual_dir/settings-advanced.png" ] || fail "Advanced screenshot missing"
[ -s "$visual_dir/settings-harbor.png" ] || fail "Harbor Settings screenshot missing"
rm -f "$work/appearance.tsv"

cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
case "$1" in
sticks)
	if [ -f "$0.mode" ]; then
		mode=$(cat "$0.mode")
		case "$mode" in
		missing) echo 'stick test unavailable' >&2; exit 1 ;;
		malformed) printf '%s\n' 'not-a-sample'; exit 0 ;;
		failed) exit 1 ;;
		live) printf '%s\n' 'YL=128 XL=220 YR=30 XR=128'; exit 0 ;;
		range) printf '%s\n' 'YL=10 XL=10 YR=128 XR=128'; exit 0 ;;
		center) printf '%s\n' 'YL=128 XL=128 YR=128 XR=128'; exit 0 ;;
		esac
	fi
	printf '%s\n' 'YL=128 XL=200 YR=40 XR=128'
	exit 0 ;;
deadzone)
	if [ -f "$0.dz" ]; then cat "$0.dz"; else printf '%s\n' '8 8'; fi
	exit 0 ;;
set-deadzone)
	printf '%s %s\n' "$2" "$3" > "$0.dz"
	exit 0 ;;
show)
	printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
	printf '%s\n' 'persistent-left /tmp/joypad.config'
	printf '%s\n' 'x_min=2'
	printf '%s\n' 'x_max=223'
	printf '%s\n' 'y_min=25'
	printf '%s\n' 'y_max=239'
	printf '%s\n' 'x_zero=103'
	printf '%s\n' 'y_zero=139'
	printf '%s\n' 'active-left'
	printf '%s\n' 'x_min=2'
	printf '%s\n' 'x_saved_zero=103'
	printf '%s\n' 'x_runtime_zero=103'
	printf '%s\n' 'x_max=223'
	printf '%s\n' 'x_source=saved'
	printf '%s\n' 'y_min=25'
	printf '%s\n' 'y_saved_zero=139'
	printf '%s\n' 'y_runtime_zero=139'
	printf '%s\n' 'y_max=239'
	printf '%s\n' 'y_source=saved'
	printf '%s\n' 'persistent-right /tmp/joypad_right.config'
	printf '%s\n' '(none)'
	printf '%s\n' 'active-right'
	printf '%s\n' 'x_min=17'
	printf '%s\n' 'x_saved_zero=112'
	printf '%s\n' 'x_runtime_zero=112'
	printf '%s\n' 'x_max=203'
	printf '%s\n' 'x_source=runtime'
	printf '%s\n' 'y_min=49'
	printf '%s\n' 'y_saved_zero=138'
	printf '%s\n' 'y_runtime_zero=138'
	printf '%s\n' 'y_max=226'
	printf '%s\n' 'y_source=runtime'
	printf '%s\n' 'persistent-deadzone /tmp/deadzone.config'
	if [ -f "$0.dz" ]; then
		printf 'left=%s\n' "$(cut -d ' ' -f 1 "$0.dz")"
		printf 'right=%s\n' "$(cut -d ' ' -f 2 "$0.dz")"
	else
		printf '%s\n' '(none)'
	fi
	printf '%s\n' 'active-deadzone-left'
	if [ -f "$0.dz" ]; then cut -d ' ' -f 1 "$0.dz"; else printf '%s\n' 8; fi
	printf '%s\n' 'active-deadzone-right'
	if [ -f "$0.dz" ]; then cut -d ' ' -f 2 "$0.dz"; else printf '%s\n' 8; fi
	exit 0 ;;
esac
exit 1
EOF
chmod 0755 "$work/zlyme-gamepad-cal"
printf '%s\n' live > "$work/zlyme-gamepad-cal.mode"
cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
chmod 0755 "$work/zlyme-input"
cat > "$work/controllers-graphics.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=controllers
shot $visual_dir/controllers-graphics-list.png
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=values
shot $visual_dir/controllers-graphics-values.png
key down
key down
key down
key down
key down
key down
key down
shot $visual_dir/controllers-graphics-values-scroll.png
key back
wait screen=controllers
key up
key up
key up
key up
key up
key up
key up
key up
key confirm
wait screen=controller-tool sticks=live
shot $visual_dir/controllers-sticks.png
shell printf '%s\n' 'LX=12000 LY=-8000 RX=-4000 RY=16000' > "$work/stick-out"
shot $visual_dir/controllers-sticks-offset.png
shell printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"
key back
wait screen=controllers
shell printf '%s\n' range > "$work/zlyme-gamepad-cal.mode"
key down
key confirm
wait screen=controller-tool
shot $visual_dir/controllers-calibrate-range.png
key confirm
shell printf '%s\n' center > "$work/zlyme-gamepad-cal.mode"
shot $visual_dir/controllers-calibrate-center.png
key confirm
key back
wait screen=controllers
key down
key down
key confirm
wait screen=controller-tool sticks=live
shot $visual_dir/controllers-deadzone.png
key right
key confirm
key back
wait screen=controllers
shell printf '%s\n' 'not-a-stick-sample' > "$work/stick-out"
key up
key up
key up
key confirm
wait screen=controller-tool sticks=malformed
shot $visual_dir/controllers-sticks-malformed.png
key back
wait screen=controllers
quit
EOF
run_script controllers-graphics "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/controllers-graphics.txt" key
[ -s "$visual_dir/controllers-sticks.png" ] || fail "live dual-stick screenshot missing"
[ -s "$visual_dir/controllers-calibrate-range.png" ] || fail "calibration range screenshot missing"
[ -s "$visual_dir/controllers-deadzone.png" ] || fail "deadzone screenshot missing"
[ -s "$visual_dir/controllers-graphics-values.png" ] || fail "values screenshot missing"
[ ! -f "$work/joypad.config" ] || fail "calibration preview wrote a persistent file"

cat > "$work/zcrapegoat" << 'EOF'
#!/bin/sh
case "$1" in
--queue-status)
	printf '%s\n' 'state=ok' 'owner=idle' 'running=0' 'total=2' 'done=1' 'failed=0' 'pending=0' 'skipped=1' 'identity=abc'
	exit 0 ;;
--queue-stop)
	printf '%s\n' 'owner=idle' 'requested=0'
	exit 2 ;;
--libraries)
	printf '%s\n' '/tmp/zlyme-lib	uuid-lib'
	exit 0 ;;
--consoles)
	printf '%s\n' 'GB	/tmp/zlyme-lib/Roms/GB'
	exit 0 ;;
--queue-prepare)
	printf '%s\n' 'prepared=1' 'total=2' 'identity=abc'
	exit 0 ;;
--queue-start)
	[ "$2" = abc ] && [ "$3" = uuid-lib ] || exit 2
	printf '%s\n' 'started=1'
	exit 0 ;;
--queue-items)
	printf '%s\n' '1	Game	pending'
	exit 0 ;;
esac
exit 1
EOF
chmod 0755 "$work/zcrapegoat"
cat > "$work/scrape.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key down
key confirm
wait screen=scrape scrape=idle
shot $visual_dir/tools-zcrapegoat.png
key menu
wait screen=quick
key back
wait screen=scrape scrape=idle
shot $visual_dir/tools-zcrapegoat-quick-return.png
key down
key confirm
wait screen=scrape scrape=libraries
shot $visual_dir/tools-zcrapegoat-libraries.png
key confirm
wait screen=scrape scrape=consoles
shot $visual_dir/tools-zcrapegoat-consoles.png
key confirm
wait screen=scrape scrape=mode
shot $visual_dir/tools-zcrapegoat-mode.png
key confirm
wait screen=scrape scrape=skip
shot $visual_dir/tools-zcrapegoat-review.png
key back
wait screen=scrape scrape=idle
key down
key confirm
wait screen=scrape scrape=libraries
key confirm
wait screen=scrape scrape=consoles
key confirm
wait screen=scrape scrape=mode
key down
key right
shot $visual_dir/tools-zcrapegoat-overwrite-choice.png
key confirm
wait screen=scrape scrape=overwrite
shot $visual_dir/tools-zcrapegoat-overwrite.png
key back
wait screen=scrape scrape=idle
key back
wait screen=tools
quit
EOF
run_script scrape-native "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/scrape.txt" key
[ -s "$visual_dir/tools-zcrapegoat.png" ] || fail "native ZcrapeGoat screenshot missing"

cat > "$work/zcrapegoat" << 'EOF'
#!/bin/sh
case "$1" in
--queue-status)
	printf '%s\n' 'state=ok' 'owner=idle' 'running=0' 'total=2' 'done=0' 'failed=0' 'pending=1' 'skipped=1' 'identity=abc'
	exit 0 ;;
--libraries)
	printf '%s\n' '/tmp/zlyme-lib	uuid-lib'
	exit 0 ;;
--consoles)
	printf '%s\n' 'GB	/tmp/zlyme-lib/Roms/GB'
	exit 0 ;;
esac
exit 1
EOF
chmod 0755 "$work/zcrapegoat"
cat > "$work/scrape-replace.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key down
key confirm
wait screen=scrape scrape=idle
key down
key confirm
wait screen=scrape scrape=libraries
key confirm
wait screen=scrape scrape=consoles
key confirm
wait screen=scrape scrape=mode
key confirm
wait screen=scrape scrape=replace
markup $work/scrape-replace.rml
key back
wait screen=scrape scrape=idle
quit
EOF
run_script scrape-replace "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/scrape-replace.txt" key
grep -F 'Replace queue discards unfinished work.' "$work/scrape-replace.rml" >/dev/null ||
	fail "replace-queue confirmation did not warn that unfinished work will be replaced"

# Remaining original Settings actions, restart prompt, Storage helpers,
# and supervised standalone Tools launches.
mkdir -p "$work/parity-card/Roms/Game Boy (GB)" "$work/parity-tools/Music Player.pak" \
	"$work/parity-tools/Moonlight.pak" "$work/parity-tools/ZcrapeGoat.pak" \
	"$work/parity-os/.config/zlyme-ui"
printf 'rom\n' > "$work/parity-card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/parity-card" > "$work/parity-libs"
printf '%s\n' 1 > "$work/parity-gen"
printf '%s\t%s\n' "$work/parity-card" uuid-parity > "$work/parity-vol"
printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/Music Player.pak/launch.sh"
printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/Moonlight.pak/launch.sh"
printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/ZcrapeGoat.pak/launch.sh"
chmod 0755 "$work/parity-tools/Music Player.pak/launch.sh" \
	"$work/parity-tools/Moonlight.pak/launch.sh" \
	"$work/parity-tools/ZcrapeGoat.pak/launch.sh"
printf '#!/bin/sh\nexit 0\n' > "$work/musicplayer.elf"
printf '#!/bin/sh\nexit 0\n' > "$work/zlyme-moonlight-ui"
printf '#!/bin/sh\nexit 0\n' > "$work/zcrapegoat"
chmod 0755 "$work/musicplayer.elf" "$work/zlyme-moonlight-ui" "$work/zcrapegoat"
printf 'zlyme-recents 1\nuuid-parity\tRoms/Game Boy (GB)/a.gb\tabc\nend\n' > "$work/parity-recents.tsv"
cat > "$work/zlyme-bootcfg" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-bootcfg.calls"
case "\$1" in
capture)
	printf 'captured\n' > "\$2"
	exit 0
	;;
dirty)
	[ -f "$work/bootcfg.dirty" ] && exit 0
	exit 1
	;;
esac
exit 2
EOF
chmod 0755 "$work/zlyme-bootcfg"
: > "$work/zlyme-bootcfg.calls"
cat > "$work/zlyme-game-cleanup" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-game-cleanup.calls"
action=\$1
dry=0
[ "\${2:-}" = --dry-run ] && dry=1
if [ "\$action" = recents ]; then
	if [ "\$dry" = 1 ]; then
		printf 'COUNT=1\n'
	else
		printf 'zlyme-recents 1\nend\n' > "$work/parity-recents.tsv"
		printf 'COUNT=1\n'
	fi
	exit 0
fi
printf 'COUNT=0\n'
exit 0
EOF
chmod 0755 "$work/zlyme-game-cleanup"
: > "$work/zlyme-game-cleanup.calls"
cat > "$work/zlyme-reset" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-reset.calls"
[ "\$1" = portmaster ] || exit 1
exit 0
EOF
chmod 0755 "$work/zlyme-reset"
: > "$work/zlyme-reset.calls"
cat > "$work/zlyme-portmaster-root" << EOF
#!/bin/sh
flag="$work/pm-root"
case "\$1" in
list)
	printf '%s\n' /storage
	printf '%s\n' "$work/parity-card"
	;;
get)
	if [ -s "\$flag" ]; then
		cat "\$flag"
	else
		printf '%s\n' /storage
	fi
	;;
set)
	printf '%s\n' "\$2" > "\$flag"
	;;
*) exit 2 ;;
esac
EOF
chmod 0755 "$work/zlyme-portmaster-root"
rm -f "$work/pm-root"
cat > "$work/zlyme-library-populate" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-library-populate.calls"
sleep 2
exit 0
EOF
chmod 0755 "$work/zlyme-library-populate"
: > "$work/zlyme-library-populate.calls"

cat > "$work/settings-cleanup.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key confirm
wait settings=Games
key down
key down
key down
key down
key down
key down
key down
key down
key down
wait settings=Games
key confirm
wait settings-result=read
key confirm
wait settings-result=verified
key down
key down
key down
key down
key confirm
wait settings-result=read
key confirm
wait settings-result=verified
key back
wait screen=settings row=1
key left
wait screen=settings focus=rail
key back
wait screen=library
quit
EOF
ZLYME_UI_RECENTS="$work/parity-recents.tsv" \
	run_script settings-cleanup "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/settings-cleanup.txt" key
grep -q '^recents --dry-run$' "$work/zlyme-game-cleanup.calls" || fail "Clear Recents did not dry-run"
grep -q '^recents$' "$work/zlyme-game-cleanup.calls" || fail "Clear Recents did not apply"
grep -qx 'zlyme-recents 1' "$work/parity-recents.tsv" || fail "Clear Recents did not rewrite native recents"
grep -q '^portmaster$' "$work/zlyme-reset.calls" || fail "Reset PortMaster did not call zlyme-reset"

: > "$work/bootcfg.dirty"
cat > "$work/settings-restart.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content restart=none
key left
wait screen=settings focus=rail
key back
wait restart=ask
key back
wait screen=library restart=none
quit
EOF
run_script settings-restart "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/settings-restart.txt" key
rm -f "$work/bootcfg.dirty"

cat > "$work/storage-actions.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait settings=System
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=storage ready=1 storage=$work/parity-card:ok:uuid-parity
key down
key confirm
wait screen=storage
key down
key confirm
wait screen=storage
key confirm
wait storejob=pending
wait storejob=idle
wait screen=storage
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-actions "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/storage-actions.txt" key
grep -qx "$work/parity-card" "$work/pm-root" || fail "PortMaster location was not saved"
grep -q "$work/parity-card" "$work/zlyme-library-populate.calls" || fail "Create game folders did not call populate"

cat > "$work/tools-standalone.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools focus=content row=0
key down
key down
key down
key down
key down
key down
wait screen=tools row=6
key confirm
quit
EOF
ZLYME_TOOLS_ROOT="$work/parity-tools" \
	run_script tools-standalone "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/tools-standalone.txt" key
grep -q 'Music Player.pak/launch.sh' "$work/next" || fail "Music Player Confirm did not write the standalone launch record"
grep -q 'kind=tool' "$work/next.meta" || fail "Music Player launch record omitted the tool kind"

correction_batch
feature_batch
echo "zlyme-ui host ok"
