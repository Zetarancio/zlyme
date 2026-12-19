#!/bin/sh
# A package that builds against NextUI must not stay selectable when
# NextUI is off. Buildroot would otherwise compile and install NextUI
# into that image. The keylidmon legacy branch is the guarded exception.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
python3 - "$ROOT" << 'PY'
import sys
from pathlib import Path

root = Path(sys.argv[1]) / "package"
failures = []

def guarded(text):
    kept = []
    depth = 0
    skip = 0
    for line in text.splitlines():
        stripped = line.strip()
        if depth == 0 and stripped == "ifeq ($(BR2_PACKAGE_NEXTUI),y)":
            skip = 1
            depth = 1
            continue
        if depth:
            if stripped.startswith("ifeq ") or stripped.startswith("ifneq "):
                depth += 1
            elif stripped == "endif":
                depth -= 1
                if depth == 0:
                    skip = 0
            continue
        kept.append(line)
    return "\n".join(kept)

for mk in sorted(root.rglob("*.mk")):
    if mk.name == "nextui.mk":
        continue
    visible = guarded(mk.read_text())
    depends = False
    for line in visible.splitlines():
        if "_DEPENDENCIES" not in line or "=" not in line:
            continue
        tokens = line.split("=", 1)[1].split()
        if "nextui" in tokens:
            depends = True
            break
    if not depends:
        continue
    config = mk.with_name("Config.in")
    text = config.read_text() if config.is_file() else ""
    if "depends on BR2_PACKAGE_NEXTUI" not in text and "select BR2_PACKAGE_NEXTUI" not in text:
        failures.append(str(mk.relative_to(root.parent)))

if failures:
    sys.exit("nextui build gate: missing Config.in dependency:\n" + "\n".join(failures))
print("nextui build gate ok")
PY
