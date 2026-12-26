#!/bin/sh
# Capture native ZlymeUI review frames from the automated host renderer.
# This is not the retired interactive preview, and it is not Flip acceptance.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui review: $*" >&2; exit 1; }

sha=$(git -C "$ROOT" rev-parse HEAD)
short=$(git -C "$ROOT" rev-parse --short=8 HEAD)
if [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]; then
	fail "capture requires a clean tracked worktree so the archive SHA matches the source"
fi
out=$ROOT/output/phase-21-review/$short
archive=$out/zlyme-ui-review-$short.zip
[ ! -e "$archive" ] || fail "review archive already exists: $archive"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"

mkdir -p "$work/bin" "$work/card/Roms/Game Boy (GB)" "$work/card/Roms/Game Boy (GB)/.media" \
	"$work/empty/Roms" "$work/themes"
printf 'x\n' > "$work/card/Roms/Game Boy (GB)/Super Mario Land.gb"
printf 'x\n' > "$work/card/Roms/Game Boy (GB)/A Very Long Game Title That Must Stay On One Row.gb"
python3 - "$work/card/Roms/Game Boy (GB)/.media/Super Mario Land.png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
w, h = 116, 320
pixels = bytearray()
for y in range(h):
    pixels.append(0)
    pixels.extend((79, 81, 49) * w)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
printf '%s\n' "$work/card" > "$work/libs"
printf '1\n' > "$work/gen"
printf '%s\tuuid-review\n' "$work/card" > "$work/vol"
printf '%s\n' "$work/empty" > "$work/empty-libs"
printf '%s\tuuid-empty\n' "$work/empty" > "$work/empty-vol"

for tool in zlyme-timezone zlyme-ctl zlyme-update zlyme-preloader zlyme-proxy zlyme-ssh-auth zlyme-samba-auth zlyme-syncthing-gui; do
	cat > "$work/bin/$tool" << 'EOF'
#!/bin/sh
printf '%s\n' off
EOF
	chmod 0755 "$work/bin/$tool"
done
cat > "$work/bin/zlyme-audio" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat > "$work/bin/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
cat > "$work/bin/zlyme-wifi" << 'EOF'
#!/bin/sh
printf '%s\n' 'wifi=connected'
EOF
cat > "$work/bin/zlyme-bluetooth" << 'EOF'
#!/bin/sh
printf '%s\n' 'bluetooth=disconnected'
EOF
cat > "$work/bin/zlyme-led" << 'EOF'
#!/bin/sh
printf '%s\n' 'capacity=82'
printf '%s\n' 'charging=0'
EOF
cat > "$work/bin/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
cat > "$work/bin/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'x_min=2' 'x_max=223' 'y_min=25' 'y_max=239' 'x_zero=103' 'y_zero=139'
EOF
cat > "$work/bin/zlyme-usb-transfer" << 'EOF'
#!/bin/sh
state=$0.state
case "${1:-}" in
status|status-machine)
	st=$(cat "$state" 2>/dev/null || printf 'off\n')
	printf 'state=%s\n' "$st"
	case "$st" in
	waiting) printf 'host=unbound\nresponder=running\n' ;;
	bound) printf 'host=configured\nresponder=running\n' ;;
	esac
	;;
start-owned) printf 'waiting\n' > "$state" ;;
stop-owned) printf 'off\n' > "$state" ;;
*) exit 1 ;;
esac
EOF
printf 'off\n' > "$work/bin/zlyme-usb-transfer.state"
cat > "$work/bin/zcrapegoat" << 'EOF'
#!/bin/sh
case "$1" in
--queue-status)
	printf '%s\n' 'state=ok' 'owner=idle' 'running=0' 'total=2' 'done=1' 'failed=0' 'pending=0' 'skipped=1' 'identity=abc'
	exit 0 ;;
--queue-items)
	printf '%s\n' '1	Game	pending'
	exit 0 ;;
esac
exit 1
EOF
chmod 0755 "$work/bin/"*
printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"

