#!/usr/bin/env python3
"""Before/after sheet for the phone dino textures: pairs rendered by tools/blender/phone_tex_closeup.py (<name>_orig.png, <name>_phone.png).

    python tools/qa/phone_tex_sheet.py IN_DIR OUT.png

Per row: shipped 1024 px | phone 512/256 px | 3x crop of the busiest 160 px window of each, plus the mean / 99th percentile absolute pixel
difference over the part (0-255).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


def busiest(a, w=160):
    g = a.mean(axis=2)
    e = np.abs(np.diff(g, axis=0))[:, :-1] + np.abs(np.diff(g, axis=1))[:-1, :]
    best, at = -1, (0, 0)
    for y in range(0, e.shape[0] - w, 20):
        for x in range(0, e.shape[1] - w, 20):
            s = e[y:y + w, x:x + w].sum()
            if s > best:
                best, at = s, (x, y)
    return at


def main(src, out):
    src = Path(src)
    rows = []
    for o in sorted(src.glob('*_orig.png')):
        p = o.with_name(o.name.replace('_orig', '_phone'))
        a = np.asarray(Image.open(o).convert('RGB')).astype(np.int32)
        b = np.asarray(Image.open(p).convert('RGB')).astype(np.int32)
        bg = (np.abs(a - a[0, 0]).sum(axis=2) > 6)
        d = np.abs(a - b).max(axis=2)[bg]
        x, y = busiest(a)
        crop = lambda im: im.crop((x, y, x + 160, y + 160)).resize((480, 480), Image.NEAREST)
        rows.append((o.name[:-9], Image.open(o).convert('RGB'), Image.open(p).convert('RGB'), crop(Image.open(o).convert('RGB')),
                     crop(Image.open(p).convert('RGB')), float(d.mean()), float(np.percentile(d, 99))))
    W, H, T = 360 * 2 + 240 * 2 + 50, 360, 34
    sheet = Image.new('RGB', (W, T + len(rows) * (H + T)), (24, 24, 30))
    dr = ImageDraw.Draw(sheet)
    dr.text((10, 10), 'shipped 1024 px  |  phone 512 (body/head) / 256 (other parts)  |  3x crop shipped  |  3x crop phone', fill=(230, 230, 230))
    for i, (name, a, b, ca, cb, mean, p99) in enumerate(rows):
        y0 = T + i * (H + T)
        dr.text((10, y0 + 8), f'{name}: mean |diff| {mean:.2f} / 255, 99th pct {p99:.0f} / 255', fill=(255, 220, 120))
        sheet.paste(a.resize((360, 360)), (0, y0 + T))
        sheet.paste(b.resize((360, 360)), (370, y0 + T))
        sheet.paste(ca.resize((240, 240)), (740, y0 + T))
        sheet.paste(cb.resize((240, 240)), (990, y0 + T))
        print(f'{name}: mean {mean:.2f}, p99 {p99:.0f}')
    sheet.save(out)
    print('wrote', out)


if __name__ == '__main__':
    main(*sys.argv[1:3])
