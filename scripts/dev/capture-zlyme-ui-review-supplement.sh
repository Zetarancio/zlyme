#!/bin/sh
# Supplementary native ZlymeUI review frames from the automated host renderer.
# Reuses host-test fixtures. This is not Flip acceptance.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui review supplement: $*" >&2; exit 1; }

sha=$(git -C "$ROOT" rev-parse HEAD)
short=$(git -C "$ROOT" rev-parse --short=8 HEAD)
if [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]; then
	fail "capture requires a clean tracked worktree so the archive SHA matches the source"
fi
out=$ROOT/output/phase-21-review/$short
archive=$out/zlyme-ui-review-supplement-$short.zip
[ ! -e "$archive" ] || fail "supplement archive already exists: $archive"
[ -f "$out/zlyme-ui-review-$short.zip" ] || [ -f "$ROOT/output/phase-21-review/f724469b/zlyme-ui-review-f724469b.zip" ] ||
	fail "the primary review archive is missing"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"

mkdir -p "$work/bin" "$work/card/Roms/Game Boy (GB)" "$work/card/Roms/Sony PlayStation (PS)" \
	"$work/card/Collections" "$work/music/Album" "$work/podcasts/Show"
printf 'x\n' > "$work/card/Roms/Game Boy (GB)/Super Mario Land.gb"
printf 'x\n' > "$work/card/Roms/Game Boy (GB)/Tetris.gb"
printf '%s\n' 'Roms/Game Boy (GB)/Super Mario Land.gb' > "$work/card/Collections/Favorites.txt"
printf 'disc1\n' > "$work/card/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/card/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\n' > "$work/card/Roms/Sony PlayStation (PS)/List.m3u"
printf '%s\n' "$work/card" > "$work/libs"
printf '1\n' > "$work/gen"
printf '%s\tuuid-review\n' "$work/card" > "$work/vol"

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
mode=$(cat "$0.mode" 2>/dev/null || printf 'idle\n')
printf '%s\n' "mode=$mode"
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'x_min=2' 'x_max=223' 'y_min=25' 'y_max=239' 'x_zero=103' 'y_zero=139'
EOF
cat > "$work/bin/zlyme-usb-transfer" << 'EOF'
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
stop-owned) printf 'off\n' > "$0.state" ;;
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
	printf '%s\n' 'started=1'
	exit 0 ;;
--queue-stop)
	printf '%s\n' 'owner=idle' 'requested=0'
	exit 2 ;;
--queue-items)
	printf '%s\n' '1	Game	pending'
	exit 0 ;;
esac
exit 1
EOF
cat > "$work/bin/zlyme-moonlight-ui" << 'EOF'
#!/bin/sh
case "$1" in
--list-servers) printf 'Lab\t192.0.2.10\n' ;;
--discover) printf 'Found\t192.0.2.11\n' ;;
--pair)
	printf '1234\n' > /tmp/zlyme-moonlight-pin
	printf 'pin=1234\n'
	;;
--list-apps) printf 'Desktop\nSteam\n' ;;
--get-settings) printf 'width=1280\nheight=720\nfps=30\nbitrate=10000\n' ;;
*) exit 0 ;;
esac
EOF
cat > "$work/bin/zlyme-music" << 'EOF'
#!/bin/sh
if [ "$1" = --serve ]; then
	dir=$2
	session=$4
	mkdir -p "$dir"
	printf 'session=%s\ncount=1\n0\tTrack\t%s/Album/Track.mp3\nend\n' "$session" "$3" > "$dir/list"
	printf 'session=%s\nstate=idle\nend\n' "$session" > "$dir/status"
	seq=0
	while [ -d "$dir" ]; do
		if [ -f "$dir/cmd" ]; then
			cmd=$(cat "$dir/cmd")
			rm -f "$dir/cmd"
			seq=$((seq + 1))
			case "$cmd" in
			*play*) printf 'session=%s\nstate=playing\ntitle=Track\nend\n' "$session" > "$dir/status" ;;
			*pause*) printf 'session=%s\nstate=paused\ntitle=Track\nend\n' "$session" > "$dir/status" ;;
			*resume*) printf 'session=%s\nstate=playing\ntitle=Track\nend\n' "$session" > "$dir/status" ;;
			*stop*) exit 0 ;;
			esac
			printf 'session=%s\nseq=%s\nresult=ok\nend\n' "$session" "$seq" > "$dir/ack"
		fi
		sleep 0.05
	done
	exit 0
fi
printf '%s\n' 'state=idle'
EOF
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$work/bin/zlyme-overlays"
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$work/bin/zlyme-overlay"
mkdir -p "$work/ov-raw/GB/480p/Author"
printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"}]}' > "$work/ov-tree.json"
python3 - "$work/ov-raw/GB/480p/Author/Vanilla.png" <<'PY'
import struct, zlib, sys
def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
ihdr = struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(b'\x00\xff\x00\x00')) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
PY
printf 'track\n' > "$work/music/Album/Track.mp3"
printf 'episode\n' > "$work/podcasts/Show/Episode.mp3"
chmod 0755 "$work/bin/"*
printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"
printf 'idle\n' > "$work/bin/zlyme-gamepad-cal.mode"

