#!/bin/sh
# ArtBook package checks. Rendering is mandatory when the tools exist.
# A missing archive or renderer exits 77. That is not a passing render.
# CI: no. The ArtBook job runs it in the build container, when its files change.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
PKG=$ROOT/package/system/zlyme-artbook
ARCHIVE_NAME=d772d07109701d9bd7c9fda305bfef6601105ab8.tar.gz
ARCHIVE_SHA=430110584bafa614b7a3f4af1891c675e58de60e6658e3758d0724554f77ebd3

[ -f "$PKG/NOTICE.md" ] || fail "notice missing"
grep -q 'CC BY-NC-SA' "$PKG/NOTICE.md" || fail "license missing"
grep -q 'd772d07109701d9bd7c9fda305bfef6601105ab8' "$PKG/NOTICE.md" || fail "commit missing"
grep -q 'Anthony Caccese' "$PKG/NOTICE.md" || fail "author missing"
grep -q "$ARCHIVE_SHA" "$PKG/zlyme-artbook.hash" || fail "archive checksum missing"
grep -q 'ZLYME_ARTBOOK_VERSION = d772d07109701d9bd7c9fda305bfef6601105ab8' "$PKG/zlyme-artbook.mk" || fail "package pin drifted"
grep -q '/usr/bin/python3' "$PKG/zlyme-artbook.mk" || fail "recipe does not use the container Python"
grep -q 'RSVG = "/usr/bin/rsvg-convert"' "$PKG/compose.py" || fail "recipe does not use the container rasterizer"
if grep -q 'host-librsvg' "$PKG/zlyme-artbook.mk"; then
	fail "recipe still builds host-librsvg"
fi
grep -q 'branches:' "$ROOT/.github/workflows/docker-image.yml" || fail "docker publish is not branch limited"
grep -q "github.ref == 'refs/heads/main'" "$ROOT/.github/workflows/docker-image.yml" || fail "manual docker dispatch can publish latest"
grep -q 'viewBox="0 0 453 1080"' "$PKG/resources/system-art-mask.svg" || fail "mask viewBox changed"
grep -q 'CC BY-NC-SA' "$PKG/resources/README.md" || fail "mask license missing"
if grep -n '/storage' "$PKG/compose.py" "$PKG/zlyme-artbook.mk"; then
	fail "artwork build mentions /storage"
fi
grep -q "rm -rf \$(TARGET_DIR)/usr/share/zlyme/artbook\$" "$PKG/zlyme-artbook.mk" || fail "install keeps stale art"

python3 - "$ROOT/package/system/zlyme-systems/rom-dirs.txt" "$PKG/systems.txt" << 'PY'
import re, sys
from pathlib import Path
roms, mapping = map(Path, sys.argv[1:])
tags = []
for line in roms.read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    tags.append(re.search(r"\(([^)]+)\)$", line).group(1))
got = []
for line in mapping.read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    got.append(line.split()[0])
if got != tags:
    sys.exit("system map does not match rom-dirs")
print("static", len(tags))
PY

command -v rsvg-convert >/dev/null 2>&1 || missing "rsvg-convert is not installed"
/usr/bin/python3 -c 'import PIL' >/dev/null 2>&1 || missing "container Python has no Pillow"

dl=${ZLYME_ARTBOOK_DL:-$ROOT/dl/zlyme-artbook}
archive=$dl/$ARCHIVE_NAME
if [ ! -f "$archive" ]; then
	mkdir -p "$dl"
	curl -fsSL -o "$archive" \
		"https://github.com/anthonycaccese/art-book-next-es-de/archive/${ARCHIVE_NAME}" \
		|| missing "could not download the pinned archive"
fi
got=$(sha256sum "$archive" | awk '{print $1}')
[ "$got" = "$ARCHIVE_SHA" ] || fail "archive checksum mismatch"

tar -xzf "$archive" -C "$work"
upstream=$(find "$work" -maxdepth 1 -type d -name 'art-book-next-es-de-*' | head -1)
[ -n "$upstream" ] || fail "archive layout changed"

