#!/bin/sh
# Focused corrective native ZlymeUI review frames.
# Reuses the automated host renderer and existing fixtures.
# This is not Flip acceptance. Earlier review archives stay unchanged.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui review corrective: $*" >&2; exit 1; }

sha=$(git -C "$ROOT" rev-parse HEAD)
short=$(git -C "$ROOT" rev-parse --short=8 HEAD)
if [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]; then
	fail "capture requires a clean tracked worktree so the archive SHA matches the source"
fi
out=$ROOT/output/phase-21-review/$short
archive=$out/zlyme-ui-review-corrective-$short.zip
[ ! -e "$archive" ] || fail "corrective archive already exists: $archive"
[ -f "$ROOT/output/phase-21-review/f724469b/zlyme-ui-review-f724469b.zip" ] ||
	fail "the primary review archive is missing"
[ -f "$ROOT/output/phase-21-review/46630184/zlyme-ui-review-supplement-46630184.zip" ] ||
	fail "the supplementary review archive is missing"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"

# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-music-host-src.sh"
src=$work/music-src
zlyme_music_host_src "$ROOT" "$src" || fail "music-player sources are not in a local build tree"
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-sdl2-image-host.sh"
zlyme_sdl2_image_host_prepare "$ROOT" || fail "host SDL2_image is unavailable"
# shellcheck disable=SC2086
cc -O2 -std=gnu99 -Wall -Wno-unused-parameter \
	-I"$src" -I"$src/audio" -I"$src/include" \
	-I"$src/include/libogg/include" -I"$src/include/libopus/include" \
	-I"$src/include/opusfile/include" \
	-I"$ROOT/package/system/music-player/zlyme_shim" \
	-I"$ZLYME_SDL2_IMAGE_INC" \
	-I"$ROOT/scripts/tests/sdl2_ttf_stub" \
	$(pkg-config --cflags sdl2 samplerate) \
	-o "$work/zlyme-music" \
	"$ROOT/package/system/music-player/zlyme_music.c" \
	"$ROOT/package/system/music-player/zlyme_music_stubs.c" \
	"$src/player.c" "$src/playlist.c" "$src/settings.c" \
	"$src/include/libogg/src/bitwise.c" "$src/include/libogg/src/framing.c" \
	"$src/include/opusfile/src/info.c" "$src/include/opusfile/src/internal.c" \
	"$src/include/opusfile/src/opusfile.c" "$src/include/opusfile/src/stream.c" \
	$(pkg-config --libs sdl2 samplerate opus) $ZLYME_SDL2_IMAGE_LIBS -lfdk-aac -lm -lpthread
LD_LIBRARY_PATH="$ZLYME_SDL2_IMAGE_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export LD_LIBRARY_PATH

mkdir -p "$work/bin" "$work/card/Roms/Game Boy (GB)" "$work/card/Roms/Sony PlayStation (PS)" \
	"$work/card/Collections" "$work/music/Album" "$work/podcasts/Show"
printf 'x\n' > "$work/card/Roms/Game Boy (GB)/Tetris.gb"
printf 'disc1\n' > "$work/card/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/card/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\n' > "$work/card/Roms/Sony PlayStation (PS)/List.m3u"
printf '%s\n' "$work/card" > "$work/libs"
printf '1\n' > "$work/gen"
printf '%s\tuuid-review\n' "$work/card" > "$work/vol"
python3 - "$work/cover-a.png" "$work/cover-b.png" "$work/music/Album/03-plain.wav" "$work/podcasts/Show/Episode.wav" << 'PY'
import struct, sys, zlib
from pathlib import Path
def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
def png(path, rgb):
    raw = b''.join(b'\x00' + bytes(rgb) * 32 for _ in range(32))
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 32, 32, 8, 2, 0, 0, 0))
    data += chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    Path(path).write_bytes(data)
def wav(path):
    rate = 8000
    data = b"\x00\x00" * (rate * 8)
    hdr = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data", len(data))
    open(path, "wb").write(hdr + data)
png(sys.argv[1], (250, 124, 8))
png(sys.argv[2], (32, 96, 200))
wav(sys.argv[3])
wav(sys.argv[4])
PY
command -v ffmpeg >/dev/null 2>&1 || fail "ffmpeg is required for Music artwork captures"
ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=4 -i "$work/cover-a.png" \
	-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
	"$work/music/Album/01-cover-a.mp3" || fail "could not write the first covered track"
ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=550:d=4 -i "$work/cover-b.png" \
	-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
	"$work/music/Album/02-cover-b.mp3" || fail "could not write the second covered track"

