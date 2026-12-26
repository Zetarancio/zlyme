#!/bin/sh
# Compile and exercise the Music Player helper against a generated WAV.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-music: $*" >&2; exit 1; }

src=""
for cand in \
	"$ROOT/output-coexist/build/music-player-1.17.0/src" \
	"$ROOT/output/build/music-player-1.17.0/src"
do
	[ -f "$cand/player.c" ] && src=$cand && break
done
[ -n "$src" ] || fail "music-player sources are not in a local build tree"

work=$(mktemp -d)
trap 'rm -rf "$work"; [ -n "${helper_pid:-}" ] && kill "$helper_pid" 2>/dev/null || true' EXIT

# Minimal PCM WAV, 8 kHz mono, 0.25 s of silence.
python3 - "$work/tone.wav" << 'PY'
import struct, sys
path = sys.argv[1]
rate = 8000
samples = rate // 4
data = b"\x00\x00" * samples
hdr = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data", len(data))
open(path, "wb").write(hdr + data)
PY

cc=${CC:-cc}
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-sdl2-image-host.sh"
zlyme_sdl2_image_host_prepare "$ROOT" || fail "host SDL2_image is unavailable"
image_inc=$ZLYME_SDL2_IMAGE_INC
image_libs=$ZLYME_SDL2_IMAGE_LIBS
image_libdir=$ZLYME_SDL2_IMAGE_LIBDIR
# shellcheck disable=SC2046,SC2086
"$cc" -O2 -std=gnu99 -Wall -Wno-unused-parameter \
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
	$(pkg-config --libs sdl2 samplerate opus) $image_libs -lfdk-aac -lm -lpthread \
	|| fail "helper compile failed"

mkdir -p "$work/ctl" "$work/lib/Album"
cp "$work/tone.wav" "$work/lib/Album/TONE.WAV"
SDL_AUDIODRIVER=dummy LD_LIBRARY_PATH="$image_libdir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
	"$work/zlyme-music" --serve "$work/ctl" "$work/lib" &
helper_pid=$!
i=0
while [ "$i" -lt 40 ] && [ ! -s "$work/ctl/status" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -s "$work/ctl/status" ] || fail "helper did not publish status"
grep -qx 'end' "$work/ctl/status" || fail "status was published without an end marker"
grep -q 'TONE.WAV' "$work/ctl/list" || fail "recursive scan missed a nested uppercase track"
grep -q '^art=absent$' "$work/ctl/status" || fail "a WAV without artwork was not reported absent ($(cat "$work/ctl/status"))"
printf 'play %s\n' "$work/lib/Album/TONE.WAV" > "$work/ctl/cmd"
i=0
while [ "$i" -lt 40 ]; do
	grep -q '^state=playing$' "$work/ctl/status" && break
	i=$((i + 1))
	sleep 0.05
done
grep -q '^state=playing$' "$work/ctl/status" || fail "play did not start ($(cat "$work/ctl/status"))"
printf 'pause\n' > "$work/ctl/cmd"
i=0
while [ "$i" -lt 40 ]; do
	grep -q '^state=paused$' "$work/ctl/status" && break
	i=$((i + 1))
	sleep 0.05
done
grep -q '^state=paused$' "$work/ctl/status" || fail "pause did not take effect"
printf 'stop\n' > "$work/ctl/cmd"
i=0
while [ "$i" -lt 40 ]; do
	grep -q '^state=stopped$' "$work/ctl/status" && break
	i=$((i + 1))
	sleep 0.05
done
grep -q '^state=stopped$' "$work/ctl/status" || fail "stop did not take effect"
if [ -n "$image_libs" ] && command -v ffmpeg >/dev/null 2>&1; then
	python3 - "$work/cover.png" << 'PY'