sheets=${ZLYME_ARTBOOK_SHEETS:-$work/sheets}
mkdir -p "$sheets" "$work/once/system" "$work/once/ambient" "$work/once/tools"
scratch() { find /tmp -maxdepth 1 -type d -name 'zlyme-artbook-*' | sort; }
render() {
	/usr/bin/python3 "$PKG/compose.py" --upstream "$upstream" \
		--font "$upstream/_inc/fonts/ChangaOne-Italic.ttf" \
		--tools "$PKG/tools" --paks "$ROOT/package/system/zlyme-session/paks/Tools" "$@"
}
before=$(scratch)
echo stale > "$work/once/system/(GONE).png"
echo stale > "$work/once/ambient/(GONE).png"
echo stale > "$work/once/tools/GONE.png"
render --out "$work/once" --map "$PKG/systems.txt" --contact "$sheets"
render --out "$work/twice" --map "$PKG/systems.txt"
diff -r "$work/once" "$work/twice" >/dev/null || fail "output is not deterministic"
test ! -e "$work/once/system/(GONE).png" || fail "removed system art survived"
test ! -e "$work/once/ambient/(GONE).png" || fail "removed ambient art survived"
test ! -e "$work/once/tools/GONE.png" || fail "removed Tool art survived"
[ "$(ls "$work/once" | tr '\n' ' ')" = "ambient system tools " ] || fail "unexpected artwork output"
printf 'NOPE nope NOPE\n' > "$work/bad-map.txt"
if render --out "$work/bad-out" --map "$work/bad-map.txt" 2>/dev/null; then
	fail "a missing system picture was accepted"
fi
[ "$before" = "$(scratch)" ] || fail "temporary directory leaked"
for sheet in systems-light systems-dark ambient-dark tools-light tools-dark; do
	[ -s "$sheets/$sheet.png" ] || fail "contact sheet missing: $sheet"
done

/usr/bin/python3 - "$PKG/compose.py" "$work/once/system" "$ROOT/package/system/zlyme-systems/rom-dirs.txt" "$upstream" << 'PY'
import importlib.util
import re
import sys
from pathlib import Path

from PIL import Image

spec = importlib.util.spec_from_file_location("compose", sys.argv[1])
compose = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compose)
out, roms, upstream = map(Path, sys.argv[2:])
font = upstream / "_inc/fonts/ChangaOne-Italic.ttf"

# Inventory, size, and the native name column.
tags = [re.search(r"\(([^)]+)\)$", line.strip()).group(1) for line in roms.read_text().splitlines()
        if line.strip() and not line.startswith("#")]
if sorted(p.name for p in out.iterdir()) != sorted("(%s).png" % tag for tag in tags):
    sys.exit("system inventory does not match rom-dirs")
for tag in tags:
    image = Image.open(out / ("(%s).png" % tag))
    if image.size != (640, 480) or image.mode != "RGBA":
        sys.exit("bad system image " + tag)
    box = image.getchannel("A").getbbox()
    if box is None or box[0] < compose.SAFE_X:
        sys.exit("system art crosses the name column " + tag)

# Flux Ambient must be derived before logo placement. Check every alpha
# plane against the original illustration, and independently sample RGB.
ambient = out.parent / "ambient"
if {p.name for p in ambient.iterdir()} != {p.name for p in out.iterdir()}:
    sys.exit("ambient inventory does not match root artwork")
from PIL import ImageChops
for tag, stem, _label, _shared in compose.load_map(Path(sys.argv[1]).parent / "systems.txt"):
    original = compose.system_canvas(upstream / "_inc/systems/artwork" / (stem + ".png"))
    muted = Image.open(ambient / ("(%s).png" % tag))
    muted.load()
    if muted.size != (640, 480) or muted.mode != "RGBA":
        sys.exit("bad ambient image " + tag)
    if ImageChops.difference(original.getchannel("A"), muted.getchannel("A")).getbbox():
        sys.exit("ambient alpha changed " + tag)
    if muted.getchannel("A").getbbox()[0] < compose.SAFE_X:
        sys.exit("ambient crosses name column " + tag)
    for y in range(0, 480, 17):
        for x in range(0, 640, 13):
            r, g, b, a = original.getpixel((x, y))
            lum = .2126 * r + .7152 * g + .0722 * b
            expected = (tuple(round(.45 * (lum + .35 * (channel - lum)) + .55 * shade)
                              for channel, shade in zip((r, g, b), (9, 10, 13))) + (a,)
                        if a else (0, 0, 0, 0))
            if muted.getpixel((x, y)) != expected:
                sys.exit("ambient RGB mismatch " + tag + " at " + str((x, y)))

