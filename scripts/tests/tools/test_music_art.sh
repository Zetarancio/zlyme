#!/bin/sh
# Embedded cover art of the Music Player: MP3 and M4A covers decode whole, a
# track without one has none, and a damaged one does not stop the track.
# It needs the extracted player source, so Validation does not run it.
# CI: no. It needs the Music Player source that Buildroot unpacks.
# shellcheck disable=SC1007,SC2046,SC2086
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
command -v ffmpeg >/dev/null 2>&1 || missing "ffmpeg"
. "$ROOT/scripts/dev/zlyme-sdl2-image-host.sh"
zlyme_sdl2_image_host_prepare "$ROOT" || missing "host SDL2_image is unavailable"
. "$ROOT/scripts/dev/zlyme-music-host-src.sh"
src=$work/src
zlyme_music_host_src "$ROOT" "$src" || missing "the extracted player source is not available"

cat > "$work/main.c" << 'EOF'
#include "player.h"
#include <SDL2/SDL_image.h>
/* Prints the size of the cover, or "absent". 1: the track did not load. */
int main(int argc, char **argv)
{
	SDL_Surface *art;
	if (argc != 3 || Player_init() != 0 || Player_load(argv[1]) != 0)
		return 1;
	art = Player_getAlbumArt();
	if (art && IMG_SavePNG(art, argv[2]) != 0)
		return 2;
	if (art)
		printf("%dx%d\n", art->w, art->h);
	else
		puts("absent");
	return 0;
}
EOF
cat > "$work/stubs.c" << 'EOF'
#include "album_art.h"
#include "radio.h"
#include "settings.h"

#include <SDL2/SDL.h>
#include <stdbool.h>
#include <stdio.h>

void album_art_init(void) {}
void album_art_cleanup(void) {}
void album_art_fetch(const char *artist, const char *title)
{
	(void)artist;
	(void)title;
}
struct SDL_Surface *album_art_get(void) { return NULL; }
bool album_art_is_fetching(void) { return false; }
void album_art_clear(void) {}

bool Radio_isActive(void) { return false; }
RadioState Radio_getState(void) { return RADIO_STATE_STOPPED; }
int Radio_getAudioSamples(int16_t *buffer, int max_samples)
{
	(void)buffer;
	(void)max_samples;
	return 0;
}

void LOG_note(int level, const char *fmt, ...)
{
	(void)level;
	(void)fmt;
}

void PLAT_audioDeviceWatchRegister(void (*cb)(void)) { (void)cb; }
void PLAT_audioDeviceWatchUnregister(void) {}

static int sink = 0;
void InitSettings(void) {}
void QuitSettings(void) {}
int GetVolume(void) { return 20; }
void SetVolume(int volume) { (void)volume; }
void SetRawVolume(int volume) { (void)volume; }
int GetAudioSink(void) { return sink; }
EOF
cc -O2 -std=gnu99 -w \
	-I"$src" -I"$src/audio" -I"$src/include" \
	-I"$src/include/libogg/include" -I"$src/include/libopus/include" -I"$src/include/opusfile/include" \
	-I"$ROOT/package/system/music-player/zlyme_shim" -I"$ZLYME_SDL2_IMAGE_INC" \
	-I"$ROOT/scripts/tests/tools/sdl2_ttf_stub" $(pkg-config --cflags sdl2 samplerate) \
	-o "$work/art" "$work/main.c" "$work/stubs.c" "$src/player.c" "$src/playlist.c" "$src/settings.c" \
	"$src"/include/libogg/src/bitwise.c "$src"/include/libogg/src/framing.c "$src"/include/opusfile/src/*.c \
	$(pkg-config --libs sdl2 samplerate opus) $ZLYME_SDL2_IMAGE_LIBS -lfdk-aac -lm -lpthread \
	|| fail "the player did not compile"
art() {
	SDL_AUDIODRIVER=dummy LD_LIBRARY_PATH="$ZLYME_SDL2_IMAGE_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
		"$work/art" "$1" "$work/out.png" 2>/dev/null
}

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

python3 - "$work/cover-a.png" << 'PY'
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
PY

encode() {
	ffmpeg -nostdin -hide_banner -loglevel error "$@" || fail "a fixture could not be written"
}
encode -i "$work/cover-a.png" -f rawvideo -pix_fmt rgb24 "$work/cover.rgb"
encode -f lavfi -i sine=f=440:d=2 -i "$work/cover-a.png" -map 0:a -map 1:v -c:a libmp3lame -c:v png \
	-id3v2_version 3 -disposition:v attached_pic "$work/cover.mp3"
encode -f lavfi -i sine=f=440:d=2 -i "$work/cover-a.png" -map 0:a -map 1:v -c:a aac -c:v png \
	-disposition:v attached_pic "$work/cover.m4a"
encode -f lavfi -i color=c=red:s=1200x1200 -frames:v 1 "$work/large.png"
encode -f lavfi -i sine=f=440:d=2 -i "$work/large.png" -map 0:a -map 1:v -c:a libmp3lame -c:v png \
	-id3v2_version 3 -disposition:v attached_pic "$work/large.mp3"
encode -f lavfi -i sine=f=660:d=2 -c:a libmp3lame "$work/plain.mp3"
python3 - "$work/plain.mp3" "$work/bad-cover.mp3" << 'PY'
import sys
from pathlib import Path
audio = Path(sys.argv[1]).read_bytes()
# Playable MPEG frames plus a malformed APIC payload.
apic = b"APIC" + (20).to_bytes(4, "big") + b"\x00\x00" + b"\x00image/png\x00\x03\x00not-an-image"
tag = b"ID3\x03\x00\x00" + bytes([0, 0, 0, len(apic)]) + apic
Path(sys.argv[2]).write_bytes(tag + audio)
PY

for kind in mp3 m4a; do
	rm -f "$work/out.png"
	[ "$(art "$work/cover.$kind")" = 16x16 ] || fail "the $kind cover was not decoded"
	encode -y -i "$work/out.png" -f rawvideo -pix_fmt rgb24 "$work/got.rgb"
	cmp -s "$work/cover.rgb" "$work/got.rgb" || fail "the $kind cover is not the embedded picture"
done
for track in tone.wav bad-cover.mp3 large.mp3; do
	got=$(art "$work/$track") || fail "$track did not load"
	[ "$got" = absent ] || fail "$track reported a cover"
done
echo "music player art ok"
