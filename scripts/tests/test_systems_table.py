#!/usr/bin/env python3
"""The user-guide systems table matches the ROM folders and launchers.

FLASH is a supported system. Its launcher is Ruffle. It is
intentionally absent from emu-paks.txt and emu-defaults.txt because
that launcher does not select a core id. PORTS runs the ROM itself.
The catalog id is port, and there is no port executable. The native
PICO-8 executable is supplied by the user. Moonlight is a Tools pak,
not a ROM system.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
GUIDE = ROOT / "docs/USER_GUIDE.md"
DIRS = ROOT / "package/system/nextui/rom-dirs.txt"
CATALOG = ROOT / "package/system/nextui/emu-paks.txt"
DEFAULTS = ROOT / "package/system/nextui/emu-defaults.txt"
PAKS = ROOT / "package/system/zlyme-emu-paks/paks/Emus"
FLASH_PAKS = ROOT / "package/system/nextui/paks/Emus"

# The catalog uses the upstream core filename. The launcher uses the
# short name, and the recipe installs both.
ALIASES = {
    "PCE": (
        "pce_fast",
        "mednafen_pce_fast",
        "package/emulators/libretro-beetle-pce-fast/libretro-beetle-pce-fast.mk",
    ),
    "VB": (
        "vb",
        "mednafen_vb",
        "package/emulators/libretro-beetle-vb/libretro-beetle-vb.mk",
    ),
}


def fail(msg: str) -> None:
    print(f"systems table: {msg}", file=sys.stderr)
    raise SystemExit(1)


def table_rows(text: str) -> list[str]:
    lines = text.splitlines()
    start = None
    for i, line in enumerate(lines):
        if line.startswith("| System"):
            start = i + 2
            break
    if start is None:
        fail("systems table heading row is missing")
    rows = []
    for line in lines[start:]:
        if not line.startswith("|"):
            break
        rows.append(line)
    if not rows:
        fail("systems table has no rows")
    return rows


def system_name(row: str) -> str:
    parts = row.split("|")
    if len(parts) < 3:
        fail(f"short row: {row}")
    return parts[1].strip()


def folder_name(row: str) -> str:
    parts = row.split("|")
    cell = parts[3]
    start = cell.find("`Roms/")
    end = cell.find("/`", start)
    if start < 0 or end < 0:
        fail(f"folder cell has no Roms path: {row}")
    return cell[start + len("`Roms/") : end]


def tag_of(folder: str) -> str:
    start = folder.rfind("(")
    end = folder.rfind(")")
    if start < 0 or end < start:
        fail(f"folder has no tag: {folder}")
    return folder[start + 1 : end]


def has_token(text: str, token: str) -> bool:
    return re.search(r"(?<![A-Za-z0-9_])" + re.escape(token) + r"(?![A-Za-z0-9_])", text) is not None


def mapping(path: Path) -> dict[str, list[str]]:
    rows = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        fields = line.split()
        if len(fields) < 2:
            fail(f"short association in {path.name}: {line}")
        if fields[0] in rows:
            fail(f"{path.name} lists {fields[0]} twice")
        rows[fields[0]] = fields[1:]
    return rows


def main() -> None:
    rows = table_rows(GUIDE.read_text(encoding="utf-8"))
    names = [system_name(row) for row in rows]
    folded = [name.casefold() for name in names]
    if folded != sorted(folded):
        fail("systems are not in case-insensitive alphabetical order")
    if len(folded) != len(set(folded)):
        fail("a system name is listed twice")
    folders = {folder_name(row) for row in rows}
    listed = {
        line.strip()
        for line in DIRS.read_text(encoding="utf-8").splitlines()
        if line.strip()
    }
    if folders != listed:
        fail(
            "folder set differs from rom-dirs.txt: "
            f"only table {sorted(folders - listed)} "
            f"only rom-dirs {sorted(listed - folders)}"
        )
    tags = {tag_of(folder) for folder in listed}
    if len(tags) != len(listed):
        fail("two ROM folders use the same tag")
    if "MOONLIGHT" in tags:
        fail("Moonlight is a Tools pak, not a ROM system")
    launchers = {path.parent.name.removesuffix(".pak") for path in PAKS.glob("*.pak/launch.sh")}
    launchers.update(
        path.parent.name.removesuffix(".pak") for path in FLASH_PAKS.glob("*.pak/launch.sh")
    )
    if launchers != tags:
        fail(
            "launcher set differs from ROM tags: "
            f"only launchers {sorted(launchers - tags)} "
            f"only ROM tags {sorted(tags - launchers)}"
        )
    catalog = mapping(CATALOG)
    if "FLASH" in catalog:
        fail("FLASH is the Ruffle exception and stays out of emu-paks.txt")
    if set(catalog) != tags - {"FLASH"}:
        fail(
            "emu-paks.txt does not match the ROM tags except FLASH: "
            f"only catalog {sorted(set(catalog) - tags)} "
            f"missing {sorted((tags - {'FLASH'}) - set(catalog))}"
        )
    flash = (FLASH_PAKS / "FLASH.pak" / "launch.sh").read_text(encoding="utf-8")
    if "rufflehandheld" not in flash:
        fail("FLASH launcher does not start Ruffle")
    defaults = mapping(DEFAULTS)
    if "FLASH" in defaults:
        fail("FLASH has no selectable core and stays out of emu-defaults.txt")
    if set(defaults) != tags - {"FLASH"}:
        fail(
            "emu-defaults.txt does not match the ROM tags except FLASH: "
            f"only defaults {sorted(set(defaults) - tags)} "
            f"missing {sorted((tags - {'FLASH'}) - set(defaults))}"
        )
    for tag, fields in catalog.items():
        launch = (PAKS / f"{tag}.pak" / "launch.sh").read_text(encoding="utf-8")
        core = fields[0]
        if tag == "PICO":
            if fields != ["pico8", "bin"] or not has_token(launch, "pico8") or "user-supplied" not in launch:
                fail("PICO-8 must stay the user-supplied pico8 launcher")
            continue
        if tag == "PORTS":
            if fields != ["port", "bin"] or 'bash "$ROM"' not in launch or "zlyme_ports_unbind" not in launch:
                fail("PORTS must run the ROM script and drop its port bind")
            continue
        alias = ALIASES.get(tag)
        if alias:
            short, long, recipe = alias
            text = (ROOT / recipe).read_text(encoding="utf-8")
            if (
                core != long
                or not has_token(launch, short)
                or not has_token(text, short + "_libretro.so")
                or not has_token(text, long + "_libretro.so")
            ):
                fail(f"{tag} catalog {core} is not the installed launcher alias")
            continue
        if not has_token(launch, core):
            fail(f"{tag} catalog {core} is not invoked by its launcher")
    print(f"systems table ok ({len(rows)} rows)")


if __name__ == "__main__":
    main()
