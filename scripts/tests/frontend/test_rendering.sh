#!/bin/sh
# Rendered frames: the rail, icons, artwork ratios, layout at three sizes, and a tour.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

game_card a uuid-b beta.gb

# Representative names and a generated, original image for real PNG decoding.
# The odd-name and selection fixtures above remain unchanged.
mkdir -p "$work/visual-card/Roms/Game Boy (GB)" \
	"$work/visual-card/Roms/Super Nintendo Entertainment System (SFC)"
printf 'x\n' > "$work/visual-card/Roms/Game Boy (GB)/Super Mario Land.gb"
printf 'x\n' > "$work/visual-card/Roms/Game Boy (GB)/Tetris.gb"
mkdir -p "$work/artbook" "$work/ambient"
python3 - "$work/ambient/(GB).png" << 'PY'
from PIL import Image
import sys
im = Image.new("RGBA", (640, 480))
im.paste((32, 48, 64, 255), (400, 0, 640, 480))
im.save(sys.argv[1])
PY
python3 - "$work/artbook/(GB).png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
w, h = 640, 480
pixels = bytearray()
for y in range(h):
    pixels.append(0)
    pixels.extend((20, 40, 80) * w)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
mkdir -p "$work/visual-card/Roms/Game Boy (GB)/.media"
python3 - "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" <<'PY'
import struct
import sys
import zlib

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

# A synthetic geometric cover, not a copied ROM cover or firmware asset.
# Flux Showcase contains the entire portrait without distortion.
w, h = 116, 320
pixels = bytearray()
for y in range(h):
    pixels.append(0)
    for x in range(w):
        color = (79, 81, 49)
        if (x - 154) ** 2 + (y - 66) ** 2 < 33 ** 2:
            color = (236, 177, 91)
        if y > min(70 + abs(x - 64) * 2, 96 + abs(x - 170) * 2):
            color = (24, 37, 49)
        pixels.extend(color)
with open(sys.argv[1], "wb") as out:
    out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) +
              chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b""))
PY
printf 'x\n' > "$work/visual-card/Roms/Super Nintendo Entertainment System (SFC)/Super Mario World.sfc"
printf '%s\n' "$work/visual-card" > "$work/visual-libs"
printf '%s\n' 1 > "$work/visual-gen"
printf '%s\t%s\n' "$work/visual-card" uuid-visual > "$work/visual-vol"
cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
cat "\$0.out"
EOF
cat > "$work/zlyme-bluetooth" << EOF
#!/bin/sh
cat "\$0.out"
EOF
cat > "$work/zlyme-led" << EOF
#!/bin/sh
if [ -f "\$0.fail" ]; then
	exit 1
fi
cat "\$0.out"
EOF
chmod 0755 "$work/zlyme-wifi" "$work/zlyme-bluetooth" "$work/zlyme-led"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
cat > "$work/rail.txt" << EOF
wait screen=library focus=content row=0 stable=1 wifi=connected bt=disconnected bat=82 charge=0
shell printf 'wifi=off\\n' > "$work/zlyme-wifi.out"
shell printf 'bluetooth=unknown\\n' > "$work/zlyme-bluetooth.out"
shell printf 'capacity=10\\ncharging=1\\n' > "$work/zlyme-led.out"
wait screen=library focus=content row=0 stable=1 wifi=off bt=unknown bat=10 charge=1
check-absent $work/next
quit
EOF
# A failed battery command must not hide a valid radio reading.
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
: > "$work/zlyme-led.fail"
cat > "$work/rail-fail.txt" << EOF
wait wifi=connected bt=disconnected bat=unknown charge=unknown
quit
EOF
ZLYME_UI_STATUS_INTERVAL_MS=80 \
	run_script rail-fail "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/rail-fail.txt" key
rm -f "$work/zlyme-led.fail"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
ZLYME_UI_STATUS_INTERVAL_MS=80 \
	run_script rail "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/rail.txt" key
