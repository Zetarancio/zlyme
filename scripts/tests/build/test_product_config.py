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


# Tests may mention retired artifacts to prove absence, or create inert
# substitutes that must never execute. Match dependency names, not the word
# NextUI: migration state and attribution remain valid test inputs.
TEST_RETIRED = re.compile(
    RETIRED.pattern
    + r"|\bpackage/system/(?:minarch|apostrophe|libmsettings)"
    + r"|\busr/share/(?:nextui|minui)"
    + r"|\b(?:minui-list|minui-presenter|S28minui|libmsettings\.so|(?:minarch|nextval)(?:\\)?\.elf)\b"
)
# Exempt only the classified lines, not entire suites. A new dependency in
# one of these same files must still fail.
TEST_ABSENCE_LINES = {
    # Synthetic retired files must make the packed-rootfs check refuse.
    "scripts/tests/build/test_packed_rootfs.sh": {
        "for path in usr/bin/nextui.elf usr/bin/settings.elf usr/bin/show.elf usr/bin/minui-list \\",
        "usr/lib/libmsettings.so usr/sbin/nextui-session etc/init.d/S28minui usr/share/nextui/res/font1.ttf; do",
        "rm -rf \"$work/tree/usr/share/nextui\"",
    },
    # Read the exact shipped stock PAK bytes as inert migration inputs.
    # Neither the historical launcher nor any retired frontend is executed.
    "scripts/tests/storage/test_usb_transfer.sh": {
        "git -C \"$ROOT\" show \"1ce2f56af1ec91a1087a01b23f741464fc6c34f6:package/system/nextui/paks/Tools/USB File Transfer.pak/launch.sh\" > \"$old/launch.sh\"",
        "git -C \"$ROOT\" show \"1ce2f56af1ec91a1087a01b23f741464fc6c34f6:package/system/nextui/paks/Tools/USB File Transfer.pak/LICENSE\" > \"$old/LICENSE\"",
    },
    # Historical closed-plan links are not source dependencies.
    "scripts/tests/docs/test_links.py": {
        "CLOSED_PATHS = (\"package/system/nextui/\", \"scripts/tests/\")",
    },
    # Assert obsolete package paths are absent.
    "scripts/tests/emulation/test_amiberry.py": {
        "\"package/system/nextui/zlyme/amiberry-whdboot.sh\",",
    },
    # Fake show.elf must never be invoked.
    "scripts/tests/session/test_launch_errors.sh": {
        "cat > \"$card/.config/zlyme/bin/show.elf\" << EOF",
        "chmod 0755 \"$card/.config/zlyme/bin/show.elf\"",
        "[ ! -e \"$work/show-called\" ] || fail \"the native session invoked show.elf\"",
        "[ ! -e \"$work/show-called\" ] || fail \"a failed native pak invoked show.elf\"",
    },
    # Assert the retired list helper is not invoked.
    "scripts/tests/frontend/test_overlays_page.sh": {
        "# Native Overlays uses zlyme-overlays, not minui-list or minui-presenter.",
        "grep -R minui-list \"$work/features-overlays.err\" && fail \"native Overlays invoked minui-list\"",
    },
    # Assert the native binary and launcher have no retired dependency.
    "scripts/tests/tools/test_moonlight.sh": {
        "if strings \"$work/zlyme-moonlight-ui\" | grep -Eq 'nextval\\.elf|minuisettings\\.txt|/usr/share/nextui|apostrophe|\\.userdata'; then",
        "# 3. Launcher routing: native session uses zlyme-moonlight-ui without font1.ttf or show.elf.",
    },
    # Assert independent packaging and a never-invoked fake show.elf.
    "scripts/tests/tools/test_music_package.sh": {
        "if grep -q 'BR2_PACKAGE_NEXTUI' \"$ROOT/package/system/music-player/Config.in\"; then",
        "fail \"Config.in still depends on BR2_PACKAGE_NEXTUI\"",
        "grep -Eq '(NEXTUI_ROOT|NEXTUI_DIR|libmsettings|-lmsettings|\\bnextui\\b)'; then",
        "# 4. Launcher contract: native session must not invoke show.elf when binary missing.",
        "cat > \"$work/bin/show.elf\" << EOF",
        "chmod +x \"$work/bin/show.elf\"",
        "[ ! -e \"$work/show.log\" ] || fail \"native session invoked show.elf on missing Music Player\"",
    },
    # Assert the native binary and launcher have no retired dependency.
    "scripts/tests/tools/test_zcrapegoat_ui.sh": {
        "if grep -q '/usr/share/nextui/res/font1\\.ttf' \\",
        "if strings \"$work/zcrapegoat\" | grep -Eq 'nextval\\.elf|minuisettings\\.txt|/usr/share/nextui|apostrophe'; then",
    },
}


def test_dependency_failures(name, source):
    allowed = TEST_ABSENCE_LINES.get(name, ())
    failures = []
    for number, line in enumerate(source.splitlines(), 1):
        found = TEST_RETIRED.search(line)
        if found and line.strip() not in allowed:
            failures.append("%s:%d names retired test dependency %s" %
                            (name, number, found.group(0)))
    return failures


def check_dependency_guard():
    # Exercise the same scanner used on the tracked tree. These mutations
    # have ordinary suite names; the retired-suite filename check misses them.
    ordinary = "scripts/tests/frontend/test_library.sh"
    for dependency in (
        'cc "$ROOT/package/system/nextui/example.c"',
        'cc "$ROOT/package/system/minarch/example.c"',
        '"$target/usr/bin/nextui.elf"',
        "cc -lmsettings fixture.c",
        "minui-list",
    ):
        if not test_dependency_failures(ordinary, dependency):
            return ["test dependency guard accepted " + dependency]
    migration = 'mkdir -p "$card/.config/nextui/my355"'
    if test_dependency_failures("scripts/tests/config/test_migration.sh", migration):
        return ["test dependency guard rejected migration state"]
    historical = "scripts/tests/docs/test_links.py"
    absence = 'CLOSED_PATHS = ("package/system/nextui/", "scripts/tests/")'
    if test_dependency_failures(historical, absence):
        return ["test dependency guard rejected a classified historical path"]
    if not test_dependency_failures(historical, absence + "\n" + dependency):
        return ["test dependency guard accepted a new dependency in a classified suite"]
    if not test_dependency_failures(ordinary, absence):
        return ["test dependency guard allowed a historical exception in an ordinary suite"]
    usb = "scripts/tests/storage/test_usb_transfer.sh"
    fixture = "git -C \"$ROOT\" show \"1ce2f56af1ec91a1087a01b23f741464fc6c34f6:package/system/nextui/paks/Tools/USB File Transfer.pak/launch.sh\" > \"$old/launch.sh\""
    if test_dependency_failures(usb, fixture):
        return ["test dependency guard rejected the pinned USB migration fixture"]
    if not test_dependency_failures(usb, fixture + "\n" + '"$target/usr/bin/nextui.elf"'):
        return ["test dependency guard allowed a new USB test dependency"]
    if not test_dependency_failures(ordinary, fixture):
        return ["test dependency guard allowed the USB exception in another suite"]
    return []


def main():
    failures = check_dependency_guard()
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
        if name.startswith("scripts/tests/") and name != "scripts/tests/build/test_product_config.py":
            path = ROOT / name
            if path.is_symlink():
                failures += test_dependency_failures(name, str(path.readlink()))
            elif path.is_file():
                failures += test_dependency_failures(name, path.read_bytes().decode("utf-8", "replace"))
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