# The stock Tool inventory and the right-side composition are independent of system art.
tools = out.parent / "tools"
names = {"Files", "Moonlight", "Music Player", "PortMaster", "RetroArch", "USB Transfer", "ZcrapeGoat"}
if {p.name for p in tools.iterdir()} != {name + ".png" for name in names}:
    sys.exit("Tool artwork inventory mismatch")
for name in names:
    image = compose.load_rgba(tools / (name + ".png"))
    box = image.getchannel("A").getbbox()
    if image.size != (640, 480) or box is None or box[0] < compose.SAFE_X:
        sys.exit("bad Tool composition " + name)
mask = compose.load_alpha_mask(Path(sys.argv[1]).parent / "resources/system-art-alpha.png")
compose.validate_mask(mask)
sources = Path(sys.argv[1]).parent / "tools"
for name in names:
    original = compose.load_rgba(sources / (name + ".pak") / "background.png")
    if not compose.respects_mask(compose.apply_canonical_mask(original, mask), mask):
        sys.exit("Tool alpha outside canonical mask: " + name)

# RPG Maker XP has the EasyRPG strip and its own wordmark.
if compose.require_logo_font(font).getname() != ("Changa One", "Italic"):
    sys.exit("wordmark font changed")
base = compose.system_canvas(upstream / "_inc/systems/artwork/easyrpg.png")
easy = compose.load_rgba(out / "(EASYRPG).png")
mkxp = compose.load_rgba(out / "(MKXPZ).png")
triples = list(zip(base.getdata(), easy.getdata(), mkxp.getdata()))
if sum(e != m for _b, e, m in triples) < 100:
    sys.exit("MKXP-Z logo matches EasyRPG")
if sum(b == e == m for b, e, m in triples) < 1000:
    sys.exit("shared artwork was replaced")

# A long wordmark wraps, keeps every word and stays inside the frame.
seen = []
real_draw = compose.ImageDraw.Draw

class RecordingDraw:
    def __init__(self, image):
        self.draw = real_draw(image)

    def text(self, xy, text, **options):
        seen.append(text)
        return self.draw.text(xy, text, **options)

compose.ImageDraw.Draw = RecordingDraw
mark = compose.wordmark("Very Long Wordmark Name", font)
compose.ImageDraw.Draw = real_draw
if " ".join(seen[-2:]) != "Very Long Wordmark Name" and seen[-1] != "Very Long Wordmark Name":
    sys.exit("wordmark lost text: %r" % seen[-2:])
if mark.width > compose.LOGO_MAX_W:
    sys.exit("long name is wider than the logo bound")

# Centered in the artwork region, black contour, half black shadow.
square = compose.styled_logo(Image.new("RGBA", (20, 20), (255, 255, 255, 255)))
if square.size != (20 + compose.SHADOW * 2, 20 + compose.SHADOW * 2):
    sys.exit("shadow padding changed")
if square.getpixel((compose.SHADOW - compose.OUTLINE, compose.SHADOW + 10))[:3] != (0, 0, 0):
    sys.exit("contour is not black")
shadow = square.getpixel((1, compose.SHADOW + 10))
if shadow[:3] != (0, 0, 0) or not 100 <= shadow[3] <= 140:
    sys.exit("shadow is not half black: %s" % (shadow,))
for logo in (mark, square):
    x, y = compose.logo_origin(logo)
    if (abs(x + logo.width / 2 - compose.SAFE_X - compose.REGION_W / 2) > 0.5 or
            abs(y + logo.height / 2 - compose.HEIGHT / 2) > 0.5):
        sys.exit("logo is not centered")
print("rendered", len(tags))
PY
echo "artbook ok"