stage=$work/stage
mkdir -p "$stage/accelerated/games" "$stage/accelerated/controllers" "$stage/accelerated/tools" \
	"$stage/software-comparison" "$stage/contact-sheets"
missing=$work/missing.txt
: > "$missing"

run_tour() {
	name=$1
	script=$2
	renderer=$3
	shift 3
	if PATH="$work/bin:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work/bin" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_RENDER_DRIVER="$renderer" \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_UI_INPUT=key \
		ZLYME_LIBRARIES_FILE="$work/libs" \
		ZLYME_BIOS_GENERATION="$work/gen" \
		ZLYME_LIBRARY_VOLUMES="$work/vol" \
		ZLYME_STICK_OUT="$work/stick-out" \
		ZLYME_UI_CLOCK=14:37 \
		ZLYME_OVERLAYS_TREE="$work/ov-tree.json" \
		ZLYME_OVERLAYS_RAW="$work/ov-raw" \
		ZLYME_OVERLAYS_CACHE="$work/ov-cache" \
		ZLYME_OVERLAY_BIN="$work/bin/zlyme-overlay" \
		ZLYME_OVERLAY_DB="$work/ov.tsv" \
		ZLYME_UI_MUSIC_ROOT="$work/music" \
		ZLYME_UI_PODCAST_ROOT="$work/podcasts" \
		ZLYME_UI_MUSIC_CONTROL="$work/music-ctl" \
		timeout --foreground 40 "$work/zlyme-ui" --shell "$@" >"$work/$name.out" 2>"$work/$name.err"
	then
		if [ "$renderer" = opengl ]; then
			grep -F 'Using SDL renderer: opengl' "$work/$name.err" >/dev/null ||
				printf '%s\n' "$name: OpenGL renderer was not used" >> "$missing"
		fi
	else
		printf '%s\n' "$name: $(tail -n 3 "$work/$name.err" | tr '\n' ' ')" >> "$missing"
	fi
}

require_png() {
	[ -s "$1" ] || printf '%s\n' "missing $1" >> "$missing"
}

cat > "$work/disc.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key confirm
wait screen=details
shot $stage/accelerated/games/disc-selection.png
quit
EOF
run_tour disc "$work/disc.txt" opengl

cat > "$work/search.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
pad search
wait picker=keyboard
shot $stage/accelerated/games/search-keyboard.png
quit
EOF
run_tour search "$work/search.txt" opengl

cat > "$work/collections.txt" << EOF
wait screen=library ready=1
shot $stage/accelerated/games/systems-with-collections.png
key confirm
wait screen=collections ready=1
shot $stage/accelerated/games/collections.png
key confirm
wait screen=collection ready=1
shot $stage/accelerated/games/collection-contents.png
quit
EOF
run_tour collections "$work/collections.txt" opengl

cat > "$work/cal.txt" << EOF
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
key down
key confirm
wait screen=controller-tool
shot $stage/accelerated/controllers/calibration-range.png
key confirm
shell printf '%s\n' center > "$work/bin/zlyme-gamepad-cal.mode"
shot $stage/accelerated/controllers/calibration-center.png
quit
EOF
run_tour calibration "$work/cal.txt" opengl

cat > "$work/usb.txt" << EOF
wait screen=usb usb=off
shot $stage/accelerated/tools/usb-idle.png
key confirm
wait usb=waiting
shot $stage/accelerated/tools/usb-waiting.png
quit
EOF
if PATH="$work/bin:$PATH" \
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
	>"$work/usb.out" 2>"$work/usb.err"
then
	:
else
	printf '%s\n' "usb: $(tail -n 3 "$work/usb.err" | tr '\n' ' ')" >> "$missing"
fi

# Bound state needs a later status sample after the fixture flips to bound.
printf 'bound\n' > "$work/bin/zlyme-usb-transfer.state"
cat > "$work/usb-bound.txt" << EOF
wait screen=usb usb=bound
shot $stage/accelerated/tools/usb-bound.png
quit
EOF
if PATH="$work/bin:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work/bin" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER=opengl \
	ZLYME_UI_SCRIPT="$work/usb-bound.txt" \
	ZLYME_UI_INPUT=key \
	ZLYME_LIBRARIES_FILE="$work/libs" \
	ZLYME_BIOS_GENERATION="$work/gen" \
	ZLYME_LIBRARY_VOLUMES="$work/vol" \
	timeout --foreground 40 setsid --wait "$work/zlyme-ui" --shell --usb-transfer \
	>"$work/usb-bound.out" 2>"$work/usb-bound.err"
then
	:
else
	printf '%s\n' "usb-bound: $(tail -n 3 "$work/usb-bound.err" | tr '\n' ' ')" >> "$missing"
fi

