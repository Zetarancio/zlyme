#!/usr/bin/env bash
# Verify the packed application input path, not just output/target. Local
# Buildroot packages can keep old compiled objects after a source edit.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)

# The tree is an unsquashfs destination or a fixture. It must contain
# exactly the finished system and Tool PNGs plus NOTICE.md.
check_artbook() {
	local tree=$1
	/usr/bin/python3 - "$tree" "$repo" << 'PY'
import re
import sys
from pathlib import Path

from PIL import Image

root = Path(sys.argv[1])
repo = Path(sys.argv[2])
base = root / "usr/share/nextui/artbook"
if not base.is_dir():
    sys.exit("artbook directory missing")
if (base / "list").exists() or (base / "resources").exists():
    sys.exit("artbook install contains source or list wallpaper")
notice = base / "NOTICE.md"
pkg_notice = repo / "package/system/zlyme-artbook/NOTICE.md"
if not notice.is_file() or notice.read_bytes() != pkg_notice.read_bytes():
    sys.exit("NOTICE.md is not the package notice")

def tags():
    found = []
    for line in (repo / "package/system/nextui/rom-dirs.txt").read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        match = re.search(r"\(([^)]+)\)$", line)
        if not match:
            sys.exit("rom-dirs line has no tag: " + line)
        found.append(match.group(1))
    return found

def tools():
    paks = repo / "package/system/nextui/paks/Tools"
    return sorted(path.name[:-4] for path in paks.iterdir() if path.name.endswith(".pak"))

expected = {"system/(%s).png" % tag for tag in tags()}
expected.update("tools/%s.png" % name for name in tools())
expected.add("special/recent.png")
expected.add("special/tools.png")
found = set()
for path in base.rglob("*"):
    if path.is_dir():
        continue
    rel = path.relative_to(base).as_posix()
    if rel == "NOTICE.md":
        continue
    if rel.endswith(".svg") or "background.png" in rel:
        sys.exit("source asset installed: " + rel)
    found.add(rel)
if found != expected:
    sys.exit("artbook inventory mismatch: " + " ".join(sorted(found ^ expected)))

def png_ok(path):
    try:
        image = Image.open(path)
        image.load()
    except Exception:
        return False
    return image.size == (640, 480) and image.mode == "RGBA"

for rel in sorted(expected):
    if not png_ok(base / rel):
        sys.exit("not a 640x480 RGBA PNG: " + rel)
print("artbook rootfs", len(tags()), len(tools()), 2)
PY
}

if [ "${1:-}" = --check-artbook ]; then
	check_artbook "${2:?expected an artbook tree}"
	exit 0
fi

image=${1:?expected rootfs.squashfs}
host=${HOST_DIR:?HOST_DIR is required}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

files=(
	usr/sbin/zlyme-pak-hotkey
	usr/sbin/zlyme-keylidmon
	usr/sbin/zlyme-session
	usr/sbin/zlyme-governor
	usr/sbin/zlyme-suspend
	usr/share/nextui/bin/suspend
	usr/sbin/nextui-session
	usr/share/zlyme/zlyme-session.sh
	usr/share/zlyme/pak-input.sh
	usr/share/zlyme/ppsspp-binds.sh
	usr/share/zlyme/flycast-binds.sh
	usr/lib/gamecontrollerdb.txt
	usr/bin/ra-run
	usr/bin/pico8
	usr/bin/start_dsperate
	usr/bin/start_dolphin
	usr/bin/PPSSPPSDL
	usr/bin/start_armsx2
	usr/share/nextui/paks/Emus/NDS.pak/launch.sh
	usr/share/zlyme/emu-defaults/ppsspp.ini
	usr/share/zlyme/emu-defaults/controls.ini
	usr/share/zlyme/emu-defaults/flycast/emu.cfg
	usr/share/nextui/paks/Emus/PSP.pak/launch.sh
	usr/share/nextui/paks/Emus/DC.pak/launch.sh
	usr/share/nextui/paks/Emus/OPENBOR.pak/launch.sh
	usr/share/nextui/paks/Emus/PORTS.pak/launch.sh
	usr/share/nextui/paks/Emus/WINE.pak/launch.sh
)
"$host/bin/unsquashfs" -no-progress -match -d "$tmp" "$image" \
	"${files[@]}" >/dev/null

check_copy() {
	local source=$1 target=$2
	if ! cmp -s "$repo/$source" "$tmp/$target"; then
		echo "input-rootfs: stale or missing $target (source $source)" >&2
		exit 1
	fi
}

