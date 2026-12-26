#!/bin/sh
# Focused Phase 21 correction frames with semantic waits.
# Earlier review archives stay unchanged. This is not Flip acceptance.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui review focused: $*" >&2; exit 1; }

sha=$(git -C "$ROOT" rev-parse HEAD)
short=$(git -C "$ROOT" rev-parse --short=8 HEAD)
if [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]; then
	fail "capture requires a clean tracked worktree so the archive SHA matches the source"
fi
out=$ROOT/output/phase-21-review/$short
archive=$out/zlyme-ui-review-focused-$short.zip
[ ! -e "$archive" ] || fail "focused archive already exists: $archive"
[ -f "$ROOT/output/phase-21-review/e3fabdb9/zlyme-ui-review-e3fabdb9.zip" ] ||
	fail "the e3fabdb9 review archive is missing"
[ -f "$ROOT/output/phase-21-review/e3fabdb9/zlyme-ui-review-corrective-e3fabdb9.zip" ] ||
	fail "the e3fabdb9 corrective archive is missing"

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
command -v ffmpeg >/dev/null 2>&1 || fail "ffmpeg is required for Music artwork captures"

mkdir -p "$work/bin" "$work/music/Album" "$work/gb/Roms/Game Boy (GB)/Folder" \
	"$work/gb2/Roms/Game Boy (GB)" "$work/ps/Roms/Sony PlayStation (PS)"
printf 'rom\n' > "$work/gb/Roms/Game Boy (GB)/Folder/Nested.gb"
printf 'rom\n' > "$work/gb2/Roms/Game Boy (GB)/Other.gb"
printf 'disc1\n' > "$work/ps/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/ps/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\n' > "$work/ps/Roms/Sony PlayStation (PS)/List.m3u"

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
def wav(path):
    rate = 8000
    data = b"\x00\x00" * (rate * 8)
    hdr = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data", len(data))
    open(path, "wb").write(hdr + data)
png(sys.argv[1], (250, 124, 8))
png(sys.argv[2], (32, 96, 200))
wav(sys.argv[3])
PY
ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=440:d=4 -i "$work/cover-a.png" \
	-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
	"$work/music/Album/01-cover-a.mp3" || fail "could not write the first covered track"
ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=550:d=4 -i "$work/cover-b.png" \
	-map 0:a -map 1:v -c:a libmp3lame -c:v png -id3v2_version 3 -disposition:v attached_pic \
	"$work/music/Album/02-cover-b.mp3" || fail "could not write the second covered track"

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
chmod 0755 "$work/bin/"* "$work/zlyme-music"
cp "$work/zlyme-music" "$work/bin/zlyme-music"

stage=$work/stage
mkdir -p "$stage/accelerated" "$stage/contact-sheets"
missing=$work/missing.txt
evidence=$work/evidence.txt
: > "$missing"
: > "$evidence"

run_tour() {
	name=$1
	script=$2
	libs=$3
	vols=$4
	if PATH="$work/bin:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work/bin" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_RENDER_DRIVER=opengl \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_UI_INPUT=key \
		ZLYME_LIBRARIES_FILE="$libs" \
		ZLYME_BIOS_GENERATION="$work/gen" \
		ZLYME_LIBRARY_VOLUMES="$vols" \
		ZLYME_UI_MUSIC_ROOT="$work/music" \
		ZLYME_UI_MUSIC_CONTROL="$work/music-ctl" \
		ZLYME_UI_CLOCK=14:37 \
		SDL_AUDIODRIVER=dummy \
		timeout --foreground 45 "$work/zlyme-ui" --shell >"$work/$name.out" 2>"$work/$name.err"
	then
		grep -F 'Using SDL renderer: opengl' "$work/$name.err" >/dev/null ||
			printf '%s\n' "$name: OpenGL renderer was not used" >> "$missing"
		grep -E 'zlyme-ui: screen ' "$work/$name.err" | while IFS= read -r line; do
			printf '%s\n' "$name: $line" >> "$evidence"
		done
	else
		printf '%s\n' "$name: $(tail -n 4 "$work/$name.err" | tr '\n' ' ')" >> "$missing"
	fi
}

require_png() {
	[ -s "$1" ] || printf '%s\n' "missing $1" >> "$missing"
}

printf '1\n' > "$work/gen"

printf '%s\n' "$work/gb" > "$work/gb-libs"
printf '%s\tuuid-gb\n' "$work/gb" > "$work/gb-vol"
printf '%s\n%s\n' "$work/gb" "$work/gb2" > "$work/both-libs"
printf '%s\tuuid-gb\n%s\tuuid-gb2\n' "$work/gb" "$work/gb2" > "$work/both-vol"
printf '%s\n' "$work/ps" > "$work/ps-libs"
printf '%s\tuuid-ps\n' "$work/ps" > "$work/ps-vol"
printf '%s\n' "$work/gb" > "$work/music-libs"
printf '%s\tuuid-gb\n' "$work/gb" > "$work/music-vol"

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
shot $stage/accelerated/music-folder.png
key confirm
wait screen=music music=playing musicart=art-1.png musictime=0:01 / 0:04
shot $stage/accelerated/music-cover-a.png
key down
key confirm
wait screen=music music=playing musicart=art-2.png
shot $stage/accelerated/music-cover-b.png
key down
key confirm
wait screen=music music=playing musicart=absent
shot $stage/accelerated/music-coverless.png
quit
EOF
run_tour music "$work/music.txt" "$work/music-libs" "$work/music-vol"

