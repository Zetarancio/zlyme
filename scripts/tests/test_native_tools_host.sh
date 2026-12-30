#!/bin/sh
# Host renderer checks for native Moonlight and Music Player pages.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-tools-host: $*" >&2; exit 1; }

work=$(mktemp -d)
mkdir -p /tmp/zlyme-ui-visual
visual_dir=$(mktemp -d /tmp/zlyme-ui-visual/tools.XXXXXXXX)
echo "native-tools visual evidence: $visual_dir"
ui_pid=
helper_cleanup() {
	if [ -n "${ui_pid:-}" ]; then
		kill -TERM "$ui_pid" 2>/dev/null || true
		i=0
		while [ "$i" -lt 20 ] && kill -0 "$ui_pid" 2>/dev/null; do
			i=$((i + 1))
			sleep 0.05
		done
		kill -KILL "$ui_pid" 2>/dev/null || true
		wait "$ui_pid" 2>/dev/null || true
		ui_pid=
	fi
	# The UI owns the helper. Reap a leftover only after the UI has stopped.
	for pid in $(ps -eo pid=,args= | awk -v bin="$work/zlyme-music" '$2 == bin { print $1 }'); do
		kill -TERM "$pid" 2>/dev/null || true
	done
	i=0
	while [ "$i" -lt 20 ]; do
		left=$(ps -eo pid=,args= | awk -v bin="$work/zlyme-music" '$2 == bin { print $1 }')
		[ -z "$left" ] && break
		i=$((i + 1))
		sleep 0.05
	done
	for pid in $(ps -eo pid=,args= | awk -v bin="$work/zlyme-music" '$2 == bin { print $1 }'); do
		kill -KILL "$pid" 2>/dev/null || true
	done
	rm -f /tmp/zlyme-moonlight-cancel /tmp/zlyme-moonlight-pin
	rm -rf "$work"
}
trap helper_cleanup EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-sdl2-image-host.sh"
zlyme_sdl2_image_host_prepare "$ROOT" || fail "host SDL2_image is unavailable"
LD_LIBRARY_PATH="$ZLYME_SDL2_IMAGE_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export LD_LIBRARY_PATH
command -v ffmpeg >/dev/null 2>&1 || fail "ffmpeg is required for the artwork regression"

mkdir -p "$work/music/Album" "$work/ctl"
python3 - "$work/cover-a.png" "$work/cover-b.png" "$work/music/Album/03-plain.wav" << 'PY'
import struct, sys, zlib
from pathlib import Path

def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)

def png(path, rgb):
    raw = b''.join(b'\x00' + bytes(rgb) * 32 for _ in range(32))
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 32, 32, 8, 2, 0, 0, 0))
    data += chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    Path(path).write_bytes(data)

png(sys.argv[1], (250, 124, 8))
png(sys.argv[2], (32, 96, 200))
rate = 8000
samples = rate * 8
data = b"\x00\x00" * samples
hdr = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data", len(data))
open(sys.argv[3], "wb").write(hdr + data)
PY
ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=4 -i "$work/cover-a.png" \
	-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
	"$work/music/Album/01-cover-a.mp3" || fail "could not write the first covered track"
ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=550:d=4 -i "$work/cover-b.png" \
	-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
	"$work/music/Album/02-cover-b.mp3" || fail "could not write the second covered track"

