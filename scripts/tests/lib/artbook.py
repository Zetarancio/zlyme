#!/usr/bin/env python3
"""Writes the ArtBook of an image with blank pictures: artbook_fixture.py ROOT DEST."""
import re
import shutil
import struct
import sys
import zlib
from pathlib import Path

root, dest = map(Path, sys.argv[1:])


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


rows = b"".join(b"\x00" + bytes(4 * 640) for _ in range(480))
picture = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 640, 480, 8, 6, 0, 0, 0)) +
           chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
(dest / "system").mkdir(parents=True)
(dest / "ambient").mkdir()
shutil.copy(root / "package/system/zlyme-artbook/NOTICE.md", dest / "NOTICE.md")
for line in (root / "package/system/zlyme-systems/rom-dirs.txt").read_text().splitlines():
    if line.strip() and not line.startswith("#"):
        tag = re.search(r"\(([^)]+)\)$", line.strip()).group(1)
        (dest / "system" / ("(%s).png" % tag)).write_bytes(picture)
        (dest / "ambient" / ("(%s).png" % tag)).write_bytes(picture)

(dest / "tools").mkdir()
for pak in (root / "package/system/zlyme-session/paks/Tools").glob("*.pak"):
    if pak.is_dir():
        (dest / "tools" / (pak.stem + ".png")).write_bytes(picture)