slot_dir=$visual_dir/slot_dir
mkdir -p "$slot_dir"
cat > "$work/rail-slots.txt" << EOF
wait screen=library stable=1 wifi=connected bt=disconnected
boxes $slot_dir/both-known.boxes
shot $slot_dir/both-known.png
markup $slot_dir/both-known.rml
shell printf '%s\n' 'bluetooth=connected' > "$work/zlyme-bluetooth.out"
wait wifi=connected bt=connected
boxes $slot_dir/both-connected.boxes
shot $slot_dir/both-connected.png
markup $slot_dir/both-connected.rml
shell printf '%s\n' 'wifi=off' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=off' > "$work/zlyme-bluetooth.out"
wait wifi=off bt=off
boxes $slot_dir/both-off.boxes
shot $slot_dir/both-off.png
markup $slot_dir/both-off.rml
shell printf '%s\n' 'bluetooth=disconnected' > "$work/zlyme-bluetooth.out"
wait wifi=off bt=disconnected
shell printf '%s\n' 'wifi=unknown' > "$work/zlyme-wifi.out"
wait wifi=unknown bt=disconnected
boxes $slot_dir/wifi-unknown.boxes
shot $slot_dir/wifi-unknown.png
shell printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=unknown' > "$work/zlyme-bluetooth.out"
wait wifi=connected bt=unknown
boxes $slot_dir/bt-unknown.boxes
shot $slot_dir/bt-unknown.png
shell printf '%s\n' 'wifi=unavailable' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=unavailable' > "$work/zlyme-bluetooth.out"
wait wifi=unavailable bt=unavailable
boxes $slot_dir/both-unavailable.boxes
shot $slot_dir/both-unavailable.png
shell printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out" && printf '%s\n' 'bluetooth=disconnected' > "$work/zlyme-bluetooth.out"
wait wifi=connected bt=disconnected
boxes $slot_dir/restored.boxes
shot $slot_dir/restored.png
quit
EOF
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
ZLYME_UI_STATUS_INTERVAL_MS=80 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script rail-slots "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/rail-slots.txt" key
python3 -c 'import PIL' || fail "python3-pil is required for the radio-slot pixel check"
python3 - "$slot_dir" << 'PY'
import sys
from PIL import Image
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5:
            continue
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes
def near(label, got, exp):
    if got is None:
        raise SystemExit("%s missing" % label)
    for actual, wanted in zip(got, exp):
        if abs(actual - wanted) > 1:
            raise SystemExit("%s %s != %s" % (label, got, exp))
wifi = (6, 418, 22, 22)
bt = (36, 418, 22, 22)
for name in ("both-known", "both-connected", "both-off", "wifi-unknown", "bt-unknown", "both-unavailable", "restored"):
    boxes = load(name + ".boxes")
    near(name + " wifi", boxes.get("wifi-icon"), wifi)
    near(name + " bt", boxes.get("bt-icon"), bt)
def box_visible(name, box):
    image = Image.open(root + "/" + name).convert("RGB")
    x, y, w, h = box
    visible = 0
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            if max(abs(a - b) for a, b in zip(image.getpixel((xx, yy)), (23, 25, 30))) > 8:
                visible += 1
    return visible
# A known icon has ink somewhere in its reserved box. An unknown slot is blank
# across the whole box, so a different glyph is not required to cover the center.
if box_visible("both-known.png", wifi) < 8 or box_visible("both-known.png", bt) < 8:
    raise SystemExit("known radios did not draw")
for name in ("both-connected", "both-off"):
    if box_visible(name + ".png", wifi) < 8 or box_visible(name + ".png", bt) < 8:
        raise SystemExit(name + " radios did not draw")
# Check the actual state-specific masks as well as visible ink and layout.
from html.parser import HTMLParser
class Icons(HTMLParser):
    def __init__(self):
        super().__init__()
        self.icons = {}
    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "img" and attrs.get("id") in ("wifi-icon", "bt-icon"):
            self.icons[attrs["id"]] = attrs

