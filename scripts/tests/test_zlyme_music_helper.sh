#!/bin/sh
# Compile and exercise the Music Player helper against generated media.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-music: $*" >&2; exit 1; }
skip() { echo "zlyme-music: skip: $*" >&2; }

work=$(mktemp -d)
helper_pid=
cleanup() {
	if [ -n "${helper_pid:-}" ]; then
		kill -TERM "$helper_pid" 2>/dev/null || true
		i=0
		while [ "$i" -lt 20 ] && kill -0 "$helper_pid" 2>/dev/null; do
			i=$((i + 1))
			sleep 0.05
		done
		if kill -0 "$helper_pid" 2>/dev/null; then
			kill -KILL "$helper_pid" 2>/dev/null || true
		fi
		wait "$helper_pid" 2>/dev/null || true
		helper_pid=
	fi
	rm -rf "$work"
}
trap cleanup EXIT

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
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-music-host-src.sh"
src=$work/music-src
zlyme_music_host_src "$ROOT" "$src" || fail "music-player sources are not in a local build tree"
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

start_helper() {
	dir=$1
	root=$2
	session=$3
	rm -rf "$dir"
	mkdir -p "$dir"
	SDL_AUDIODRIVER=dummy LD_LIBRARY_PATH="$image_libdir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
		"$work/zlyme-music" --serve "$dir" "$root" "$session" &
	helper_pid=$!
	i=0
	while [ "$i" -lt 40 ]; do
		if [ -s "$dir/status" ] && grep -qx "session=$session" "$dir/status" && grep -qx 'end' "$dir/status"; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	fail "helper did not publish a fresh status for session $session"
}

wait_status() {
	dir=$1
	expr=$2
	i=0
	while [ "$i" -lt 80 ]; do
		if grep -q "$expr" "$dir/status" 2>/dev/null; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.05
	done
	return 1
}

wait_ack() {
	dir=$1
	seq=$2
	i=0
	while [ "$i" -lt 80 ]; do
		if [ -s "$dir/ack" ] && grep -qx "seq=$seq" "$dir/ack" && grep -qx 'end' "$dir/ack"; then
			return 0
		fi
		i=$((i + 1))
		sleep 0.01
	done
	return 1
}

mkdir -p "$work/lib/Album"
cp "$work/tone.wav" "$work/lib/Album/TONE.WAV"
start_helper "$work/ctl" "$work/lib" "s1"
grep -q 'TONE.WAV' "$work/ctl/list" || fail "recursive scan missed a nested uppercase track"
grep -q '^art=absent$' "$work/ctl/status" || fail "a WAV without artwork was not reported absent ($(cat "$work/ctl/status"))"
printf 'play %s\n' "$work/lib/Album/TONE.WAV" > "$work/ctl/cmd"
wait_status "$work/ctl" '^state=playing$' || fail "play did not start ($(cat "$work/ctl/status"))"
printf 'pause\n' > "$work/ctl/cmd"
wait_status "$work/ctl" '^state=paused$' || fail "pause did not take effect"
printf 'stop\n' > "$work/ctl/cmd"
wait_status "$work/ctl" '^state=stopped$' || fail "stop did not take effect"

if [ -n "$image_libs" ] && command -v ffmpeg >/dev/null 2>&1; then
	python3 - "$work/cover-a.png" "$work/cover-b.png" << 'PY'
from pathlib import Path
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
def png(path, rgb):
    raw = b''.join(b'\x00' + bytes(rgb) * 16 for _ in range(16))
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 16, 16, 8, 2, 0, 0, 0))
    data += chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    Path(path).write_bytes(data)
png(sys.argv[1], (250, 124, 8))
png(sys.argv[2], (32, 96, 200))
PY
	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=2 -i "$work/cover-a.png" \
		-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
		"$work/lib/Album/art-a.mp3" || fail "could not write a synthetic MP3 with artwork"
	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=550:d=2 -i "$work/cover-b.png" \
		-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
		"$work/lib/Album/art-b.mp3" || fail "could not write a second synthetic MP3 with artwork"
	printf 'play %s\n' "$work/lib/Album/art-a.mp3" > "$work/ctl/cmd"
	wait_status "$work/ctl" '^art=present$' || fail "embedded MP3 artwork was not published ($(cat "$work/ctl/status"))"
	artgen=$(awk -F= '/^artgen=/{print $2}' "$work/ctl/status")
	[ -n "$artgen" ] || fail "artwork generation was not published"
	[ -s "$work/ctl/art-$artgen.png" ] || fail "artwork PNG was not written"
	python3 - "$work/ctl/art-$artgen.png" << 'PY' || fail "published MP3 artwork was not a complete PNG"
import sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
if data[:8] != b'\x89PNG\r\n\x1a\n' or b'IEND' not in data:
    raise SystemExit(1)