from pathlib import Path
import struct, sys, zlib
# 16x16 RGB PNG, generated without a third-party encoder.
def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
raw = b''.join(b'\x00' + bytes([250, 124, 8]) * 16 for _ in range(16))
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 16, 16, 8, 2, 0, 0, 0))
png += chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
Path(sys.argv[1]).write_bytes(png)
PY
	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=2 -i "$work/cover.png" \
		-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
		"$work/lib/Album/art.mp3" || fail "could not write a synthetic MP3 with artwork"
	printf 'play %s\n' "$work/lib/Album/art.mp3" > "$work/ctl/cmd"
	i=0
	while [ "$i" -lt 80 ]; do
		grep -q '^art=present$' "$work/ctl/status" && break
		i=$((i + 1))
		sleep 0.05
	done
	grep -q '^art=present$' "$work/ctl/status" || fail "embedded MP3 artwork was not published ($(cat "$work/ctl/status"))"
	[ -s "$work/ctl/art.bmp" ] || fail "artwork bitmap was not written"
	printf 'stop\n' > "$work/ctl/cmd"
	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=2 -i "$work/cover.png" \
		-map 0:a -map 1:v -c:a aac -c:v png -disposition:v attached_pic \
		"$work/art-raw.m4a" || fail "could not write a synthetic M4A with artwork"
	# minimp4 drops the last 16 cover bytes. Pad the covr atom so the
	# extracted image stays complete. This is a fixture limit.
	python3 - "$work/art-raw.m4a" "$work/lib/Album/art.m4a" << 'PY'
import struct, sys
from pathlib import Path
data = bytearray(Path(sys.argv[1]).read_bytes())
covr = data.find(b"covr")
if covr < 4:
    raise SystemExit("covr missing")
target = covr - 4

def boxes(buf, start, end):
    off = start
    while off + 8 <= end:
        sz = struct.unpack(">I", buf[off:off+4])[0]
        name = bytes(buf[off+4:off+8])
        if sz < 8 or off + sz > end:
            break
        yield off, sz, name
        off += sz

def grow(buf, start, end, dest):
    for off, sz, name in list(boxes(buf, start, end)):
        header = 12 if name == b"meta" else 8
        if off == dest:
            buf[off:off+4] = struct.pack(">I", sz + 16)
            return True
        if off < dest < off + sz:
            buf[off:off+4] = struct.pack(">I", sz + 16)
            return grow(buf, off + header, off + sz, dest)
    return False

if not grow(data, 0, len(data), target):
    raise SystemExit("covr parent missing")
data_atom = data.find(b"data", covr) - 4
dsz = struct.unpack(">I", data[data_atom:data_atom+4])[0]
data[data_atom:data_atom+4] = struct.pack(">I", dsz + 16)
old_end = target + (struct.unpack(">I", data[target:target+4])[0] - 16)
data[old_end:old_end] = b"\x00" * 16
Path(sys.argv[2]).write_bytes(data)
PY
	printf 'play %s\n' "$work/lib/Album/art.m4a" > "$work/ctl/cmd"
	i=0
	while [ "$i" -lt 80 ]; do
		grep -q '^art=present$' "$work/ctl/status" && grep -q 'art.m4a' "$work/ctl/status" && break
		i=$((i + 1))
		sleep 0.05
	done
	grep -q '^art=present$' "$work/ctl/status" || fail "embedded M4A artwork was not published ($(cat "$work/ctl/status"))"
	printf 'stop\n' > "$work/ctl/cmd"
	printf 'not-an-image\n' > "$work/lib/Album/bad.mp3"
	printf 'play %s\n' "$work/lib/Album/bad.mp3" > "$work/ctl/cmd"
	i=0
	while [ "$i" -lt 40 ]; do
		grep -q 'bad.mp3' "$work/ctl/status" && break
		i=$((i + 1))
		sleep 0.05
	done
	grep -q '^art=absent$' "$work/ctl/status" || fail "malformed artwork was not rejected ($(cat "$work/ctl/status"))"
	printf 'stop\n' > "$work/ctl/cmd"
fi
printf 'quit\n' > "$work/ctl/cmd"
wait "$helper_pid" || fail "quit did not stop the helper"
helper_pid=
# SIGTERM must stop a fresh serve process.
SDL_AUDIODRIVER=dummy LD_LIBRARY_PATH="$image_libdir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
	"$work/zlyme-music" --serve "$work/ctl" "$work/lib" &
helper_pid=$!
i=0
while [ "$i" -lt 40 ] && [ ! -s "$work/ctl/status" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -s "$work/ctl/status" ] || fail "helper did not restart for SIGTERM"
kill -TERM "$helper_pid"
i=0
while [ "$i" -lt 40 ] && kill -0 "$helper_pid" 2>/dev/null; do
	i=$((i + 1))
	sleep 0.05
done
if kill -0 "$helper_pid" 2>/dev/null; then
	fail "SIGTERM left the helper running"
fi
wait "$helper_pid" || true
helper_pid=
echo "zlyme-music ok"