for name, wifi_src, bt_src, wifi_tone, bt_tone in (
    ("both-known", "status-wifi.png", "status-bt-idle.png", "status-on", "status-idle"),
    ("both-connected", "status-wifi.png", "status-bt.png", "status-on", "status-on"),
    ("both-off", "status-wifi-off.png", "status-bt-off.png", "status-off", "status-off"),
):
    parser = Icons()
    with open(root + "/" + name + ".rml") as markup:
        parser.feed(markup.read())
    for key, src, tone in (("wifi-icon", wifi_src, wifi_tone), ("bt-icon", bt_src, bt_tone)):
        attrs = parser.icons.get(key, {})
        classes = set(attrs.get("class", "").split())
        if attrs.get("src") != src or classes.intersection({"status-on", "status-idle", "status-off"}) != {tone} or classes.intersection({"hidden", "status-blank"}):
            raise SystemExit("%s %s wrong mask/state: %r" % (name, key, attrs))
if box_visible("wifi-unknown.png", wifi) != 0 or box_visible("wifi-unknown.png", bt) < 8:
    raise SystemExit("wifi unknown shifted or drew a false icon")
if box_visible("bt-unknown.png", wifi) < 8 or box_visible("bt-unknown.png", bt) != 0:
    raise SystemExit("bluetooth unknown shifted or drew a false icon")
if box_visible("both-unavailable.png", wifi) != 0 or box_visible("both-unavailable.png", bt) != 0:
    raise SystemExit("unavailable radios drew icons")
if box_visible("restored.png", wifi) < 8 or box_visible("restored.png", bt) < 8:
    raise SystemExit("restored radios did not draw")
print("radio slots held")
PY
echo "zlyme-ui radio slots: $slot_dir"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
cat > "$work/visual.txt" << EOF
wait screen=library ready=1 focus=content wifi=connected bt=disconnected bat=82 charge=0
boxes $visual_dir/systems.boxes
shot $visual_dir/systems.png
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $visual_dir/games.boxes
shot $visual_dir/games.png
key down
wait screen=games ready=1 row=1 focus=content
boxes $visual_dir/missing-art.boxes
shot $visual_dir/missing-art.png
key up
wait screen=games ready=1 row=0 focus=content
key left
wait screen=games focus=rail row=0
shot $visual_dir/rail-games.png
key down
key down
wait screen=settings focus=rail
key right
wait screen=settings focus=content
boxes $visual_dir/settings.boxes
shot $visual_dir/settings.png
key menu
wait screen=quick focus=content
shot $visual_dir/quick-pending.png
wait qsaved0=saved 40 qsaved1=saved 5 qeff2=connected qeff3=disconnected qsaved4=readback failed qsaved5=saved off qsaved6=saved on
boxes $visual_dir/quick.boxes
shot $visual_dir/quick.png
key back
wait screen=settings focus=content
key left
key up
key up
key right
wait screen=games focus=content row=0
key search
wait screen=details held=0
boxes $visual_dir/details.boxes
shot $visual_dir/details.png
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script visual "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" "$work/visual.txt" key
grep -F 'Using SDL renderer: opengl' "$work/visual.err" >/dev/null || fail "the layout frames did not use the OpenGL renderer"
[ -s "$visual_dir/systems.png" ] || fail "systems screenshot was not written"
[ -s "$visual_dir/games.png" ] || fail "games screenshot was not written"
[ -s "$visual_dir/details.png" ] || fail "details screenshot was not written"

# Test a few discriminating pixels of the actual settled software-rendered
# frame: selection, tinted rail glyph, real cover decoding and modal surface.
# This is not a full screenshot equivalence claim.
cat > "$work/visual-check.cpp" <<'CPP'
#include <SDL3/SDL.h>
#include <SDL3_image/SDL_image.h>
#include <cstdlib>
#include <cstdio>

static bool near_pixel(SDL_Surface* surface, int x, int y, int red, int green, int blue) {
    Uint8 r = 0, g = 0, b = 0, a = 0;
    return SDL_ReadSurfacePixel(surface, x, y, &r, &g, &b, &a) &&
           std::abs(int(r) - red) <= 8 && std::abs(int(g) - green) <= 8 &&
           std::abs(int(b) - blue) <= 8;
}

