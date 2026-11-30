#!/usr/bin/env python3
"""Amiberry stays on the SDL3 release used by Batocera, without a second SDL."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
MK = (ROOT / "package/emulators/amiberry/amiberry.mk").read_text()
HASH = (ROOT / "package/emulators/amiberry/amiberry.hash").read_text()
CONFIG = (ROOT / "package/emulators/amiberry/Config.in").read_text()
LAUNCH = (ROOT / "package/system/nextui/paks/Emus/AMIGA.pak/launch.sh").read_text()
SETUP = (ROOT / "package/system/nextui/paks/Tools/Amiga WHDBoot.pak/launch.sh").read_text()
HELPER = (ROOT / "package/system/nextui/zlyme/amiberry-whdboot.sh").read_text()

required = [
    "AMIBERRY_VERSION = v8.5.0",
    "-DUSE_OPENGL=OFF",
    "-DUSE_VULKAN=OFF",
    "-DBUNDLE_SDL=OFF",
    "sdl3 sdl3_image",
    "external/capsimage/LICENCE.txt",
    "external/ImGuiFileDialog/LICENSE",
    "external/floppybridge/src/FloppyBridge.h",
    "rm -rf $(TARGET_DIR)/usr/share/amiberry/whdboot",
    "rm -rf $(TARGET_DIR)/usr/share/amiberry/controllers",
    "rm -rf $(TARGET_DIR)/usr/share/amiberry/roms",
    "rm -rf $(TARGET_DIR)/usr/lib/amiberry",
    "KryoFlux non-commercial (capsimage, not a GPL license)",
]
missing = [line for line in required if line not in MK]
if "select BR2_PACKAGE_SDL2" in CONFIG:
    missing.append("Config.in still selects SDL2")
if "amiberry-v8.5.0.tar.gz" not in HASH:
    missing.append("archive hash")
for name in (
    "external/capsimage/LICENCE.txt",
    "external/ImGuiFileDialog/LICENSE",
    "external/floppybridge/src/FloppyBridge.h",
):
    if name not in HASH:
        missing.append(name)
if "--download-whdboot" in LAUNCH or ".zlyme-fetch-ok" in LAUNCH:
    missing.append("the game launcher still downloads WHDLoad")
if "exec amiberry" not in LAUNCH:
    missing.append("the game launcher does not start amiberry")
if "amiberry_whdboot_fetch" not in SETUP or "--download-whdboot" not in HELPER:
    missing.append("Tools does not call the upstream WHDBooter downloader")
if "/storage" in LAUNCH or "/storage" in SETUP:
    missing.append("a launcher writes a hard-coded /storage path")
if missing:
    print("amiberry recipe missing:", ", ".join(missing), file=sys.stderr)
    sys.exit(1)
print("amiberry recipe ok")
