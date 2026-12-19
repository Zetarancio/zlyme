#!/usr/bin/env python3
"""Product zone.tab install ownership from tracked recipes and fixtures.

The product image still lets NextUI overwrite the shared zone.tab. A
configuration that does not select NextUI has no other tracked Zlyme
writer of that path. This check does not read a local output tree, a
Buildroot checkout, or a content hash.
"""
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
DEFCONFIG = ROOT / "configs" / "zlyme_my355_defconfig"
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


def main():
    defconfig = DEFCONFIG.read_text()
    if "BR2_TARGET_TZ_INFO=y" not in defconfig:
        return fail("the product defconfig does not select timezone data")
    if "BR2_PACKAGE_NEXTUI=y" not in defconfig:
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