int main(int argc, char** argv) {
    if (argc != 4)
        return 2;
    SDL_Surface* systems = IMG_Load(argv[1]);
    SDL_Surface* games = IMG_Load(argv[2]);
    SDL_Surface* details = IMG_Load(argv[3]);
    bool ok = systems && games && details;
    if (ok) {
        ok = systems->w == 640 && systems->h == 480 &&
             games->w == 640 && games->h == 480 && details->w == 640 && details->h == 480;
        int glyph = 0;
        for (int y = 46; y < 80; ++y)
            for (int x = 15; x < 49; ++x)
                if (near_pixel(games, x, y, 12, 13, 16))
                    ++glyph;
        // Options is a single-column list. The selected row is the orange bar.
        int action_run = 0;
        int longest_action = 0;
        for (int y = 40; y < 420; ++y) {
            if (near_pixel(details, 200, y, 255, 121, 0) &&
                near_pixel(details, 400, y, 255, 121, 0)) {
                ++action_run;
                if (action_run > longest_action)
                    longest_action = action_run;
            } else {
                action_run = 0;
            }
        }
        ok = ok && near_pixel(systems, 380, 24, 255, 121, 0) &&
             near_pixel(games, 380, 60, 255, 121, 0) &&
             glyph >= 24 && near_pixel(games, 7, 42, 255, 121, 0) &&
             near_pixel(games, 1, 200, 23, 25, 30) && near_pixel(games, 470, 90, 79, 81, 49) &&
             near_pixel(games, 620, 90, 32, 48, 64) &&
             longest_action >= 40;
        if (longest_action < 40)
            std::fprintf(stderr, "options selection did not fill a list row (%d px)\n", longest_action);
    }
    if (systems) SDL_DestroySurface(systems);
    if (games) SDL_DestroySurface(games);
    if (details) SDL_DestroySurface(details);
    if (!ok)
        std::fprintf(stderr, "visual geometry or decoded pixel check failed\n");
    return ok ? 0 : 1;
}
CPP
# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror $(pkg-config --cflags sdl3 "$ZLYME_UI_HOST_IMAGE_PC") \
	-o "$work/visual-check" "$work/visual-check.cpp" $(pkg-config --libs sdl3 "$ZLYME_UI_HOST_IMAGE_PC")
"$work/visual-check" "$visual_dir/systems.png" "$visual_dir/games.png" "$visual_dir/details.png" || fail "visual pixel checks failed; inspect $visual_dir"
python3 - "$visual_dir" << 'PY'
import sys
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5 or parts[1] == "missing":
            continue
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes
def near(label, got, exp, tol=1):
    if got is None:
        raise SystemExit("%s missing" % label)
    for actual, wanted in zip(got, exp):
        if abs(actual - wanted) > tol:
            raise SystemExit("%s %s != %s" % (label, got, exp))
systems = load("systems.boxes")
games = load("games.boxes")
quick = load("quick.boxes")
details = load("details.boxes")
settings = load("settings.boxes")
near("rail", systems["rail"], (0, 0, 64, 480))
near("stage", systems["stage"], (64, 0, 576, 480))
near("canvas", systems["canvas"], (64, 0, 576, 448))
near("footer", systems["footer"], (72, 448, 560, 32))
near("library", systems["library"], (72, 8, 320, 432))
near("system-list", systems["system-list"], (72, 8, 320, 432))
near("clock", systems["rail-clock"], (0, 392, 64, 22))
near("wifi", systems["wifi-icon"], (6, 418, 22, 22))
near("battery", systems["battery-icon"], (2, 446, 22, 22))
near("heading", games["heading-row"], (72, 8, 320, 42))
near("games", games["games"], (72, 50, 320, 378))
near("game-list", games["game-list"], (72, 50, 320, 378))
near("game-row", games["row-0"], (72, 50, 320, 54))
near("game-art", games["game-art"], (446, 20, 147, 408))
missing_art = load("missing-art.boxes")
near("missing art row", missing_art["row-0"], (72, 50, 560, 54))
for element in ("game-art", "system-art"):
    if element in missing_art and missing_art[element][2] > 0 and missing_art[element][3] > 0:
        raise SystemExit("missing art retained " + element)