cat > "$work/overlays.txt" << EOF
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
shot $stage/accelerated/tools/overlays-catalogue.png
key confirm
wait overlays=ready
shot $stage/accelerated/tools/overlays-preview.png
key confirm
wait overlays=ready
shot $stage/accelerated/tools/overlays-destination.png
quit
EOF
run_tour overlays "$work/overlays.txt" opengl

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
shot $stage/accelerated/tools/zcrapegoat-config.png
key down
key confirm
wait screen=scrape scrape=libraries
key confirm
wait screen=scrape scrape=consoles
key confirm
wait screen=scrape scrape=mode
key confirm
wait screen=scrape scrape=skip
shot $stage/accelerated/tools/zcrapegoat-review.png
quit
EOF
run_tour scrape "$work/scrape.txt" opengl

cat > "$work/moonlight.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key down
key down
key confirm
wait screen=moonlight moonlight=servers
shot $stage/accelerated/tools/moonlight-servers.png
key down
key confirm
wait moonlight=discover
shot $stage/accelerated/tools/moonlight-discovery.png
key back
wait moonlight=servers
key confirm
wait moonlight=apps
shot $stage/accelerated/tools/moonlight-apps.png
key back
wait moonlight=servers
key down
key down
key down
key confirm
wait moonlight=pin
shot $stage/accelerated/tools/moonlight-pin.png
key back
wait moonlight=servers
key down
key down
key down
key down
key down
key confirm
wait moonlight=settings
shot $stage/accelerated/tools/moonlight-settings.png
quit
EOF
run_tour moonlight "$work/moonlight.txt" opengl

cat > "$work/music.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key down
key down
key down
key confirm
wait screen=music music=library
shot $stage/accelerated/tools/music-folders.png
key confirm
wait music=library
key confirm
wait music=playing
shot $stage/accelerated/tools/music-playing.png
key down
key confirm
wait music=paused
shot $stage/accelerated/tools/music-paused.png
key back
wait music=library
key back
wait music=library
key down
key down
key down
key down
key down
key confirm
wait music=library
shot $stage/accelerated/tools/music-podcasts.png
quit
EOF
run_tour music "$work/music.txt" opengl

require_png "$stage/accelerated/games/disc-selection.png"
require_png "$stage/accelerated/games/search-keyboard.png"
require_png "$stage/accelerated/games/collections.png"
require_png "$stage/accelerated/controllers/calibration-range.png"
require_png "$stage/accelerated/controllers/calibration-center.png"
require_png "$stage/accelerated/tools/usb-waiting.png"
require_png "$stage/accelerated/tools/usb-bound.png"
require_png "$stage/accelerated/tools/overlays-catalogue.png"
require_png "$stage/accelerated/tools/overlays-preview.png"
require_png "$stage/accelerated/tools/overlays-destination.png"
require_png "$stage/accelerated/tools/zcrapegoat-config.png"
require_png "$stage/accelerated/tools/zcrapegoat-review.png"
require_png "$stage/accelerated/tools/moonlight-servers.png"
require_png "$stage/accelerated/tools/moonlight-discovery.png"
require_png "$stage/accelerated/tools/moonlight-apps.png"
require_png "$stage/accelerated/tools/moonlight-pin.png"
require_png "$stage/accelerated/tools/moonlight-settings.png"
require_png "$stage/accelerated/tools/music-folders.png"
require_png "$stage/accelerated/tools/music-playing.png"
require_png "$stage/accelerated/tools/music-paused.png"
require_png "$stage/accelerated/tools/music-podcasts.png"

python3 - "$stage" "$missing" << 'PY'
import sys
from pathlib import Path
from PIL import Image
root = Path(sys.argv[1])
groups = {
    "games": list((root / "accelerated/games").glob("*.png")),
    "controllers": list((root / "accelerated/controllers").glob("*.png")),
    "tools": list((root / "accelerated/tools").glob("*.png")),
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
{
	echo "# Zlyme UI review supplement $short"
	echo
	echo "Source: \`$sha\`"
	echo "Logical resolution: 640×480"
	echo "Primary renderer: OpenGL accelerated host fixture"
	echo
	echo "This archive supplements \`zlyme-ui-review-f724469b.zip\`. The earlier archive was not overwritten."
	echo
	echo "Fixtures are synthetic. Dummy OS commands are used. Network, pairing, scraping, playback, USB attachment and HDMI were not exercised on hardware."
	echo
	echo "Unreachable or failed states:"
	if [ -s "$missing" ]; then
		sed 's/^/- /' "$missing"
	else
		echo "- none recorded by the capture runner"
	fi
	echo
	echo "ZcrapeGoat pending, running, stop and completion are captured only when those fixtures settle."
	echo
	echo "Known limitation: host fixtures are not Miyoo Flip acceptance."
} > "$stage/MANIFEST.md"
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
if [ -s "$missing" ]; then
	echo "zlyme-ui review supplement: some requested frames were not captured" >&2
	cat "$missing" >&2
	exit 1
fi