sh "$ROOT/scripts/tests/test_zlyme_music_helper.sh"
# Rebuild helper into the tool root used by the shell.
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-music-host-src.sh"
src=$work/music-src
zlyme_music_host_src "$ROOT" "$src" || fail "music-player sources missing"
image_inc=$ZLYME_SDL2_IMAGE_INC
image_libs=$ZLYME_SDL2_IMAGE_LIBS
# shellcheck disable=SC2086
cc -O2 -std=gnu99 -Wno-unused-parameter \
	-I"$src" -I"$src/audio" -I"$src/include" \
	-I"$src/include/libogg/include" -I"$src/include/libopus/include" \
	-I"$src/include/opusfile/include" \
	-I"$ROOT/package/system/music-player/zlyme_shim" \
	-I"$image_inc" \
	-I"$ROOT/scripts/tests/sdl2_ttf_stub" \
	$(pkg-config --cflags sdl2 samplerate) \
	-o "$work/zlyme-music" \
	"$ROOT/package/system/music-player/zlyme_music.c" \
	"$ROOT/package/system/music-player/zlyme_music_stubs.c" \
	"$src/player.c" "$src/playlist.c" "$src/settings.c" \
	"$src/include/libogg/src/bitwise.c" "$src/include/libogg/src/framing.c" \
	"$src/include/opusfile/src/info.c" "$src/include/opusfile/src/internal.c" \
	"$src/include/opusfile/src/opusfile.c" "$src/include/opusfile/src/stream.c" \
	$(pkg-config --libs sdl2 samplerate opus) $image_libs -lfdk-aac -lm -lpthread

cat > "$work/zlyme-moonlight-ui" << 'EOF'
#!/bin/sh
case "$1" in
--list-servers) printf '%s\n' 'Desk	192.168.1.10' ;;
--discover) printf '%s\n' 'Living	192.168.1.11' ;;
--add-server) exit 0 ;;
--select-server) exit 0 ;;
--list-apps) printf '%s\n' 'Steam Big Picture' 'Desktop' ;;
--pair) printf '%s\n' 'pin=4829' 'result=ok' ;;
*) exit 1 ;;
esac
EOF
chmod +x "$work/zlyme-moonlight-ui" "$work/zlyme-music"
: > "$work/musicplayer.elf"
chmod +x "$work/musicplayer.elf"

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
shot $visual_dir/moonlight-servers.png
key confirm
wait screen=moonlight moonlight=apps
shot $visual_dir/moonlight-apps.png
key back
wait screen=moonlight moonlight=servers
key down
key confirm
wait screen=moonlight moonlight=discover
shot $visual_dir/moonlight-discover.png
key back
wait screen=moonlight moonlight=servers
key down
key down
key down
key confirm
wait screen=moonlight moonlight=pin
shot $visual_dir/moonlight-pin.png
key back
wait screen=moonlight moonlight=servers
key down
key down
key down
key down
key confirm
wait screen=moonlight moonlight=forget
markup $visual_dir/moonlight-forget.rml
shot $visual_dir/moonlight-forget.png
key back
wait screen=moonlight moonlight=servers
key back
wait screen=tools
quit
EOF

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
shot $visual_dir/music-library.png
key confirm
wait screen=music music=folder musicfolder=Album musicplace=Music / Album
shot $visual_dir/music-folder.png
key confirm
wait screen=music music=playing musicart=art-1.png musictimeok=1
shot $visual_dir/music-cover-a.png
key down
key confirm
wait screen=music music=playing musicart=art-2.png
shot $visual_dir/music-cover-b.png
key down
key confirm
wait screen=music music=playing musicart=absent
shot $visual_dir/music-coverless.png
key confirm
wait screen=music music=playing musicart=absent musictime=0:01 / 0:08
key down
key confirm
wait screen=music music=paused
markup $visual_dir/music-paused.rml
shot $visual_dir/music-paused.png
key back
wait screen=music music=paused
key back
wait screen=tools
quit
EOF

mkdir -p "$work/card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/card/Roms/Game Boy (GB)/game.gb"
printf '%s\n' "$work/card" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"
printf '%s\tuuid-a\n' "$work/card" > "$work/volumes"

cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
chmod +x "$work/zlyme-audio" "$work/zlyme-brightness"

