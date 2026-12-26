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
echo "shell-art-header ok"
