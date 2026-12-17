#!/usr/bin/env python3
"""Owner review sheet: big labelled tiles in a square-ish grid (owner 2026-12-14: no wide strips, at most 3 columns, big tiles, big labels).

    python tools/review_sheet.py --out build/x/sheet.png --title "Jungle palette" --cols 2 a.png "TODAY" b.png "NEW" [c.png "PHOTO" ...]

Each tile is scaled to --tile px wide (default 700) keeping its aspect; a label bar sits above each tile, the title above all.
"""
from pathlib import Path
import argparse
import sys

from PIL import Image, ImageDraw, ImageFont


def font(size):
    for name in ('arialbd.ttf', 'arial.ttf', 'DejaVuSans-Bold.ttf'):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def fitted(d, text, size, width):
    """The biggest font up to `size` that fits `text` into `width` pixels (labels never run off the tile)."""
    while size > 14:
        f = font(size)
        if d.textlength(text, font=f) <= width:
            return f
        size -= 2
    return font(size)


def build(items, cols, tile, title):
    imgs = []
    for path, label in items:
        im = Image.open(path).convert('RGB')
        h = round(im.height * tile / im.width)
        imgs.append((im.resize((tile, h), Image.LANCZOS), label))
    cols = max(1, min(3, cols))
    rows = (len(imgs) + cols - 1) // cols
    pad, bar = 16, 64
    head = 90 if title else 0
    row_h = [max(im.height for im, _ in imgs[r * cols:(r + 1) * cols]) for r in range(rows)]
    W = pad + cols * (tile + pad)
    H = head + pad + sum(h + bar + pad for h in row_h)
    sheet = Image.new('RGB', (W, H), (24, 26, 30))
    d = ImageDraw.Draw(sheet)
    if title:
        d.text((pad, 22), title, fill=(255, 255, 255), font=fitted(d, title, 46, W - 2 * pad))
    y = head + pad
    for r in range(rows):
        for c in range(cols):
            i = r * cols + c
            if i >= len(imgs):
                break
            im, label = imgs[i]
            x = pad + c * (tile + pad)
            d.rectangle([x, y, x + tile, y + bar - 6], fill=(46, 50, 58))
            d.text((x + 14, y + 10), label, fill=(255, 236, 140), font=fitted(d, label, 38, tile - 28))
            sheet.paste(im, (x, y + bar))
        y += row_h[r] + bar + pad
    return sheet


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', required=True)
    ap.add_argument('--cols', type=int, default=2)
    ap.add_argument('--tile', type=int, default=700)
    ap.add_argument('--title', default='')
    ap.add_argument('pairs', nargs='+', help='image label image label ...')
    a = ap.parse_args(argv)
    if len(a.pairs) % 2:
        sys.exit('give image / label pairs')
    items = list(zip(a.pairs[0::2], a.pairs[1::2]))
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    build(items, a.cols, a.tile, a.title).save(out)
    print('wrote', out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
