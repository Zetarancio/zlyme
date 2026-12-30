#!/usr/bin/env python3
"""Amiga uses the Amiberry v8.5.0 libretro core."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
MK = (ROOT / "package/emulators/libretro-amiberry/libretro-amiberry.mk").read_text()
HASH = (ROOT / "package/emulators/libretro-amiberry/libretro-amiberry.hash").read_text()
LAUNCH = (ROOT / "package/system/zlyme-emu-paks/paks/Emus/AMIGA.pak/launch.sh").read_text()
PAKS = (ROOT / "package/system/zlyme-systems/emu-paks.txt").read_text()

required = [
    "LIBRETRO_AMIBERRY_VERSION = v8.5.0",
    "LIBRETRO_AMIBERRY_DL_SUBDIR = amiberry",
    "platform=unix",
    "ARCH=aarch64",
    "deps/nlohmann",
    "e18e09d634d612a01781168ad4d76be10a7e3bad",
    "76a3d54feb0ee0ce9d59b90aa24694f3782063d3",
    "amiberry_libretro.so",
    "external/floppybridge/src/FloppyBridge.h",
    "external/lhasa/COPYING.md",
    "external/imgui/LICENSE.txt",
]
missing = [line for line in required if line not in MK]
if "curl " in MK or "github.com/nlohmann" in MK:
    missing.append("the recipe downloads nlohmann json")
if "WHDLoad" in MK or "jst.lha" in MK or "skick346" in MK:
    missing.append("the recipe installs a restricted helper")
if "cp -a $(@D)/whdboot" not in MK:
    missing.append("bundled boot seed")
if "amiberry-v8.5.0.tar.gz" not in HASH:
    missing.append("archive hash")
for name in (
    "external/floppybridge/src/FloppyBridge.h",
    "external/lhasa/COPYING.md",
    "external/imgui/LICENSE.txt",
):
    if name not in HASH:
        missing.append(name)
if "capsimage" in HASH:
    missing.append("capsimage hash")
if (
    "exec ra-run" not in LAUNCH
    or "EMU_EXE=amiberry" not in LAUNCH
    or "${EMU_EXE}_libretro.so" not in LAUNCH
):
    missing.append("launcher")
if "exec amiberry " in LAUNCH:
    missing.append("standalone launcher")
if "cp -a" in LAUNCH or "/usr/share/amiberry/whdboot" in LAUNCH:
    missing.append("launcher still copies the boot seed")
if "AMIGA\tamiberry\tlr" not in PAKS:
    missing.append("catalog type")
for path in (
    "package/emulators/amiberry",
    "package/system/nextui/zlyme/amiberry-whdboot.sh",
    "package/system/zlyme-session/paks/Tools/Amiga WHDBoot.pak",
    "package/system/zlyme-artbook/tools/Amiga WHDBoot.pak",
):
    if (ROOT / path).exists():
        missing.append(path)
if missing:
    print("amiberry libretro recipe missing:", ", ".join(missing), file=sys.stderr)
    sys.exit(1)
print("amiberry libretro recipe ok")