PY
	before=$(stat -c '%i %Y %s' "$work/ctl/art-$artgen.png")
	sleep 0.35
	after=$(stat -c '%i %Y %s' "$work/ctl/art-$artgen.png")
	[ "$before" = "$after" ] || fail "unchanged playback rewrote artwork ($before -> $after)"
	arts=$(find "$work/ctl" -maxdepth 1 -name 'art-*.png' | wc -l)
	[ "$arts" -eq 1 ] || fail "artwork files accumulated ($arts)"
	printf 'seq=7 play %s\n' "$work/lib/Album/art-b.mp3" > "$work/ctl/cmd"
	wait_ack "$work/ctl" 7 || fail "second artwork play was not acknowledged"
	grep -q 'art-b.mp3' "$work/ctl/status" || fail "status after the play acknowledgement still named the previous track ($(cat "$work/ctl/status"))"
	grep -q '^art=present$' "$work/ctl/status" || fail "status after the play acknowledgement had not published the new cover ($(cat "$work/ctl/status"))"
	artgen2=$(awk -F= '/^artgen=/{print $2}' "$work/ctl/status")
	[ "$artgen2" != "$artgen" ] || fail "artwork generation after the acknowledgement still named the previous cover"
	[ "$artgen2" != "$artgen" ] || fail "artwork generation did not change with the track"
	[ -s "$work/ctl/art-$artgen2.png" ] || fail "second artwork PNG was not written"
	[ ! -e "$work/ctl/art-$artgen.png" ] || fail "previous artwork file was kept"
	printf 'play %s\n' "$work/lib/Album/TONE.WAV" > "$work/ctl/cmd"
	wait_status "$work/ctl" 'TONE.WAV' || fail "coverless track did not load"
	wait_status "$work/ctl" '^art=absent$' || fail "coverless playback kept the previous artwork ($(cat "$work/ctl/status"))"
	arts=$(find "$work/ctl" -maxdepth 1 -name 'art-*.png' | wc -l)
	[ "$arts" -eq 0 ] || fail "coverless playback left artwork files ($arts)"

	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=2 -i "$work/cover-a.png" \
		-map 0:a -map 1:v -c:a aac -c:v png -disposition:v attached_pic \
		"$work/lib/Album/art.m4a" || fail "could not write a synthetic M4A with artwork"
	printf 'play %s\n' "$work/lib/Album/art.m4a" > "$work/ctl/cmd"
	wait_status "$work/ctl" 'art.m4a' || fail "unmodified M4A did not load ($(cat "$work/ctl/status"))"
	wait_status "$work/ctl" '^art=present$' || fail "ordinary M4A artwork was not published ($(cat "$work/ctl/status"))"
	artgen=$(awk -F= '/^artgen=/{print $2}' "$work/ctl/status")
	ffmpeg -nostdin -hide_banner -loglevel error -i "$work/cover-a.png" -f rawvideo -pix_fmt rgb24 "$work/cover-a.rgb" \
		|| fail "could not decode the source M4A cover"
	ffmpeg -nostdin -hide_banner -loglevel error -i "$work/ctl/art-$artgen.png" -f rawvideo -pix_fmt rgb24 "$work/cover-m4a.rgb" \
		|| fail "ordinary M4A cover was truncated or undecodable"
	cmp -s "$work/cover-a.rgb" "$work/cover-m4a.rgb" || fail "ordinary M4A cover pixels did not match the embedded image"

	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=660:d=2 -c:a libmp3lame \
		"$work/plain.mp3" || fail "could not write a playable MP3"
	python3 - "$work/plain.mp3" "$work/lib/Album/bad-cover.mp3" << 'PY'
import sys
from pathlib import Path
audio = Path(sys.argv[1]).read_bytes()
# Playable MPEG frames plus a malformed APIC payload.
apic = b"APIC" + (20).to_bytes(4, "big") + b"\x00\x00" + b"\x00image/png\x00\x03\x00not-an-image"
tag = b"ID3\x03\x00\x00" + bytes([0, 0, 0, len(apic)]) + apic
Path(sys.argv[2]).write_bytes(tag + audio)
PY
	printf 'play %s\n' "$work/lib/Album/bad-cover.mp3" > "$work/ctl/cmd"
	wait_status "$work/ctl" 'bad-cover.mp3' || fail "playable track with malformed artwork did not load ($(cat "$work/ctl/status"))"
	wait_status "$work/ctl" '^state=playing$' || fail "malformed artwork stopped playback"
	grep -q '^art=absent$' "$work/ctl/status" || fail "malformed artwork was not rejected ($(cat "$work/ctl/status"))"
	printf 'stop\n' > "$work/ctl/cmd"
else
	skip "ffmpeg or SDL2_image artwork fixtures were not run"
	artwork_skipped=1
fi

printf 'quit\n' > "$work/ctl/cmd"
wait "$helper_pid" || fail "quit did not stop the helper"
helper_pid=

# SIGTERM must stop a fresh serve process. Stale status is not readiness.
start_helper "$work/ctl" "$work/lib" "s2"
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

if [ "${artwork_skipped:-}" = 1 ]; then
	echo "zlyme-music ok; artwork fixtures skipped"
else
	echo "zlyme-music ok"
fi
