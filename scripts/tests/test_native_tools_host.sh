#!/bin/sh
# Host renderer checks for native Moonlight and Music Player pages.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-tools-host: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'pkill -f "$work/zlyme-music" 2>/dev/null || true; rm -f /tmp/zlyme-moonlight-cancel /tmp/zlyme-moonlight-pin; rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-sdl2-image-host.sh"
zlyme_sdl2_image_host_prepare "$ROOT" || fail "host SDL2_image is unavailable"
LD_LIBRARY_PATH="$ZLYME_SDL2_IMAGE_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export LD_LIBRARY_PATH

mkdir -p "$work/music/Album" "$work/ctl"
python3 - "$work/music/Album/tone.wav" << 'PY'
import struct, sys
path = sys.argv[1]
rate = 8000
samples = rate * 8
data = b"\x00\x00" * samples
hdr = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data", len(data))
open(path, "wb").write(hdr + data)
PY
sh "$ROOT/scripts/tests/test_zlyme_music_helper.sh" >/dev/null
# Rebuild helper into the tool root used by the shell.
src=""
for cand in "$ROOT/output-coexist/build/music-player-1.17.0/src" "$ROOT/output/build/music-player-1.17.0/src"; do
	[ -f "$cand/player.c" ] && src=$cand && break
done
[ -n "$src" ] || fail "music-player sources missing"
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
shot $work/moonlight-servers.png
key confirm
wait screen=moonlight moonlight=apps
shot $work/moonlight-apps.png
key back
wait screen=moonlight moonlight=servers
key down
key confirm
wait screen=moonlight moonlight=discover
shot $work/moonlight-discover.png
key back
wait screen=moonlight moonlight=servers
key down
key down
key down
key confirm
wait screen=moonlight moonlight=pin
shot $work/moonlight-pin.png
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
wait screen=music music=library
shot $work/music-library.png
key confirm
wait screen=music music=folder
shot $work/music-folder.png
key confirm
wait screen=music music=playing
shot $work/music-playing.png
key down
key confirm
wait screen=music music=paused
shot $work/music-paused.png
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
		|| fail "ui exit $? ($(tail -n 20 "$work/err"))"
}

run_ui "$work/moonlight.txt"
[ -s "$work/moonlight-servers.png" ] || fail "moonlight servers screenshot missing"
[ -s "$work/moonlight-apps.png" ] || fail "moonlight apps screenshot missing"
[ -s "$work/moonlight-discover.png" ] || fail "moonlight discover screenshot missing"
[ -s "$work/moonlight-pin.png" ] || fail "moonlight pin screenshot missing"

run_ui "$work/music.txt"
[ -s "$work/music-library.png" ] || fail "music library screenshot missing"
[ -s "$work/music-folder.png" ] || fail "music folder screenshot missing"
[ -s "$work/music-playing.png" ] || fail "music playing screenshot missing"
[ -s "$work/music-paused.png" ] || fail "music paused screenshot missing"

echo "native-tools-host ok"
echo "frames $work"
if [ -n "${ZLYME_KEEP_FRAMES:-}" ]; then
	mkdir -p "$ZLYME_KEEP_FRAMES"
	cp "$work"/moonlight-*.png "$work"/music-*.png "$ZLYME_KEEP_FRAMES/"
fi