run_ui() {
	script=$1
	PATH="$work:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work" \
		ZLYME_UI_MUSIC_ROOT="$work/music" \
		ZLYME_UI_MUSIC_CONTROL="$work/ctl" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_RENDER_DRIVER=software \
		ZLYME_UI_INPUT=key \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_LIBRARIES_FILE="$work/libraries" \
		ZLYME_BIOS_GENERATION="$work/generation" \
		ZLYME_LIBRARY_VOLUMES="$work/volumes" \
		SDL_AUDIODRIVER=dummy \
		timeout 45 "$work/zlyme-ui" --shell >"$work/out" 2>"$work/err" \
		|| {
			mkdir -p /tmp/zlyme-phase21-focused
			cp "$work/err" /tmp/zlyme-phase21-focused/native-tools-ui.err 2>/dev/null || true
			fail "ui exit $? ($(tail -n 20 "$work/err"))"
		}
}

run_ui "$work/moonlight.txt"
[ -s "$visual_dir/moonlight-servers.png" ] || fail "moonlight servers screenshot missing"
[ -s "$visual_dir/moonlight-apps.png" ] || fail "moonlight apps screenshot missing"
[ -s "$visual_dir/moonlight-discover.png" ] || fail "moonlight discover screenshot missing"
[ -s "$visual_dir/moonlight-pin.png" ] || fail "moonlight pin screenshot missing"
[ -s "$visual_dir/moonlight-forget.png" ] || fail "moonlight forget screenshot missing"
grep -F '192.168.1.10' "$visual_dir/moonlight-forget.rml" >/dev/null ||
	fail "forget confirmation did not identify the selected host"
grep -F 'Forget 192.168.1.10' "$visual_dir/moonlight-forget.rml" >/dev/null ||
	fail "forget confirmation help did not name the selected host"

run_ui "$work/music.txt"
[ -s "$visual_dir/music-library.png" ] || fail "music library screenshot missing"
[ -s "$visual_dir/music-folder.png" ] || fail "music folder screenshot missing"
[ -s "$visual_dir/music-cover-a.png" ] || fail "first cover screenshot missing"
[ -s "$visual_dir/music-cover-b.png" ] || fail "second cover screenshot missing"
[ -s "$visual_dir/music-coverless.png" ] || fail "coverless screenshot missing"
[ -s "$visual_dir/music-paused.png" ] || fail "music paused screenshot missing"
[ -s "$visual_dir/music-paused.rml" ] || fail "music paused markup missing"
grep -F 'class="row selected">Play or pause' "$visual_dir/music-paused.rml" >/dev/null ||
	fail "paused Music page did not keep the selected action in the visible window"
cmp -s "$visual_dir/music-library.png" "$visual_dir/music-folder.png" &&
	fail "entering the Album folder did not change the rendered page"
if ! python3 - "$visual_dir/music-cover-a.png" "$visual_dir/music-cover-b.png" "$visual_dir/music-coverless.png" << 'PY'
import sys
from pathlib import Path

def pixels(path):
    data = Path(path).read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise SystemExit('not a png')
    try:
        from PIL import Image
    except ImportError:
        raise SystemExit('Pillow is required to inspect rendered covers')
    im = Image.open(path).convert('RGB')
    if im.size != (640, 480):
        raise SystemExit('unexpected frame size')
    return im

def pane_mean(im):
    raw = im.crop((430, 220, 474, 260)).tobytes()
    n = len(raw) // 3
    r = sum(raw[i] for i in range(0, len(raw), 3)) / n
    g = sum(raw[i] for i in range(1, len(raw), 3)) / n
    b = sum(raw[i] for i in range(2, len(raw), 3)) / n
    return r, g, b

cover_a = pixels(sys.argv[1])
cover_b = pixels(sys.argv[2])
coverless = pixels(sys.argv[3])
ar, ag, ab = pane_mean(cover_a)
br, bg, bb = pane_mean(cover_b)
cr, cg, cb = pane_mean(coverless)
if not (ar > 160 and ag > 60 and ab < 80):
    raise SystemExit(f'first cover was not the orange fixture ({ar:.1f},{ag:.1f},{ab:.1f})')
