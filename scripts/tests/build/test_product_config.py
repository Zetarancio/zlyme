#!/usr/bin/env python3
"""The product defconfig selects one frontend, and NextUI is not in the tree.

This reads source files. It does not configure Buildroot or inspect an image.
"""
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
REQUIRED = (
    "ZLYME_UI", "ZLYME_SESSION", "ZLYME_SYSTEMS", "ZLYME_EMU_PAKS", "ZLYME_MIGRATE_45",
    "ZCRAPEGOAT", "MOONLIGHT", "MUSIC_PLAYER", "PORTMASTER", "VTREE",
    "RMLUI", "SDL3", "SDL3_IMAGE", "ZLYME_INPUT", "INPUTPLUMBER", "ZLYME_KEYLIDMON",
    "ZLYME_JACKD", "ZLYME_HDMI", "PIPEWIRE", "ZLYME_ARMHF_RUNTIME", "ZLYME_BOX86",
)
# A program, library, or path of the retired frontend that code could still use.
RETIRED = re.compile(
    r"BR2_PACKAGE_(NEXTUI|MINUI)|package/system/(nextui|minui)|/usr/share/(nextui|minui)"
    r"|\b(nextui|minui|settings|show)\.elf|-lmsettings|(nextui|minui)-session"
    r"|ZLYME_(COEXIST|SESSION_FRONTEND|FRONTEND_MARKER)|zlyme_(legacy|selected)_frontend")
# The image check names what must be absent. Provenance records keep history.
ALLOWED = re.compile(
    r"^board/my355/assert-input-rootfs\.sh$|(PROVENANCE|LICENSE|NOTICE|CREDITS)$|^package/system/zcrapegoat/src/")
# Only the classified migration, legacy-level fallback and backup/update
# compatibility owners may refer to the older frontend's state.
OLD_STATE = re.compile(r"\.config/nextui|nextui/(shared|my355)")
READERS = {
    "package/system/zlyme-migrate-45/zlyme-migrate-45", "board/my355/post-update.sh",
    "board/my355/fsoverlay/usr/sbin/zlyme-audio", "board/my355/fsoverlay/usr/sbin/zlyme-config-backup",
}


def main():
    failures = []
    config = (ROOT / "configs/zlyme_my355_defconfig").read_text().splitlines()
    failures += ["the defconfig does not select " + name for name in REQUIRED
                 if "BR2_PACKAGE_%s=y" % name not in config]
    if "BR2_TARGET_TZ_INFO=y" not in config:
        failures.append("the defconfig does not select time zone data")
    # Check tracked names too: a retired package or coexistence config must
    # not return merely because its files no longer mention the old name.
    tracked = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--", "package", "configs", "scripts/tests"]
    ).decode().split("\0")
    for name in filter(None, tracked):
        if re.search(r"^package/system/(?:nextui|minui|minarch|apostrophe|libmsettings)(?:/|$)", name):
            failures.append("retired package: " + name)
        if re.search(r"^configs/.*coexist.*_defconfig$", name):
            failures.append("retired coexistence configuration: " + name)
        if re.search(r"^scripts/tests/(?:[^/]+/)*test_(?:nextui|minui|minarch|coexist)(?:[_.]|$)", name):
            failures.append("retired frontend suite: " + name)
    listed = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--", "package", "board", "configs",
         "Config.in", "external.mk", "build.sh", ".github", "scripts/device"])
    for name in filter(None, listed.decode().split("\0")):
        path = ROOT / name
        if path.is_symlink() or not path.is_file():
            continue
        text = path.read_bytes().decode("utf-8", "replace")
        if not ALLOWED.search(name):
            found = RETIRED.search(text)
            if found:
                failures.append("%s names %s" % (name, found.group(0)))
        if OLD_STATE.search(text) and name not in READERS and not name.endswith("PROVENANCE"):
            failures.append(name + " uses the older frontend's state")
    for line in failures:
        print("product-config: " + line, file=sys.stderr)
    if not failures:
        print("product config ok")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
