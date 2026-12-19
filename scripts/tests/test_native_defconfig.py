#!/usr/bin/env python3
"""Source checks for the native-only development defconfig.

This does not configure Buildroot, inspect a packed rootfs, or boot a
device. The product defconfig stays the NextUI image.
"""
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
PRODUCT = ROOT / "configs" / "zlyme_my355_defconfig"
NATIVE = ROOT / "configs" / "zlyme_my355_native_defconfig"
POST_BUILD = ROOT / "board" / "my355" / "post-build.sh"
SESSION_MK = ROOT / "package" / "system" / "zlyme-session" / "zlyme-session.mk"
EMU_MK = ROOT / "package" / "system" / "zlyme-emu-paks" / "zlyme-emu-paks.mk"
UI_CONFIG = ROOT / "package" / "system" / "zlyme-ui" / "Config.in"
KEYLIDMON_MK = ROOT / "package" / "system" / "zlyme-keylidmon" / "zlyme-keylidmon.mk"

REQUIRED = (
    "BR2_PACKAGE_ZLYME_UI=y",
    "BR2_PACKAGE_ZLYME_SESSION=y",
    "BR2_PACKAGE_ZLYME_SYSTEMS=y",
    "BR2_PACKAGE_ZLYME_EMU_PAKS=y",
    "BR2_PACKAGE_RMLUI=y",
    "BR2_PACKAGE_SDL3=y",
    "BR2_PACKAGE_SDL3_IMAGE=y",
    "BR2_PACKAGE_ZLYME_INPUT=y",
    "BR2_PACKAGE_INPUTPLUMBER=y",
    "BR2_PACKAGE_ZLYME_KEYLIDMON=y",
    "BR2_PACKAGE_ZLYME_JACKD=y",
    "BR2_PACKAGE_ZLYME_HDMI=y",
    "BR2_PACKAGE_PIPEWIRE=y",
    "BR2_TARGET_TZ_INFO=y",
    "BR2_PACKAGE_ZLYME_ARMHF_RUNTIME=y",
    "BR2_PACKAGE_ZLYME_BOX86=y",
)
FORBIDDEN = (
    "BR2_PACKAGE_NEXTUI=y",
    "BR2_PACKAGE_MINUI_LIST=y",
    "BR2_PACKAGE_MINUI_PRESENTER=y",
    "BR2_PACKAGE_MUSIC_PLAYER=y",
)


def fail(message):
    print("native-defconfig: " + message, file=sys.stderr)
    return 1


def selected(text, symbol):
    return any(line.strip() == symbol for line in text.splitlines())


def main():
    tracked = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "--", "configs/zlyme_my355_native_defconfig"],
        text=True,
    ).strip()
    if tracked != "configs/zlyme_my355_native_defconfig":
        return fail("the native-only development defconfig is not tracked")
    if not NATIVE.is_file():
        return fail("the native-only development defconfig is missing")

    native = NATIVE.read_text()
    product = PRODUCT.read_text()
    if "Native-only development image" not in native:
        return fail("the native-only defconfig does not record its development purpose")
    omitted = {
        "BR2_PACKAGE_NEXTUI=y",
        "BR2_PACKAGE_MINUI_LIST=y",
        "BR2_PACKAGE_MINUI_PRESENTER=y",
        "BR2_PACKAGE_MUSIC_PLAYER=y",
    }
    native_lines = [
        line
        for line in native.splitlines()
        if not line.startswith("# Native-only development image")
        and not line.startswith("# NextUI remains the product frontend")
        and not line.startswith("# NextUI-only Tools packages")
    ]
    product_kept = [line for line in product.splitlines() if line.strip() not in omitted]
    if native_lines != product_kept:
        return fail("the native-only defconfig differs from the product file beyond the four omitted packages")
    if selected(product, "BR2_PACKAGE_NEXTUI=y") is False:
        return fail("the product defconfig no longer selects NextUI")
    for symbol in REQUIRED:
        if not selected(native, symbol):
            return fail("native-only defconfig does not select " + symbol)
        if not selected(product, symbol):
            return fail("product defconfig does not select " + symbol)
    for symbol in FORBIDDEN:
        if selected(native, symbol):
            return fail("native-only defconfig still selects " + symbol)
        if not selected(product, symbol):
            return fail("product defconfig dropped " + symbol)

    ui = UI_CONFIG.read_text()
    for symbol in ("BR2_PACKAGE_RMLUI", "BR2_PACKAGE_SDL3", "BR2_PACKAGE_SDL3_IMAGE"):
        if "select " + symbol not in ui:
            return fail("zlyme-ui does not select " + symbol)

    post = POST_BUILD.read_text()
    if "name=zlyme-ui" not in post:
        return fail("post-build does not write the native frontend marker")
    if "BR2_PACKAGE_NEXTUI" not in post or "BR2_PACKAGE_ZLYME_UI" not in post:
        return fail("post-build does not gate the frontend marker on NextUI and zlyme-ui")

    session = SESSION_MK.read_text()
    if "usr/share/zlyme/pak-log.sh" not in session:
        return fail("zlyme-session does not install the neutral pak-log helper")
    if "usr/share/nextui/paks/Emus" not in EMU_MK.read_text() and "paks/Emus" not in EMU_MK.read_text():
        return fail("zlyme-emu-paks does not install the stock Emus tree")

    keylidmon = KEYLIDMON_MK.read_text()
    if "ifeq ($(BR2_PACKAGE_NEXTUI),y)" not in keylidmon:
        return fail("zlyme-keylidmon does not separate the NextUI and native builds")
    if "ZLYME_KEYLIDMON_LIBS = -lrt" not in keylidmon:
        return fail("native zlyme-keylidmon still requires libmsettings")

    print("native-defconfig ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
