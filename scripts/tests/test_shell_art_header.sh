#!/bin/sh
# Reject signed BMP heights that cannot be negated, and out-of-range sizes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "shell-art-header: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

rmlui_pin=ba95ffe8bfb6370efb2cdcca927eaad4710c5413
rmlui=$ROOT/output/build/rmlui-$rmlui_pin
[ -f "$rmlui/Include/RmlUi/Core/Core.h" ] || fail "pinned RmlUi source is not in output/build"
cache=${ZLYME_UI_HOST_CACHE:-$ROOT/.cache/zlyme-ui-host}
rmlui_build=$cache/rmlui-$rmlui_pin
[ -f "$rmlui_build/librmlui.a" ] || fail "host RmlUi library is not built"

python3 - "$work" << 'PY'
import struct, sys
from pathlib import Path
root = Path(sys.argv[1])

def bmp(path, width, height):
    buf = bytearray(26)
    buf[0:2] = b"BM"
    struct.pack_into("<i", buf, 18, width)
    struct.pack_into("<i", buf, 22, height)
    Path(path).write_bytes(buf)

bmp(root / "ok.bmp", 16, 16)
bmp(root / "topdown.bmp", 16, -16)
bmp(root / "intmin.bmp", 16, -2147483648)
bmp(root / "wide.bmp", 5000, 16)
bmp(root / "tall.bmp", 16, 5000)
bmp(root / "zero.bmp", 16, 0)

def jpeg(path, width, height):
    # Minimal SOF0 frame: SOI, SOF0, EOI. Enough for the header reader.
    sof = bytes([0xFF, 0xC0, 0x00, 0x0B, 0x08,
                 (height >> 8) & 0xFF, height & 0xFF,
                 (width >> 8) & 0xFF, width & 0xFF,
                 0x01, 0x01, 0x11, 0x00])
    Path(path).write_bytes(bytes([0xFF, 0xD8]) + sof + bytes([0xFF, 0xD9]))

jpeg(root / "ok.jpg", 32, 24)
jpeg(root / "wide.jpg", 5000, 16)
jpeg(root / "portrait.jpg", 24, 48)
jpeg(root / "landscape.jpg", 64, 32)
jpeg(root / "square.jpg", 40, 40)
Path(root / "bad.jpg").write_bytes(bytes([0xFF, 0xD8, 0xFF, 0xD9]))

def png(path, width, height):
    import zlib
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    Path(path).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IEND", b""))

png(root / "portrait.png", 24, 48)
png(root / "landscape.png", 64, 32)
png(root / "square.png", 40, 40)
png(root / "changing.png", 16, 16)
Path(root / "bad.png").write_bytes(b"\x89PNG\r\n\x1a\nnot-a-header")
PY

cat > "$work/main.cpp" << 'EOF'
#include "shell_art.h"
#include <string>

static int expect(const std::string& path, bool want, int want_w, int want_h) {
    int w = 0, h = 0;
    const bool ok = zlyme::host_image_size(path, w, h);
    if (ok != want)
        return 1;
    if (want && (w != want_w || h != want_h))
        return 1;
    return 0;
}

int main(int argc, char** argv) {
    if (argc != 2)
        return 2;
    const std::string root = argv[1];
    if (expect(root + "/ok.bmp", true, 16, 16))
        return 1;
    if (expect(root + "/topdown.bmp", true, 16, 16))
        return 1;
    if (expect(root + "/intmin.bmp", false, 0, 0))
        return 1;
    if (expect(root + "/wide.bmp", false, 0, 0))
        return 1;
    if (expect(root + "/tall.bmp", false, 0, 0))
        return 1;
    if (expect(root + "/zero.bmp", false, 0, 0))
        return 1;
    if (expect(root + "/ok.jpg", true, 32, 24))
        return 1;
    if (expect(root + "/wide.jpg", false, 0, 0))
        return 1;
    if (expect(root + "/bad.jpg", false, 0, 0))
        return 1;
    if (expect(root + "/portrait.jpg", true, 24, 48))
        return 1;
    if (expect(root + "/landscape.jpg", true, 64, 32))
        return 1;
    if (expect(root + "/square.jpg", true, 40, 40))
        return 1;
    if (expect(root + "/portrait.png", true, 24, 48))
        return 1;
    if (expect(root + "/landscape.png", true, 64, 32))
        return 1;
    if (expect(root + "/square.png", true, 40, 40))
        return 1;
    if (expect(root + "/bad.png", false, 0, 0))
        return 1;
    if (expect(root + "/changing.png", true, 16, 16))
        return 1;
    return 0;
}
EOF

# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror -DZLYME_UI_HOST_TEST \
	-I"$ROOT/package/system/zlyme-ui/src" -I"$rmlui/Include" \
	$(pkg-config --cflags freetype2 glib-2.0) \
	-o "$work/shell-art-header" \
	"$ROOT/package/system/zlyme-ui/src/shell_art.cpp" \
	"$work/main.cpp" \
	"$rmlui_build/librmlui.a" \
	$(pkg-config --libs freetype2 glib-2.0) || fail "header test compile failed"

"$work/shell-art-header" "$work" || fail "BMP header bounds were not enforced"
python3 - "$work/changing.png" << 'PY'
import struct, sys, zlib
from pathlib import Path
path = Path(sys.argv[1])
def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
ihdr = struct.pack(">IIBBBBB", 48, 24, 8, 2, 0, 0, 0)
path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IEND", b""))
PY
cat > "$work/changing.cpp" << 'EOF'
#include "shell_art.h"
#include <string>
int main(int argc, char** argv) {
    int w = 0, h = 0;
    if (argc != 2 || !zlyme::host_image_size(argv[1], w, h) || w != 48 || h != 24)
        return 1;
    return 0;
}
EOF
c++ -std=c++17 -Wall -Wextra -Werror -DZLYME_UI_HOST_TEST \
	-I"$ROOT/package/system/zlyme-ui/src" -I"$rmlui/Include" \
	$(pkg-config --cflags freetype2 glib-2.0) \
	-o "$work/shell-art-changing" \
	"$ROOT/package/system/zlyme-ui/src/shell_art.cpp" \
	"$work/changing.cpp" \
	"$rmlui_build/librmlui.a" \
	$(pkg-config --libs freetype2 glib-2.0) || fail "changing artwork compile failed"
"$work/shell-art-changing" "$work/changing.png" || fail "a replaced artwork file kept the previous size"
echo "shell-art-header ok"
