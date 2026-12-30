#!/usr/bin/env python3
"""Tile a directory of captures into labelled contact sheets."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

COLUMNS, ROWS, SCALE, LABEL = 3, 4, 0.625, 18


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: contact-sheet.py CAPTURE_DIR OUTPUT_PREFIX")
    files = sorted(Path(sys.argv[1]).glob("*.png"))
    if not files:
        sys.exit("contact-sheet: no captures")
    width, height = (int(n * SCALE) for n in Image.open(files[0]).size)
    per_page = COLUMNS * ROWS
    for page in range(0, len(files), per_page):
        sheet = Image.new("RGB", (COLUMNS * width, ROWS * (height + LABEL)), (40, 40, 40))
        draw = ImageDraw.Draw(sheet)
        for i, path in enumerate(files[page:page + per_page]):
            x, y = i % COLUMNS * width, i // COLUMNS * (height + LABEL)
            draw.text((x + 4, y + 3), path.stem, fill=(255, 255, 255))
            sheet.paste(Image.open(path).convert("RGB").resize((width, height), Image.LANCZOS), (x, y + LABEL))
        name = "%s-%d.png" % (sys.argv[2], page // per_page + 1)
        sheet.save(name)
        print(name)


if __name__ == "__main__":
    main()