cat > "$work/bin/zlyme-audio" << 'EOF'
#!/bin/sh
case "${1:-}" in
getSystemVolume|get) printf '%s\n' 40 ;;
*) printf '%s\n' 40 ;;
esac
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
case "${1:-}" in
sticks)
	mode=$(cat "$0.mode" 2>/dev/null || printf 'range\n')
	case "$mode" in
	missing) echo 'stick test unavailable' >&2; exit 1 ;;
	malformed) printf '%s\n' 'not-a-sample'; exit 0 ;;
	center) printf '%s\n' 'YL=128 XL=128 YR=128 XR=128'; exit 0 ;;
	range)
		n=$(cat "$0.n" 2>/dev/null || printf '0\n')
		n=$((n + 1))
		printf '%s\n' "$n" > "$0.n"
		if [ "$n" -gt 8 ]; then
			printf '%s\n' 'YL=10 XL=10 YR=128 XR=128'
			exit 0
		fi
		case $((n % 4)) in
		0) printf '%s\n' 'YL=10 XL=10 YR=128 XR=128' ;;
		1) printf '%s\n' 'YL=10 XL=240 YR=128 XR=128' ;;
		2) printf '%s\n' 'YL=240 XL=240 YR=128 XR=128' ;;
		*) printf '%s\n' 'YL=240 XL=10 YR=128 XR=128' ;;
		esac
		exit 0 ;;
	esac
	printf '%s\n' 'YL=128 XL=200 YR=40 XR=128'
	exit 0 ;;
show)
	printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
	printf '%s\n' 'x_min=2' 'x_max=223' 'y_min=25' 'y_max=239' 'x_zero=103' 'y_zero=139'
	exit 0 ;;
esac
exit 0
EOF
printf 'range\n' > "$work/bin/zlyme-gamepad-cal.mode"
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
state=$0.state
case "$1" in
--queue-status)
	cur=$(cat "$state" 2>/dev/null || printf 'idle\n')
	case "$cur" in
	pending) printf '%s\n' 'state=ok' 'owner=idle' 'running=0' 'total=2' 'done=0' 'failed=0' 'pending=2' 'skipped=0' 'identity=abc' ;;
	running) printf '%s\n' 'state=ok' 'owner=running' 'running=1' 'total=2' 'done=0' 'failed=0' 'pending=2' 'skipped=0' 'identity=abc' ;;
	complete) printf '%s\n' 'state=ok' 'owner=idle' 'running=0' 'total=2' 'done=2' 'failed=0' 'pending=0' 'skipped=0' 'identity=abc' ;;
	*) printf '%s\n' 'state=ok' 'owner=idle' 'running=0' 'total=2' 'done=1' 'failed=0' 'pending=0' 'skipped=1' 'identity=abc' ;;
	esac
	exit 0 ;;