check_copy package/system/zlyme-session/zlyme-session usr/share/zlyme/zlyme-session.sh
check_copy package/system/zlyme-session/governor.sh usr/sbin/zlyme-governor
check_copy package/system/zlyme-session/suspend usr/sbin/zlyme-suspend
if [ "$(readlink "$tmp/usr/share/nextui/bin/suspend")" != /usr/sbin/zlyme-suspend ]; then
	echo "input-rootfs: NextUI suspend is not the zlyme-suspend link" >&2
	exit 1
fi
if [ "$(readlink "$tmp/usr/sbin/nextui-session")" != zlyme-session ]; then
	echo "input-rootfs: nextui-session is not the zlyme-session compatibility name" >&2
	exit 1
fi
check_copy package/system/zlyme-session/pak-input.sh usr/share/zlyme/pak-input.sh
check_copy package/system/zlyme-session/ppsspp-binds.sh usr/share/zlyme/ppsspp-binds.sh
check_copy package/system/zlyme-session/flycast-binds.sh usr/share/zlyme/flycast-binds.sh
check_copy package/system/nextui/zlyme/gamecontrollerdb.txt usr/lib/gamecontrollerdb.txt
check_copy package/system/zlyme-session/ra-run.sh usr/bin/ra-run
check_copy package/emulators/pico8/start_pico8.sh usr/bin/pico8
check_copy package/emulators/dsperate/start_dsperate.sh usr/bin/start_dsperate
check_copy package/emulators/libretro-dolphin/start_dolphin.sh usr/bin/start_dolphin
check_copy package/emulators/libretro-armsx2/start_armsx2.sh usr/bin/start_armsx2
check_copy package/system/zlyme-emu-paks/paks/Emus/NDS.pak/launch.sh usr/share/nextui/paks/Emus/NDS.pak/launch.sh
check_copy board/my355/fsoverlay/usr/share/zlyme/emu-defaults/ppsspp.ini usr/share/zlyme/emu-defaults/ppsspp.ini
check_copy board/my355/fsoverlay/usr/share/zlyme/emu-defaults/controls.ini usr/share/zlyme/emu-defaults/controls.ini
check_copy board/my355/fsoverlay/usr/share/zlyme/emu-defaults/flycast/emu.cfg usr/share/zlyme/emu-defaults/flycast/emu.cfg
check_copy package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh usr/share/nextui/paks/Emus/PSP.pak/launch.sh
check_copy package/system/zlyme-emu-paks/paks/Emus/DC.pak/launch.sh usr/share/nextui/paks/Emus/DC.pak/launch.sh
check_copy package/system/zlyme-emu-paks/paks/Emus/OPENBOR.pak/launch.sh usr/share/nextui/paks/Emus/OPENBOR.pak/launch.sh
check_copy package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh usr/share/nextui/paks/Emus/PORTS.pak/launch.sh
check_copy package/system/zlyme-emu-paks/paks/Emus/WINE.pak/launch.sh usr/share/nextui/paks/Emus/WINE.pak/launch.sh

# USING_EGL plus USING_FBDEV swaps a null native window. The packed
# binary must be the SDL KMSDRM build, and it must match this target tree.
if grep -aqF 'Unable to create EGL surface' "$tmp/usr/bin/PPSSPPSDL"; then
	echo "input-rootfs: PPSSPPSDL still contains the separate EGL swap path" >&2
	exit 1
fi
if ! cmp -s "$tmp/usr/bin/PPSSPPSDL" "${TARGET_DIR:?}/usr/bin/PPSSPPSDL"; then
	echo "input-rootfs: stale or missing usr/bin/PPSSPPSDL" >&2
	exit 1
fi

for binary in zlyme-pak-hotkey zlyme-keylidmon; do
	file="$tmp/usr/sbin/$binary"
	if ! grep -aqF 'Microsoft X-Box 360 pad' "$file"; then
		echo "input-rootfs: $binary is not the virtual-controller implementation" >&2
		exit 1
	fi
	if grep -aqE 'Miyoo Flip Gamepad|/dev/input/js0|/dev/js0' "$file"; then
		echo "input-rootfs: $binary contains an old physical-controller path" >&2
		exit 1
	fi
done

if ! "$host/bin/unsquashfs" -no-progress -d "$tmp/artbook" "$image" \
	usr/share/nextui/artbook >/dev/null
then
	echo "input-rootfs: artbook is missing from the squashfs" >&2
	exit 1
fi
check_artbook "$tmp/artbook"

echo "input-rootfs: packed application input path verified"
