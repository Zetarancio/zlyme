#!/usr/bin/env python3
"""zone.tab install ownership for the product and native-only configs.

The product image still lets NextUI overwrite the shared zone.tab with
the tracked fixture. A native-only configuration does not select NextUI,
so Buildroot timezone data remains the shared owner. This check does not
read a local output tree, a packed rootfs, or a content hash of an
installed image.
"""
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
PRODUCT = ROOT / "configs" / "zlyme_my355_defconfig"
NATIVE = ROOT / "configs" / "zlyme_my355_native_defconfig"
NEXTUI_MK = ROOT / "package" / "system" / "nextui" / "nextui.mk"
ZONE_TAB = ROOT / "package" / "system" / "nextui" / "zlyme" / "zone.tab"
SHARED = "usr/share/zoneinfo/zone.tab"
NEXTUI_COPY = "usr/share/nextui/zone.tab"
FIXTURE = "$(NEXTUI_PKGDIR)/zlyme/zone.tab"


def fail(message):
    print("zone-tab-ownership: " + message, file=sys.stderr)
    return 1


def tracked_files():
    listed = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "-z"], text=False
    )
    return [ROOT / path.decode() for path in listed.split(b"\0") if path]


def selected(text, symbol):
    return any(line.strip() == symbol for line in text.splitlines())


def main():
    product = PRODUCT.read_text()
    if not selected(product, "BR2_TARGET_TZ_INFO=y"):
        return fail("the product defconfig does not select timezone data")
    if not selected(product, "BR2_PACKAGE_NEXTUI=y"):
        return fail("the product defconfig does not select NextUI")
    if not ZONE_TAB.is_file():
        return fail("the NextUI zone.tab fixture is missing")

    recipe = NEXTUI_MK.read_text()
    if FIXTURE not in recipe:
        return fail("nextui.mk does not install the tracked zone.tab fixture")
    if NEXTUI_COPY not in recipe:
        return fail("nextui.mk does not install /usr/share/nextui/zone.tab")
    if SHARED not in recipe:
        return fail("nextui.mk does not install /usr/share/zoneinfo/zone.tab")
    if "tzdata" not in recipe.split("NEXTUI_DEPENDENCIES", 1)[-1].splitlines()[0]:
        return fail("nextui.mk does not install zone.tab after tzdata")

    native_tracked = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "--", "configs/zlyme_my355_native_defconfig"],
        text=True,
    ).strip()
    if native_tracked != "configs/zlyme_my355_native_defconfig":
        return fail("the native-only development defconfig is not tracked")
    native = NATIVE.read_text()
    if not selected(native, "BR2_TARGET_TZ_INFO=y"):
        return fail("the native-only defconfig does not select timezone data")
    if selected(native, "BR2_PACKAGE_NEXTUI=y"):
        return fail("the native-only defconfig still selects NextUI")

    writers = []
    for path in tracked_files():
        if not path.is_file() or path == NEXTUI_MK:
            continue
        relative = path.relative_to(ROOT)
        if relative.parts[0] not in {"package", "board", "configs"}:
            continue
        if path.suffix not in {".mk", ".sh"}:
            continue
        try:
            text = path.read_text()
        except (OSError, UnicodeDecodeError):
            continue
        if SHARED in text:
            writers.append(str(relative))
    if writers:
        return fail("another tracked file writes " + SHARED + ": " + ", ".join(writers))

    print("zone.tab ownership ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