run_tour() {
	name=$1
	script=$2
	renderer=$3
	libs=$4
	vol=$5
	PATH="$work/bin:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work/bin" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_RENDER_DRIVER="$renderer" \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_UI_INPUT=key \
		ZLYME_LIBRARIES_FILE="$libs" \
		ZLYME_BIOS_GENERATION="$work/gen" \
		ZLYME_LIBRARY_VOLUMES="$vol" \
		ZLYME_UI_CLOCK=14:37 \
		ZLYME_UI_STATUS_INTERVAL_MS=80 \
		ZLYME_STICK_OUT="$work/stick-out" \
		timeout --foreground 40 "$work/zlyme-ui" --shell >"$work/$name.out" 2>"$work/$name.err" ||
		fail "$name failed ($(tail -n 20 "$work/$name.err"))"
	if [ "$renderer" = opengl ]; then
		grep -F 'Using SDL renderer: opengl' "$work/$name.err" >/dev/null ||
			fail "$name did not use the OpenGL renderer"
	fi
}

stage=$work/stage
mkdir -p "$stage/accelerated/games" "$stage/accelerated/settings" "$stage/accelerated/controllers" \
	"$stage/accelerated/tools" "$stage/accelerated/quick-menu" "$stage/software-comparison" \
	"$stage/contact-sheets"

cat > "$work/games.txt" << EOF
wait screen=library ready=1
shot $stage/accelerated/games/systems.png
key confirm
wait screen=games ready=1
shot $stage/accelerated/games/rom-list.png
key down
shot $stage/accelerated/games/rom-list-scrolled.png
key search
wait screen=details
shot $stage/accelerated/games/details.png
key back
wait screen=games
shot $stage/accelerated/games/rom-list-return.png
quit
EOF
run_tour games "$work/games.txt" opengl "$work/libs" "$work/vol"

cat > "$work/empty.txt" << EOF
wait screen=library ready=1
shot $stage/accelerated/games/empty-library.png
quit
EOF
run_tour empty "$work/empty.txt" opengl "$work/empty-libs" "$work/empty-vol"

cat > "$work/quick.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0
shot $stage/accelerated/quick-menu/quick-menu.png
wait screen=quick row=0
shot $stage/accelerated/quick-menu/quick-volume.png
key back
wait screen=library
shot $stage/accelerated/quick-menu/return-library.png
quit
EOF
run_tour quick "$work/quick.txt" opengl "$work/libs" "$work/vol"

cat > "$work/settings.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
shot $stage/accelerated/settings/settings-root.png
key confirm
wait screen=appearance
shot $stage/accelerated/settings/appearance.png
key back
key down
key confirm
wait screen=about
shot $stage/accelerated/settings/about.png
key back
key down
key confirm
wait screen=storage
shot $stage/accelerated/settings/storage.png
key back
key down
key confirm
wait screen=controllers
shot $stage/accelerated/controllers/controllers-list.png
key confirm
shot $stage/accelerated/controllers/controllers-values.png
key back
key back
key down
key confirm
wait screen=settings-page settings=Network
shot $stage/accelerated/settings/network.png
key back
key down
key confirm
wait screen=settings-page settings=Audio
shot $stage/accelerated/settings/audio.png
key back
key down
key confirm
wait screen=settings-page settings=System
shot $stage/accelerated/settings/system.png
key back
key down
key confirm
wait screen=settings-page settings=Update
shot $stage/accelerated/settings/update.png
key back
key down
key confirm
wait screen=settings-page settings=Games
shot $stage/accelerated/settings/games.png
key back
key down
key confirm
wait screen=settings-page settings=RetroAchievements
shot $stage/accelerated/settings/retroachievements.png
key back
key down
key confirm
wait screen=settings-page settings=Recovery
shot $stage/accelerated/settings/recovery.png
quit
EOF
run_tour settings "$work/settings.txt" opengl "$work/libs" "$work/vol"

cat > "$work/tools.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
shot $stage/accelerated/tools/tools-root.png
quit
EOF
run_tour tools "$work/tools.txt" opengl "$work/libs" "$work/vol"

cat > "$work/controllers.txt" << EOF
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
wait screen=controllers
shot $stage/accelerated/controllers/controllers-list-revisit.png
key confirm
wait screen=values
shot $stage/accelerated/controllers/controllers-values-revisit.png
key back
key down
key confirm
wait screen=controller-tool sticks=live
shot $stage/accelerated/controllers/sticks-centered.png
quit
EOF
run_tour controllers "$work/controllers.txt" opengl "$work/libs" "$work/vol"
printf '%s\n' 'LX=12000 LY=-8000 RX=-4000 RY=16000' > "$work/stick-out"
cat > "$work/controllers-offset.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings
key down
key down
key down
key confirm
wait screen=controllers
key down
key confirm
wait screen=controller-tool sticks=live
shot $stage/accelerated/controllers/sticks-deflected.png
quit
EOF
run_tour controllers-offset "$work/controllers-offset.txt" opengl "$work/libs" "$work/vol"

