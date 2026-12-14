#!/usr/bin/env python3
"""Dino models redo: stack Studio gate captures into one labelled sheet (JPEG) for docs/evidence.

    python tools/blender/gate_sheet.py <out.jpg> "label=path/to/capture.jpg" ["label=..." ...]

Each capture becomes a row with its label on a dark bar above it; rows are scaled to the same width (891 px, the Studio MCP capture width).
"""
import sys

from PIL import Image, ImageDraw, ImageFont

WIDTH = 891
BAR = 30


def main():
    out, items = sys.argv[1], sys.argv[2:]
    rows = []
    for item in items:
        label, path = item.split("=", 1)
        im = Image.open(path).convert("RGB")
        im = im.resize((WIDTH, round(im.height * WIDTH / im.width)))
        rows.append((label, im))
    sheet = Image.new("RGB", (WIDTH, sum(BAR + im.height for _, im in rows)), (24, 24, 24))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arial.ttf", 18)
    except OSError:
        font = ImageFont.load_default()
    y = 0
    for label, im in rows:
        draw.text((10, y + 5), label, fill=(240, 240, 240), font=font)
        sheet.paste(im, (0, y + BAR))
        y += BAR + im.height
    sheet.save(out, quality=85)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
