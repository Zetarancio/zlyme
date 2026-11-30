#!/usr/bin/env python3
"""Amiberry stays on the SDL3 release used by Batocera, without a second SDL."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
MK = (ROOT / "package/emulators/amiberry/amiberry.mk").read_text()
HASH = (ROOT / "package/emulators/amiberry/amiberry.hash").read_text()
CONFIG = (ROOT / "package/emulators/amiberry/Config.in").read_text()
LAUNCH = (ROOT / "package/system/nextui/paks/Emus/AMIGA.pak/launch.sh").read_text()

required = [
    "AMIBERRY_VERSION = v8.5.0",
    "-DUSE_OPENGL=OFF",
    "-DUSE_VULKAN=OFF",
    "-DBUNDLE_SDL=OFF",
    "sdl3 sdl3_image",
    "external/capsimage/LICENCE.txt",
    "rm -rf $(TARGET_DIR)/usr/share/amiberry/whdboot",
]
missing = [line for line in required if line not in MK]
if "select BR2_PACKAGE_SDL2" in CONFIG:
    missing.append("Config.in still selects SDL2")
if "amiberry-v8.5.0.tar.gz" not in HASH:
    missing.append("archive hash")
if "external/capsimage/LICENCE.txt" not in HASH:
    missing.append("capsimage license hash")
if "--download-whdboot" not in LAUNCH or "exec amiberry" not in LAUNCH:
    missing.append("WHDLoad download is not requested from the Amiga launcher")
if ".zlyme-fetch-ok" not in LAUNCH or "amiberry --download-whdboot || true" in LAUNCH:
    missing.append("a partial WHDLoad fetch is treated as finished")
if missing:
    print("amiberry recipe missing:", ", ".join(missing), file=sys.stderr)
    sys.exit(1)
print("amiberry recipe ok")
