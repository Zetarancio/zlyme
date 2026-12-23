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
# shellcheck disable=SC2046
"$cc" -O2 -std=gnu99 -Wall -Wno-unused-parameter \
	-I"$src" -I"$src/audio" -I"$src/include" \
	-I"$src/include/libogg/include" -I"$src/include/libopus/include" \
	-I"$src/include/opusfile/include" \
	-I"$ROOT/package/system/music-player/zlyme_shim" \
	-I"$ROOT/scripts/tests/sdl2_image_stub" \
	-I"$ROOT/scripts/tests/sdl2_ttf_stub" \
	$(pkg-config --cflags sdl2 samplerate) \
	-o "$work/zlyme-music" \
	"$ROOT/package/system/music-player/zlyme_music.c" \
	"$ROOT/package/system/music-player/zlyme_music_stubs.c" \
	"$src/player.c" "$src/playlist.c" "$src/settings.c" \
	"$src/include/libogg/src/bitwise.c" "$src/include/libogg/src/framing.c" \
	"$src/include/opusfile/src/info.c" "$src/include/opusfile/src/internal.c" \
	"$src/include/opusfile/src/opusfile.c" "$src/include/opusfile/src/stream.c" \
	$(pkg-config --libs sdl2 samplerate opus) -lfdk-aac -lm -lpthread \
	|| fail "helper compile failed"

mkdir -p "$work/ctl" "$work/lib/Album"
cp "$work/tone.wav" "$work/lib/Album/TONE.WAV"
SDL_AUDIODRIVER=dummy "$work/zlyme-music" --serve "$work/ctl" "$work/lib" &
helper_pid=$!
i=0
while [ "$i" -lt 40 ] && [ ! -s "$work/ctl/status" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -s "$work/ctl/status" ] || fail "helper did not publish status"
grep -qx 'end' "$work/ctl/status" || fail "status was published without an end marker"
grep -q 'TONE.WAV' "$work/ctl/list" || fail "recursive scan missed a nested uppercase track"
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
printf 'quit\n' > "$work/ctl/cmd"
wait "$helper_pid" || true
helper_pid=
echo "zlyme-music ok"