near("system-art", systems["system-art"], (0, 0, 640, 480))
near("quick", quick["quick"], (72, 8, 560, 436))
near("volume", quick["q-slider-0"], (72, 8, 560, 52))
near("brightness", quick["q-slider-1"], (72, 68, 560, 52))
near("radios", quick["q-row-0"], (72, 128, 560, 100))
near("services", quick["q-row-1"], (72, 236, 560, 100))
near("power", quick["q-row-2"], (72, 344, 560, 100))
near("settings-row", settings["row-0"], (72, 8, 560, 54))
if "heading-row" in settings and settings["heading-row"][3] > 0:
    raise SystemExit("Flux Settings root has a repeated heading")
tiles = [quick["q-tile-0"], quick["q-tile-1"]]
if abs(tiles[0][2] - tiles[1][2]) > 1:
    raise SystemExit("radio tiles differ %s" % (tiles,))
if tiles[0][0] + tiles[0][2] + 8 != tiles[1][0] and abs((tiles[0][0] + tiles[0][2] + 8) - tiles[1][0]) > 1:
    raise SystemExit("radio gap %s" % (tiles,))
track = quick["q-track-0"]
lane = quick["q-thumb-lane-0"]
thumb = quick["q-thumb-0"]
if lane[2] != track[2] - 18 and abs(lane[2] - (track[2] - 18)) > 1:
    raise SystemExit("thumb lane %s track %s" % (lane, track))
travel = track[2] - 18
expect = track[0] + int(round(0.40 * travel))
if abs(thumb[0] - expect) > 1 or thumb[0] < track[0] or thumb[0] + thumb[2] > track[0] + track[2] + 1:
    raise SystemExit("40%% thumb %s track %s" % (thumb, track))
near("options-row", details["value-row-0"], (72, 50, 560, 54))
print("layout boxes ok", "thumb", thumb, "track", track)
PY

# Rendered aspect ratios, not header parsing. Flux pane is 220x408 at absolute 410,20.
art_fit_dir=$visual_dir/art_fit_dir
mkdir -p "$art_fit_dir"
python3 - "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
def png(path, w, h, color):
    pixels = bytearray()
    for _y in range(h):
        pixels.append(0)
        pixels.extend(color * w)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
png(sys.argv[1], 320, 116, (40, 90, 140))
PY
cat > "$work/art-landscape.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/landscape.boxes
quit
EOF
run_script art-landscape "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" \
	"$work/art-landscape.txt" key
python3 - "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png" << 'PY'
import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
w, h = 40, 40
pixels = bytearray()
for _y in range(h):
    pixels.append(0)
    pixels.extend((180, 70, 40) * w)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
cat > "$work/art-square.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/square.boxes
quit
EOF
run_script art-square "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" \
	"$work/art-square.txt" key
printf 'not-an-image\n' > "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png"
cat > "$work/write-landscape-art.py" << 'PY'
import struct, sys, zlib
path = sys.argv[1]
w, h = 320, 116
pixels = bytearray()
for _y in range(h):
    pixels.append(0)
    pixels.extend((40, 90, 140) * w)
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(pixels), 9)) + chunk(b"IEND", b""))
PY
cat > "$work/art-bad.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/bad.boxes
shell python3 "$work/write-landscape-art.py" "$work/visual-card/Roms/Game Boy (GB)/.media/Super Mario Land.png"
key back
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0 focus=content
boxes $art_fit_dir/recover.boxes
quit
EOF
run_script art-bad "$work/visual-card" "$work/visual-libs" "$work/visual-gen" "$work/visual-vol" \
	"$work/art-bad.txt" key
python3 - "$art_fit_dir" << 'PY'
import sys
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5:
            continue
        boxes[parts[0]] = None if parts[1] == "missing" else tuple(int(part) for part in parts[1:])
    return boxes
