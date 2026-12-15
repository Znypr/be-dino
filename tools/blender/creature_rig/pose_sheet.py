#!/usr/bin/env python3
"""Pose review sheet for the creature rig pipeline: square tiles, 2 columns, a label bar on each (owner rule: no wide strips).

    python tools/blender/creature_rig/pose_sheet.py <out.jpg> "Label=path" ["Label=path" ...]

Renders are square; a reference picture is fitted whole on a light tile."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

TILE = 620
BAR = 52
GAP = 10


def font(size):
    for name in ("arialbd.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def tile(label, path):
    im = Image.open(path).convert("RGB")
    im.thumbnail((TILE, TILE), Image.LANCZOS)
    t = Image.new("RGB", (TILE, TILE + BAR), (238, 238, 238))
    t.paste(im, ((TILE - im.width) // 2, BAR + (TILE - im.height) // 2))
    d = ImageDraw.Draw(t)
    d.rectangle([0, 0, TILE, BAR], fill=(20, 20, 20))
    d.text((14, 11), label, fill=(255, 255, 255), font=font(28))
    return t


def main():
    out = Path(sys.argv[1])
    tiles = [tile(*a.split("=", 1)) for a in sys.argv[2:]]
    cols = 2
    rows = (len(tiles) + cols - 1) // cols
    w, h = tiles[0].size
    sheet = Image.new("RGB", (cols * w + (cols - 1) * GAP, rows * h + (rows - 1) * GAP), (60, 60, 60))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * (w + GAP), (i // cols) * (h + GAP)))
    sheet.save(out, quality=90)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
