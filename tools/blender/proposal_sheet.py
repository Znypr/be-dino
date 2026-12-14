#!/usr/bin/env python3
"""Dino models redo, Stage 1 proposals: phone-readable sheets (owner 2026-12-14: "Avoid creating sheets like this with that
dimensions, hard to read on phone or pc").

Rule: no wide strips. One TILE per model option (about 760 px wide), a big label bar on top (30 px bold + 20 px sub line), the two
angles (3/4 front, side) stacked under it. Tiles go into an overview grid of 2 columns (3 for 5-6 options, near square), and every
tile is also saved on its own as <out stem>-<n>-<slug>.jpg so each option can be opened full size.

Captures are Studio MCP screenshots (891 x 436) with one dino centred; CROP keeps the dino and a little ground.

    python tools/blender/proposal_sheet.py <out.jpg> "Label: sub line=<3/4 capture>|<side capture>[|<real dino picture>]" ["..." ...]

Any number of paths; one from build/dino-models-v2/refs/ is the real dino picture (owner 2026-12-14 rule: current, new and real side
by side), fitted whole, not cropped.
Never put "=" in a label (it splits label from paths).
"""
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

CROP = (255, 85, 655, 335)  # x0, y0, x1, y1 in the 891 x 436 capture
TILE_W = 760
HEAD = 78
GAP = 12
COLS = 2
BG = (24, 24, 24)


def font(size, bold=True):
    for name in (("arialbd.ttf", "arial.ttf") if bold else ("arial.ttf",)):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def view_name(path, j):
    # owner 2026-12-14: "always show me current model, new model, and the image of the real dino" - a picture from refs/ is the real
    # paleoart picture, shown whole (fit, not cropped); render names say the view (-side, -head = straight from the front)
    p = str(path).replace("\\", "/")
    if "/refs/" in p:
        return "real dino"
    if p.endswith("-side.png") or p.endswith("-side.jpg"):
        return "side"
    if p.endswith("-head.png"):
        return "front"
    stem = p.rsplit("/", 1)[-1].rsplit(".", 1)[0]
    if "-opt-" in stem:  # <species>-opt-B.jpg = one Cube3D option, labelled by its letter
        return "option " + stem.rsplit("-opt-", 1)[1]
    return ("3/4 front", "side")[j] if j < 2 else "view %d" % (j + 1)


def make_tile(label, paths):
    cw, ch = CROP[2] - CROP[0], CROP[3] - CROP[1]
    view_h = round(ch * TILE_W / cw)
    tile = Image.new("RGB", (TILE_W, HEAD + len(paths) * (view_h + 4)), BG)
    draw = ImageDraw.Draw(tile)
    for j, path in enumerate(paths):
        name = view_name(path, j)
        im = Image.open(path).convert("RGB")
        if name == "real dino":
            im.thumbnail((TILE_W, view_h), Image.LANCZOS)
            view = Image.new("RGB", (TILE_W, view_h), (245, 245, 245))
            view.paste(im, ((TILE_W - im.width) // 2, (view_h - im.height) // 2))
        else:
            if im.size != (891, 436):
                im = im.resize((891, 436))
            view = im.crop(CROP).resize((TILE_W, view_h), Image.LANCZOS)
        y = HEAD + j * (view_h + 4)
        tile.paste(view, (0, y))
        draw.rectangle([0, y, 130, y + 30], fill=(0, 0, 0))
        draw.text((8, y + 4), name, fill=(255, 255, 255), font=font(20))
    title, _, sub = label.partition(": ")
    draw.text((14, 8), title, fill=(255, 255, 255), font=font(34))
    if sub:
        draw.text((14, 48), sub, fill=(205, 205, 205), font=font(21, bold=False))
    return tile


def main():
    out = Path(sys.argv[1])
    tiles = []
    for n, arg in enumerate(sys.argv[2:], 1):
        label, paths = arg.split("=", 1)
        tile = make_tile(label, paths.split("|"))
        slug = re.sub(r"[^a-z0-9]+", "-", label.split(": ")[0].lower()).strip("-")
        single = out.with_name("%s-%d-%s.jpg" % (out.stem, n, slug))
        tile.save(single, quality=90)
        tiles.append(tile)
        print("wrote", single, tile.size)
    cols = min(3 if len(tiles) > 4 else COLS, len(tiles))  # 5-6 options: 3 columns keeps the grid near square
    rows = (len(tiles) + cols - 1) // cols
    tw, th = tiles[0].size
    sheet = Image.new("RGB", (cols * tw + (cols - 1) * GAP, rows * th + (rows - 1) * GAP), (60, 60, 60))
    for i, tile in enumerate(tiles):
        sheet.paste(tile, ((i % cols) * (tw + GAP), (i // cols) * (th + GAP)))
    sheet.save(out, quality=88)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