--libraries) printf '%s\n' '/tmp/zlyme-lib	uuid-lib'; exit 0 ;;
--consoles) printf '%s\n' 'GB	/tmp/zlyme-lib/Roms/GB'; exit 0 ;;
--queue-prepare) printf 'pending\n' > "$state"; printf '%s\n' 'prepared=1' 'total=2' 'identity=abc'; exit 0 ;;
--queue-start) printf 'running\n' > "$state"; printf '%s\n' 'started=1'; exit 0 ;;
--queue-stop) printf 'complete\n' > "$state"; printf '%s\n' 'owner=idle' 'requested=1'; exit 0 ;;
--queue-items) printf '%s\n' '1	Game	pending'; exit 0 ;;
esac
exit 1
EOF
printf 'idle\n' > "$work/bin/zcrapegoat.state"
cat > "$work/bin/zlyme-moonlight-ui" << 'EOF'
#!/bin/sh
case "$1" in
--list-servers) printf 'Lab\t192.0.2.10\n' ;;
--discover) printf 'Found\t192.0.2.11\n' ;;
--pair) printf '1234\n' > /tmp/zlyme-moonlight-pin; printf 'pin=1234\n' ;;
--list-apps) printf 'Desktop\nSteam\n' ;;
--get-settings) printf 'width=1280\nheight=720\nfps=30\nbitrate=10000\n' ;;
*) exit 0 ;;
esac
EOF
cp "$work/zlyme-music" "$work/bin/zlyme-music"
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$work/bin/zlyme-overlays"
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$work/bin/zlyme-overlay"
mkdir -p "$work/ov-raw/GB/480p/Author"
printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Harbor.png","type":"blob"}]}' > "$work/ov-tree.json"
python3 - "$work/ov-raw/GB/480p/Author/Harbor.png" << 'PY'
import struct, zlib, sys
def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
w, h = 320, 240
pixels = bytearray()
for y in range(h):
    pixels.append(0)
    for x in range(w):
        pixels.extend((32 + x // 4, 48, 96 + y // 4))
open(sys.argv[1], 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(bytes(pixels), 9)) + chunk(b'IEND', b''))
PY
chmod 0755 "$work/bin/"*
printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"

stage=$work/stage
mkdir -p "$stage/accelerated" "$stage/contact-sheets"
missing=$work/missing.txt
evidence=$work/evidence.txt
: > "$missing"
: > "$evidence"

run_tour() {
	name=$1
	script=$2
	shift 2
	if PATH="$work/bin:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work/bin" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_RENDER_DRIVER=opengl \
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
		SDL_AUDIODRIVER=dummy \
		timeout --foreground 45 "$work/zlyme-ui" --shell "$@" >"$work/$name.out" 2>"$work/$name.err"
	then
		grep -F 'Using SDL renderer: opengl' "$work/$name.err" >/dev/null ||
			printf '%s\n' "$name: OpenGL renderer was not used" >> "$missing"
		printf '%s\n' "$name: $(grep -E 'zlyme-ui: screen ' "$work/$name.err" | tail -n 1)" >> "$evidence"
	else
		printf '%s\n' "$name: $(tail -n 3 "$work/$name.err" | tr '\n' ' ')" >> "$missing"
	fi
}

require_png() {
	[ -s "$1" ] || printf '%s\n' "missing $1" >> "$missing"
}

cat > "$work/settings.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key confirm
wait screen=appearance
shot $stage/accelerated/appearance.png
key back
key down
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=settings-page settings=Games
shot $stage/accelerated/games-settings.png
key back
key down
key confirm
wait screen=settings-page settings=RetroAchievements
shot $stage/accelerated/retroachievements.png
key back
key down
key confirm
wait screen=settings-page settings=Recovery
shot $stage/accelerated/recovery.png
quit
EOF
run_tour settings "$work/settings.txt"

cat > "$work/disc.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details discs=Disc1.img|Disc2.img options=rom
shot $stage/accelerated/disc-selection.png
key down
key down
key down
key down
key down
key down
key right
wait screen=details disc=Disc1.img
shot $stage/accelerated/disc-selected.png
quit
EOF
run_tour disc "$work/disc.txt"

cat > "$work/keyboard.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
pad aux
wait picker=keyboard
key confirm
key confirm
key confirm
key right
key confirm
key down
key down
key down
key down
shot $stage/accelerated/search-keyboard.png
key confirm
key back
wait screen=games
quit
EOF
run_tour keyboard "$work/keyboard.txt"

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
wait screen=controller-tool sticks=live
shot $stage/accelerated/calibration-range.png
key confirm
shell printf '%s\n' center > "$work/bin/zlyme-gamepad-cal.mode"
wait screen=controller-tool sticks=live
shot $stage/accelerated/calibration-center.png
shell printf '%s\n' malformed > "$work/bin/zlyme-gamepad-cal.mode"
wait sticks=malformed
shot $stage/accelerated/calibration-malformed.png
shell printf '%s\n' missing > "$work/bin/zlyme-gamepad-cal.mode"
wait sticks=missing
shot $stage/accelerated/calibration-unavailable.png
quit
EOF
run_tour calibration "$work/cal.txt"

cat > "$work/quick.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0
key right
wait screen=quick row=0
shot $stage/accelerated/quick-volume.png
quit
EOF
run_tour quick "$work/quick.txt"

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
wait screen=overlays overlays=catalogue
shot $stage/accelerated/overlays-catalogue.png
key confirm
wait overlays=list
shot $stage/accelerated/overlays-list.png
key confirm
wait overlays=preview
shot $stage/accelerated/overlays-preview.png
key confirm
wait overlays=destination
shot $stage/accelerated/overlays-destination.png
quit
EOF
run_tour overlays "$work/overlays.txt"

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
key down
key confirm
wait scrape=libraries
key confirm
wait scrape=consoles
key confirm
wait scrape=mode
shot $stage/accelerated/zcrapegoat-config.png
key confirm
wait scrape=skip
shot $stage/accelerated/zcrapegoat-review.png
key confirm
wait scrape=running
shot $stage/accelerated/zcrapegoat-running.png
quit
EOF
run_tour scrape "$work/scrape.txt"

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
key down
key down
key down
key down
key down
key confirm
wait moonlight=settings
shot $stage/accelerated/moonlight-settings.png
quit
EOF
run_tour moonlight "$work/moonlight.txt"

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
wait screen=music music=library musicplace=Music
shot $stage/accelerated/music-root.png
key confirm
wait screen=music music=folder musicfolder=Album musicplace=Music / Album
shot $stage/accelerated/music-folder-selected.png
key confirm
wait music=playing musicart=art-1.png musictimeok=1
shot $stage/accelerated/music-playing.png
key down
key confirm
wait music=playing musicart=art-2.png
shot $stage/accelerated/music-cover-b.png
key down
key confirm
wait music=playing musicart=absent
shot $stage/accelerated/music-coverless.png
key down
key confirm
wait music=paused
shot $stage/accelerated/music-paused.png
key back
wait screen=tools
key confirm
wait screen=music music=library
key down
key down
key down
key down
key down
key down
key confirm
wait music=library
shot $stage/accelerated/music-podcasts.png
quit
EOF
run_tour music "$work/music.txt"

require_png "$stage/accelerated/appearance.png"
require_png "$stage/accelerated/games-settings.png"
require_png "$stage/accelerated/retroachievements.png"
require_png "$stage/accelerated/recovery.png"
require_png "$stage/accelerated/disc-selection.png"
require_png "$stage/accelerated/disc-selected.png"
require_png "$stage/accelerated/search-keyboard.png"
require_png "$stage/accelerated/calibration-range.png"
require_png "$stage/accelerated/calibration-center.png"
require_png "$stage/accelerated/calibration-malformed.png"
require_png "$stage/accelerated/calibration-unavailable.png"
require_png "$stage/accelerated/quick-volume.png"
require_png "$stage/accelerated/overlays-catalogue.png"
require_png "$stage/accelerated/overlays-preview.png"
require_png "$stage/accelerated/overlays-destination.png"
require_png "$stage/accelerated/zcrapegoat-config.png"
require_png "$stage/accelerated/zcrapegoat-review.png"
require_png "$stage/accelerated/zcrapegoat-running.png"
require_png "$stage/accelerated/moonlight-settings.png"
require_png "$stage/accelerated/music-folder-selected.png"
require_png "$stage/accelerated/music-playing.png"
require_png "$stage/accelerated/music-cover-b.png"
require_png "$stage/accelerated/music-coverless.png"
require_png "$stage/accelerated/music-paused.png"
cmp -s "$stage/accelerated/music-root.png" "$stage/accelerated/music-folder-selected.png" &&
	printf '%s\n' "music folder capture is identical to the root capture" >> "$missing"
require_png "$stage/accelerated/music-podcasts.png"

python3 - "$stage" << 'PY'
import sys
from pathlib import Path
from PIL import Image
root = Path(sys.argv[1])
files = sorted((root / "accelerated").glob("*.png"))
if files:
    thumbs = [Image.open(path).convert("RGB").resize((160, 120)) for path in files]
    cols = 4
    rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 160, rows * 120), (16, 16, 16))
    for i, thumb in enumerate(thumbs):
        sheet.paste(thumb, ((i % cols) * 160, (i // cols) * 120))
    sheet.save(root / "contact-sheets" / "corrective.png")
print("contact sheet written")
PY

{
	echo "# Zlyme UI corrective review $short"
	echo
	echo "Source: \`$sha\`"
	echo "Logical resolution: 640×480"
	echo "Primary renderer: OpenGL accelerated host fixture"
	echo
	echo "This archive corrects mismatched frames from the earlier review archives. Those archives were not overwritten."
	echo
	echo "USB bound remains a transfer owned by another session. It is not a successfully owned native transfer."
	echo
	echo "Semantic evidence:"
	sed 's/^/- /' "$evidence"
	echo
	echo "Unreachable or failed states:"
	if [ -s "$missing" ]; then
		sed 's/^/- /' "$missing"
	else
		echo "- none recorded by the capture runner"
	fi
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
sha256sum "$archive"
ls -l "$archive"
if [ -s "$missing" ]; then
	echo "zlyme-ui review corrective: some requested frames were not captured" >&2
	cat "$missing" >&2
	exit 1
fi