if not (bb > 120 and br < 90 and bg < 140):
    raise SystemExit(f'second cover was not the blue fixture ({br:.1f},{bg:.1f},{bb:.1f})')
if abs(ar - br) < 40 or abs(ab - bb) < 40:
    raise SystemExit('the two covers rendered as the same pane')
if cr > 80 or cg > 80 or cb > 80:
    raise SystemExit(f'coverless playback kept a previous cover ({cr:.1f},{cg:.1f},{cb:.1f})')

# The selected Music row stays in the 320 px list. A wide row would paint
# the selected orange across the blue cover pane.
selected_y = None
for y in range(480):
    r, g, bch = cover_b.getpixel((90, y))
    if r > 220 and 90 < g < 160 and bch < 40:
        selected_y = y
        break
if selected_y is None:
    raise SystemExit('second cover frame had no selected Music row')
sr, sg, sb = cover_b.getpixel((500, selected_y))
if sr > 220 and 90 < sg < 160 and sb < 40:
    raise SystemExit('selected Music row covered the artwork pane')
if not (sb > 120 and sr < 90 and sg < 140):
    raise SystemExit(f'artwork pane beside the selected row was not the blue cover ({sr},{sg},{sb})')
PY
then
	mkdir -p /tmp/zlyme-phase21-focused/frames
	cp "$visual_dir"/music-*.png /tmp/zlyme-phase21-focused/frames/ 2>/dev/null || true
	fail "rendered covers did not change with the track"
fi

# The screen goes dark over playing music, but sleep waits for the track to end.
# The dark shell must not spin while it waits.
cat > "$work/idle-music.txt" << EOF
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
key confirm
wait screen=music music=folder
key down
key down
key confirm
wait screen=music music=playing
shell (sleep 5; [ ! -e "$work/idle-request" ] || : > "$work/slept-early") >/dev/null 2>&1 &
wait idle-suspend=1
quit
EOF
rm -f "$work/idle-request" "$work/slept-early"
ZLYME_UI_IDLE_SECONDS=1 ZLYME_UI_IDLE_SUSPEND="$work/idle-request" run_ui "$work/idle-music.txt"
[ ! -e "$work/slept-early" ] || fail "idle sleep was requested while music played"

# A helper that dies while playing leaves "playing" behind. That is not work.
sed '/^shell /d; /^wait idle-suspend/d; /^quit/d' "$work/idle-music.txt" > "$work/idle-dead.txt"
cat >> "$work/idle-dead.txt" << EOF
shell pkill -KILL -f "^$work/zlyme-music --serve"
wait music=folder
wait idle-suspend=1
quit
EOF
rm -f "$work/idle-request"
ZLYME_UI_IDLE_SECONDS=1 ZLYME_UI_IDLE_SUSPEND="$work/idle-request" run_ui "$work/idle-dead.txt"

# A scrape queue runs without its page. Its lock holds sleep back.
cat > "$work/idle-scrape.txt" << EOF
wait screen=library ready=1
shell (sleep 5; [ ! -e "$work/idle-request" ] || : > "$work/slept-early") >/dev/null 2>&1 &
wait idle-suspend=1
quit
EOF
rm -f "$work/idle-request" "$work/slept-early"
: > "$work/daemon.lock"
flock "$work/daemon.lock" sleep 7 &
ZLYME_UI_SCRAPE_LOCK="$work/daemon.lock" ZLYME_UI_IDLE_SECONDS=1 ZLYME_UI_IDLE_SUSPEND="$work/idle-request" \
	run_ui "$work/idle-scrape.txt"
[ ! -e "$work/slept-early" ] || fail "idle sleep was requested while a scrape queue ran"

echo "native-tools-host ok"
echo "frames $visual_dir"
if [ -n "${ZLYME_KEEP_FRAMES:-}" ]; then
	mkdir -p "$ZLYME_KEEP_FRAMES"
	cp "$visual_dir"/moonlight-*.png "$visual_dir"/music-*.png "$ZLYME_KEEP_FRAMES/"
fi