def near(label, got, exp, tol=1):
    if got is None:
        raise SystemExit("%s missing" % label)
    for actual, wanted in zip(got, exp):
        if abs(actual - wanted) > tol:
            raise SystemExit("%s %s != %s" % (label, got, exp))
near("landscape", load("landscape.boxes").get("game-art"), (410, 184, 220, 79))
near("square", load("square.boxes").get("game-art"), (410, 114, 220, 220))
bad = load("bad.boxes").get("game-art")
if bad is not None and (bad[2] > 1 or bad[3] > 1):
    raise SystemExit("malformed artwork kept a visible pane %s" % (bad,))
near("recover", load("recover.boxes").get("game-art"), (410, 184, 220, 79))
print("rendered artwork ratios ok")
PY

layout_dir=$visual_dir/layout_dir
mkdir -p "$layout_dir"
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = getSystemVolume ]; then
	cat "$0.out"
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/zlyme-audio"
{
	printf '%s\n' 'wait screen=library ready=1'
	for percent in 0 1 2 5 6 40 70 94 95 97 99 100; do
		printf 'shell printf %%s\\\\n %s > "%s"\n' "$percent" "$work/zlyme-audio.out"
		printf '%s\n' 'key menu' "wait screen=quick row=0 qshow=${percent}%" "boxes $layout_dir/thumb-${percent}.boxes" 'key back' 'wait screen=library'
	done
	printf '%s\n' 'quit'
} > "$work/layout-thumbs.txt"
ZLYME_UI_RENDER_DRIVER=opengl \
	run_script layout-thumbs "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/layout-thumbs.txt" key
printf '%s\n' 40 > "$work/zlyme-audio.out"
cat > "$work/layout-wide.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0 qshow=40%
boxes $layout_dir/wide.boxes
shot $layout_dir/wide-quick.png
quit
EOF
ZLYME_UI_ROOT_WIDTH=960 ZLYME_UI_ROOT_HEIGHT=480 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script layout-wide "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/layout-wide.txt" key
cat > "$work/layout-four.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0 qshow=40%
boxes $layout_dir/four.boxes
shot $layout_dir/four-quick.png
key back
wait screen=library
boxes $layout_dir/four-library.boxes
shot $layout_dir/four-library.png
quit
EOF
ZLYME_UI_ROOT_WIDTH=800 ZLYME_UI_ROOT_HEIGHT=600 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script layout-four "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/layout-four.txt" key
python3 - "$layout_dir" << 'PY'
import sys
root = sys.argv[1]
def load(name):
    boxes = {}
    for line in open(root + "/" + name):
        parts = line.split()
        if len(parts) != 5 or parts[1] == "missing":
            continue
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes
def place(name):
    boxes = load(name)
    track = boxes["q-track-0"]
    thumb = boxes["q-thumb-0"]
    if thumb[0] < track[0] or thumb[0] + thumb[2] > track[0] + track[2] + 1:
        raise SystemExit("%s thumb outside %s %s" % (name, thumb, track))
    travel = track[2] - 18
    if travel <= 0:
        raise SystemExit("%s no travel" % name)
    return (thumb[0] - track[0]) / float(travel), track[2], thumb
prev = -1.0
for percent in (0, 1, 2, 5, 6, 40, 70, 94, 95, 97, 99, 100):
    fraction, width, thumb = place("thumb-%s.boxes" % percent)
    if fraction + 0.02 < prev:
        raise SystemExit("thumb moved backward at %s (%s after %s)" % (percent, fraction, prev))
    target = percent / 100.0
    if abs(fraction - target) > 0.03:
        raise SystemExit("thumb %s at %s expected %s width %s" % (percent, fraction, target, width))
    prev = fraction
    print("thumb", percent, round(fraction, 4), "track", width, thumb)
wide = load("wide.boxes")
four = load("four.boxes")
base = load("thumb-40.boxes")
if wide["q-slider-0"][2] <= base["q-slider-0"][2]:
    raise SystemExit("wide slider did not grow %s" % (wide["q-slider-0"],))
