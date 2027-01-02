#!/usr/bin/env python3
"""Prove the pinned PPSSPP loads controls.ini, not ppsspp.ini, for buttons."""
import os
import re
import sys
import subprocess
import tempfile
from pathlib import Path
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
MK = os.path.join(ROOT, "package/emulators/ppsspp/ppsspp.mk")
version = None
with open(MK, encoding="utf-8") as fh:
    for line in fh:
        if line.startswith("PPSSPP_VERSION = "):
            version = line.split("=", 1)[1].strip()
            break
if version != "v2.0":
    sys.exit(f"ppsspp pin is {version}, expected v2.0")
# Review the immutable commit behind the release tag.
commit = "30ac244e064748164c2ea4a135a597761aa1ab63"


def load(rel):
    url = (
        "https://raw.githubusercontent.com/hrydgard/ppsspp/"
        + commit
        + "/"
        + rel
    )
    with urllib.request.urlopen(url, timeout=30) as resp:
        return resp.read().decode("utf-8")


config = load("Core/Config.cpp")
keymap = load("Core/KeyMap.cpp")
sdl = load("SDL/SDLJoystick.cpp")
if 'controls.ini' not in config or "LoadStandardControllerIni" not in config:
    sys.exit("controller settings are not loaded from controls.ini")
if "KeyMap::LoadFromIni" not in config:
    sys.exit("the controller ini is not passed to KeyMap")
if 'file.HasSection("ControlMapping")' not in keymap:
    sys.exit("LoadFromIni does not read ControlMapping")
if "confirmWithCross ? CTRL_CROSS : CTRL_CIRCLE" not in keymap:
    sys.exit("menu confirm does not follow the Cross preference")
if "confirmWithCross ? CTRL_CIRCLE : CTRL_CROSS" not in keymap:
    sys.exit("menu cancel does not follow the Cross preference")
if not re.search(
    r"ConfigSetting\(\"ButtonPreference\".*PSP_SYSTEMPARAM_BUTTON_CROSS",
    config,
):
    sys.exit("ButtonPreference does not default to Cross")
pairs = {
    "SDL_GAMEPAD_BUTTON_SOUTH": "NKCODE_BUTTON_2",
    "SDL_GAMEPAD_BUTTON_EAST": "NKCODE_BUTTON_3",
    "SDL_GAMEPAD_BUTTON_WEST": "NKCODE_BUTTON_4",
    "SDL_GAMEPAD_BUTTON_NORTH": "NKCODE_BUTTON_1",
}
for button, code in pairs.items():
    if not re.search(rf"case {button}:\s*return {code};", sdl):
        sys.exit(f"{button} does not return {code}")
print("ppsspp controls.ini contract ok")

# Verify the local SDL3 corrections apply to the actual tagged source.
# This is a source contract, not a graphics execution test.
display_patch = Path(MK).with_name("0001-sdl3-restore-kmsdrm-vulkan-display.patch")
release_patch = Path(MK).with_name("0002-sdl3-release-kmsdrm-window-on-backend-failure.patch")
with tempfile.TemporaryDirectory() as tmp:
    sdl_dir = Path(tmp) / "SDL"
    sdl_dir.mkdir()
    util = sdl_dir / "SDLUtil.cpp"
    main = sdl_dir / "SDLMain.cpp"
    util.write_text(load("SDL/SDLUtil.cpp"), encoding="utf-8")
    main.write_text(load("SDL/SDLMain.cpp"), encoding="utf-8")
    subprocess.run(["patch", "--batch", "--forward", "-p1", "-i", str(display_patch)], cwd=tmp, check=True)
    subprocess.run(["patch", "--batch", "--forward", "-p1", "-i", str(release_patch)], cwd=tmp, check=True)
    patched = util.read_text(encoding="utf-8")
    if not re.search(r'#if defined\(VK_USE_PLATFORM_DISPLAY_KHR\).*?SDL_GetCurrentVideoDriver\(\).*?"kmsdrm".*?WINDOWSYSTEM_DISPLAY.*?return true;', patched, re.S):
        sys.exit("SDL3 KMSDRM direct-display branch missing")
    released = main.read_text(encoding="utf-8")
    if released.count("SDL_DestroyWindow(window);") < 3:
        sys.exit("failed KMSDRM window is not released before backend fallback")
path_util = load("Core/Util/PathUtil.cpp")
if 'getenv("XDG_CONFIG_HOME")' not in path_util or 'return Path(config) / "ppsspp";' not in path_util:
    sys.exit("default Linux memory stick path changed")
cmdline = load("Core/CmdLine.cpp")
if not all('"' + flag + '"' in cmdline for flag in ("fullscreen", "dpi")):
    sys.exit("PSP PAK launch arguments changed")
print("ppsspp SDL3 direct-display patch and memory-stick source contracts ok")