cat > "$work/disc.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details discs=Disc1.img|Disc2.img options=rom
shot $stage/accelerated/disc-options.png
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
run_tour disc "$work/disc.txt" "$work/ps-libs" "$work/ps-vol"

cat > "$work/folder.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details options=rom
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=details options=folder folder=Roms/Game Boy (GB)/Folder
shot $stage/accelerated/folder-options.png
quit
EOF
run_tour folder "$work/folder.txt" "$work/gb-libs" "$work/gb-vol"

cat > "$work/merged.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key back
wait screen=library ready=1
key search
wait screen=details options=library libraries=gb|gb2
shot $stage/accelerated/merged-library.png
key confirm
wait screen=details options=system library=gb
shot $stage/accelerated/merged-system.png
quit
EOF
run_tour merged "$work/merged.txt" "$work/both-libs" "$work/both-vol"

cat > "$work/settings.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key confirm
wait screen=about
shot $stage/accelerated/about.png
key back
wait screen=settings
key down
key confirm
wait screen=storage
shot $stage/accelerated/storage.png
key back
wait screen=settings
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=settings-page settings=RetroAchievements
shot $stage/accelerated/retroachievements.png
quit
EOF
run_tour settings "$work/settings.txt" "$work/gb-libs" "$work/gb-vol"

cat > "$work/options.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details options=rom
shot $stage/accelerated/rom-options.png
quit
EOF
run_tour options "$work/options.txt" "$work/gb-libs" "$work/gb-vol"

require_png "$stage/accelerated/music-root.png"
require_png "$stage/accelerated/music-folder.png"
require_png "$stage/accelerated/music-cover-a.png"
require_png "$stage/accelerated/music-cover-b.png"
require_png "$stage/accelerated/music-coverless.png"
require_png "$stage/accelerated/disc-selected.png"
require_png "$stage/accelerated/folder-options.png"
require_png "$stage/accelerated/merged-library.png"
require_png "$stage/accelerated/merged-system.png"
require_png "$stage/accelerated/about.png"
require_png "$stage/accelerated/storage.png"
require_png "$stage/accelerated/retroachievements.png"
require_png "$stage/accelerated/rom-options.png"

if [ -s "$stage/accelerated/music-root.png" ] && [ -s "$stage/accelerated/music-folder.png" ]; then
	cmp -s "$stage/accelerated/music-root.png" "$stage/accelerated/music-folder.png" &&
		printf '%s\n' "music folder capture is identical to the root capture" >> "$missing"
fi

python3 - "$stage" "$missing" << 'PY'
import sys
from pathlib import Path
from PIL import Image
root = Path(sys.argv[1])
missing = Path(sys.argv[2])

def pane_mean(path):
    im = Image.open(path).convert("RGB")
    if im.size != (640, 480):
        raise SystemExit(f"{path} is not 640x480")
    raw = im.crop((430, 220, 474, 260)).tobytes()
    n = len(raw) // 3
    return tuple(sum(raw[i] for i in range(c, len(raw), 3)) / n for c in range(3))

checks = []
cover_a = root / "accelerated" / "music-cover-a.png"
cover_b = root / "accelerated" / "music-cover-b.png"
coverless = root / "accelerated" / "music-coverless.png"
if cover_a.is_file() and cover_b.is_file() and coverless.is_file():
    ar, ag, ab = pane_mean(cover_a)
    br, bg, bb = pane_mean(cover_b)
    cr, cg, cb = pane_mean(coverless)
    if not (ar > 160 and ag > 60 and ab < 80):
        checks.append(f"first cover was not the orange fixture ({ar:.1f},{ag:.1f},{ab:.1f})")
    if not (bb > 120 and br < 90 and bg < 140):
        checks.append(f"second cover was not the blue fixture ({br:.1f},{bg:.1f},{bb:.1f})")
    if cr > 80 or cg > 80 or cb > 80:
        checks.append(f"coverless playback kept a previous cover ({cr:.1f},{cg:.1f},{cb:.1f})")
else:
    checks.append("artwork frames were missing, so rendered covers were not compared")

files = sorted((root / "accelerated").glob("*.png"))
if files:
    thumbs = [Image.open(path).convert("RGB").resize((160, 120)) for path in files]
    cols = 4
    rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 160, rows * 120), (16, 16, 16))
    for i, thumb in enumerate(thumbs):
        sheet.paste(thumb, ((i % cols) * 160, (i // cols) * 120))
    sheet.save(root / "contact-sheets" / "focused.png")
if checks:
    with missing.open("a") as out:
        for line in checks:
            out.write(line + "\n")
PY

{
	echo "# Zlyme UI focused review $short"
	echo
	echo "Source: \`$sha\`"
	echo "Logical resolution: 640×480"
	echo "Primary renderer: OpenGL accelerated host fixture"
	echo
	echo "This archive records the focused correction states. Earlier archives were not overwritten."
	echo
	echo "Required evidence:"
	echo "- entered Music child folder Album"
	echo "- playback with the first embedded cover"
	echo "- playback with a distinct second cover"
	echo "- playback without artwork after a covered track"
	echo "- elapsed and total time"
	echo "- selected non-playlist disc"
	echo "- Folder Options"
	echo "- merged-system library selection"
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
	echo "zlyme-ui review focused: some requested frames were not captured" >&2
	cat "$missing" >&2
	exit 1
fi
echo "zlyme-ui review focused ok"