cat > "$work/usb.txt" << EOF
wait screen=usb usb=off
shot $stage/accelerated/tools/usb-idle.png
quit
EOF
PATH="$work/bin:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work/bin" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER=opengl \
	ZLYME_UI_SCRIPT="$work/usb.txt" \
	ZLYME_UI_INPUT=key \
	ZLYME_LIBRARIES_FILE="$work/libs" \
	ZLYME_BIOS_GENERATION="$work/gen" \
	ZLYME_LIBRARY_VOLUMES="$work/vol" \
	timeout --foreground 40 setsid --wait "$work/zlyme-ui" --shell --usb-transfer \
	>"$work/usb.out" 2>"$work/usb.err" || fail "usb failed ($(tail -n 20 "$work/usb.err"))"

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
shot $stage/accelerated/tools/zcrapegoat-idle.png
quit
EOF
run_tour scrape "$work/scrape.txt" opengl "$work/libs" "$work/vol"

cat > "$work/software.txt" << EOF
wait screen=library ready=1
shot $stage/software-comparison/systems.png
key confirm
wait screen=games ready=1
shot $stage/software-comparison/rom-list.png
key menu
wait screen=quick
shot $stage/software-comparison/quick-menu.png
quit
EOF
run_tour software "$work/software.txt" software "$work/libs" "$work/vol"

python3 - "$stage" << 'PY'
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
root = Path(sys.argv[1])
groups = {
    "games": list((root / "accelerated/games").glob("*.png")),
    "settings": list((root / "accelerated/settings").glob("*.png")),
    "controllers": list((root / "accelerated/controllers").glob("*.png")),
    "tools": list((root / "accelerated/tools").glob("*.png")),
    "quick-menu": list((root / "accelerated/quick-menu").glob("*.png")),
    "software": list((root / "software-comparison").glob("*.png")),
}
for name, files in groups.items():
    files = sorted(files)
    if not files:
        continue
    thumbs = [Image.open(path).convert("RGB").resize((160, 120)) for path in files]
    cols = min(4, len(thumbs))
    rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 160, rows * 120), (16, 16, 16))
    for i, thumb in enumerate(thumbs):
        sheet.paste(thumb, ((i % cols) * 160, (i // cols) * 120))
    sheet.save(root / "contact-sheets" / f"{name}.png")
print("contact sheets written")
PY

png_count=$(find "$stage" -name '*.png' | wc -l | tr -d ' ')
unique=$(find "$stage" -name '*.png' -exec sha256sum {} \; | awk '{print $1}' | sort -u | wc -l | tr -d ' ')
cat > "$stage/MANIFEST.md" << EOF
# Zlyme UI review $short

Source: \`$sha\`
Logical resolution: 640×480
Primary renderer: OpenGL accelerated host fixture
Software comparison: software renderer, separate directory

Fixtures are synthetic. Dummy OS commands are used. Network, pairing, scraping, playback, USB attachment and HDMI were not exercised on hardware.

Captured accelerated frames cover Games systems, ROM list, scrolled list, details, empty library, Quick Menu, Settings root and retained Settings pages, Controllers list, values and stick diagrams, Tools root, USB idle, and ZcrapeGoat idle.

Requested states that this capture did not reach, or that need a later dedicated fixture, are listed here rather than substituted:

- Disc selection
- Favorites and collection contents
- Search keyboard
- Calibration range and center previews
- USB Transfer waiting, bound and active fixtures
- Overlays catalogue, preview and destination
- ZcrapeGoat running, completion, stop and failure
- Moonlight saved servers, discovery, pairing PIN, application list and stream settings
- Music Player library, folders, playing, paused and podcasts
- Failed operations and confirmations beyond the captured pages

Known limitation: host fixtures are not Miyoo Flip acceptance.
EOF
( cd "$stage" && find . -type f ! -name SHA256SUMS | sort | xargs sha256sum ) > "$stage/SHA256SUMS"
mkdir -p "$out"
python3 - "$stage" "$archive" << 'PY'
import sys, zipfile
from pathlib import Path
stage = Path(sys.argv[1])
archive = Path(sys.argv[2])
with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for path in sorted(stage.rglob("*")):
        if path.is_file():
            zf.write(path, path.relative_to(stage).as_posix())
PY
echo "archive=$archive"
echo "png_count=$png_count"
echo "unique=$unique"
sha256sum "$archive"
ls -l "$archive"