if four["canvas"][3] <= base["canvas"][3]:
    raise SystemExit("taller canvas did not grow %s" % (four["canvas"],))
if abs(four["library"][2] - 320) > 1 or abs(wide["rail"][2] - 64) > 1:
    raise SystemExit("intentional sizes changed")
wfrac = (wide["q-thumb-0"][0] - wide["q-track-0"][0]) / float(wide["q-track-0"][2] - 18)
ffrac = (four["q-thumb-0"][0] - four["q-track-0"][0]) / float(four["q-track-0"][2] - 18)
if abs(wfrac - 0.40) > 0.03 or abs(ffrac - 0.40) > 0.03:
    raise SystemExit("resized 40%% thumb wide %s four %s" % (wfrac, ffrac))
print("wide track", wide["q-track-0"], "four track", four["q-track-0"])
PY
echo "zlyme-ui layout: $layout_dir"

tour=$visual_dir/tour
mkdir -p "$tour"
mkdir -p "$tour/card/Roms/Game Boy (GB)" "$tour/card/Collections"
long="A Very Long Game Title That Must Stay On One Row"
printf 'x\n' > "$tour/card/Roms/Game Boy (GB)/${long}.gb"
printf 'x\n' > "$tour/card/Roms/Game Boy (GB)/Short.gb"
printf '%s\n' "Roms/Game Boy (GB)/${long}.gb" > "$tour/card/Collections/Favorites.txt"
printf '%s\n' "$tour/card" > "$work/tour-libs"
printf '%s\n' 1 > "$work/tour-gen"
printf '%s\t%s\n' "$tour/card" uuid-tour > "$work/tour-vol"
cat > "$work/tour.txt" << EOF
wait screen=library ready=1
shot $tour/systems.png
boxes $tour/systems.boxes
key confirm
wait screen=collections ready=1
shot $tour/collections.png
key confirm
wait screen=collection ready=1
shot $tour/collection.png
key back
key back
key down
key confirm
wait screen=games ready=1
shot $tour/games-long.png
key left
wait focus=rail screen=games
shot $tour/rail-focus.png
key down
key down
key right
wait screen=settings focus=content
key down
key down
key confirm
wait screen=appearance
shot $tour/appearance.png
key down
key down
key down
key right
key right
key confirm
wait screen=appearance
shot $tour/appearance-night.png
key right
key confirm
wait screen=appearance
shot $tour/appearance-paper.png
key up
key up
key right
key confirm
wait screen=appearance
shot $tour/appearance-dejavu.png
key down
key down
key left
key left
key left
key confirm
wait screen=appearance
key up
key up
key left
key confirm
wait screen=appearance
key back
key down
key down
key down
key confirm
wait screen=about
shot $tour/about.png
key back
key left
key down
key right
wait screen=quick focus=content
shot $tour/quick.png
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script tour "$tour/card" "$work/tour-libs" "$work/tour-gen" "$work/tour-vol" "$work/tour.txt" key
mkdir -p "$tour/empty/Roms"
printf '%s\n' "$tour/empty" > "$work/empty-libs"
printf '%s\n' 1 > "$work/empty-gen"
printf '%s\t%s\n' "$tour/empty" uuid-empty > "$work/empty-vol"
cat > "$work/empty.txt" << EOF
wait screen=library ready=1
shot $tour/empty-library.png
quit
EOF
ZLYME_UI_RENDER_DRIVER=opengl \
	run_script empty "$tour/empty" "$work/empty-libs" "$work/empty-gen" "$work/empty-vol" "$work/empty.txt" key
PATH="$work:$PATH" ZLYME_UI_TOOL_ROOT="$work" ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" ZLYME_UI_RENDER_DRIVER=opengl \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$tour/status.png" >"$work/status.out" 2>"$work/status.err"
grep -F 'Using SDL renderer: opengl' "$work/status.err" >/dev/null || fail "status frame did not use OpenGL"
grep -q 'screen status' "$work/status.err" || fail "status screen was not reached"
echo "zlyme-ui tour: $tour"

echo "$suite ok"
