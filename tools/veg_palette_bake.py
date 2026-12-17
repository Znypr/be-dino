#!/usr/bin/env python3
"""Biome palette texture variants for the vegetation kit (owner 2026-12-14: "a color palette for each biome, and more variance for the
vegetation, that not every tree has the same color ... can reuse same models, so on phone it still runs fast"; "jungle still has unfitting
colors").

A generated kit mesh is a textured MeshPart: MeshPart.Color does nothing on it and a game script may not set SurfaceAppearance maps, but it may
set MeshPart.TextureID. So each mesh keeps ONE mesh and gets a few leaf-recoloured copies of its own texture, one per palette colour; the game
picks a copy per plant (VegPalette). Only the LEAF pixels change (green hues): bark, flowers, berries, mushrooms and vines keep their colour.

Leaf pixels: hue 55-175 degrees with saturation > .18 (soft edge), recoloured to the palette colour while keeping their own light and shade
(value relative to the mean leaf value), so the mean leaf colour = the palette colour.

    python tools/veg_palette_bake.py --biome jungle --size 512 --variants 3 IN.png OUT_DIR [more IN.png ...]
writes OUT_DIR/<stem>_<biome>_<n>.png per input (n = 1 .. variants, palette order) and OUT_DIR/<stem>_<biome>_sheet.png (original + variants).
The palettes are read from src/shared/VegPalette.luau (one source of truth).
"""
from pathlib import Path
import argparse
import colorsys  # noqa: F401  (documents the hue convention used below)
import re
import sys

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
HUE_LO, HUE_HI, SAT_MIN, SOFT = 55 / 360, 175 / 360, .18, .08


def palettes():
    src = (ROOT / 'src/shared/VegPalette.luau').read_text(encoding='utf-8')
    out = {}
    for m in re.finditer(r'^\s+(\w+) = \{leaves = \{(.*?)\},\s*bark = (\{.*?\})\}\}', src, re.M | re.S):
        rgb = lambda s: [tuple(int(v) for v in t) for t in re.findall(r'\{(\d+), (\d+), (\d+)\}', s)]  # noqa: E731
        out[m.group(1)] = {'leaves': rgb(m.group(2)), 'bark': rgb(m.group(3))}
    if not out:
        sys.exit('no palettes found in VegPalette.luau')
    return out


# bark: warm browns (hue 8-48 deg), not too saturated or bright (keeps red berries, pink/orange flowers and light highlights out)
BARK_LO, BARK_HI, BARK_SAT, BARK_VMAX = 8 / 360, 48 / 360, (.15, .75), .9


def bark_mask(a, leaf):
    h, s, v = rgb_to_hsv(a)
    edge = np.minimum(np.clip((h - BARK_LO) / SOFT + 1, 0, 1), np.clip((BARK_HI - h) / SOFT + 1, 0, 1))
    sat = np.clip((s - BARK_SAT[0]) / SOFT + 1, 0, 1) * np.clip((BARK_SAT[1] - s) / SOFT + 1, 0, 1)
    return edge * sat * (v > .08) * (v < BARK_VMAX) * (1 - leaf)


def rgb_to_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx, mn = a.max(-1), a.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    nz = d > 1e-6
    rm = nz & (mx == r)
    gm = nz & (mx == g) & ~rm
    bm = nz & ~rm & ~gm
    h[rm] = ((g - b)[rm] / d[rm]) % 6
    h[gm] = (b - r)[gm] / d[gm] + 2
    h[bm] = (r - g)[bm] / d[bm] + 4
    h /= 6
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0)
    return h, s, mx


def leaf_mask(a):
    h, s, v = rgb_to_hsv(a)
    edge = np.minimum(np.clip((h - HUE_LO) / SOFT + 1, 0, 1), np.clip((HUE_HI - h) / SOFT + 1, 0, 1))
    return edge * np.clip((s - SAT_MIN) / SOFT + 1, 0, 1) * (v > .06)


def recolour(a, mask, colour):
    lum = a @ np.array([.299, .587, .114])
    w = mask > .5
    mean = lum[w].mean() if w.any() else lum.mean()
    target = np.array(colour, dtype=np.float64) / 255
    shade = np.clip(lum / max(mean, 1e-3), 0, 2.2)[..., None]
    new = np.clip(target * shade, 0, 1)
    return a * (1 - mask[..., None]) + new * mask[..., None]


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('--biome', required=True)
    ap.add_argument('--size', type=int, default=512)
    ap.add_argument('--variants', type=int, default=3)
    ap.add_argument('--bark', action='store_true', help='also recolour bark (trees only: on small plants warm pixels are flowers)')
    ap.add_argument('inputs', nargs='+')
    a = ap.parse_args(argv)
    *ins, out_dir = a.inputs
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    full = palettes()[a.biome]
    pal = full['leaves'][:a.variants]
    # bark targets are absolute colours only where the palette says so (dark-ish entries); near-white entries are old-style tints: skip
    barks = [c for c in full['bark'] if max(c) < 200] if a.bark else []
    for p in ins:
        p = Path(p)
        img = Image.open(p).convert('RGB').resize((a.size, a.size), Image.LANCZOS)
        arr = np.asarray(img, dtype=np.float64) / 255
        mask = leaf_mask(arr)
        bmask = bark_mask(arr, mask) if barks else None
        tiles = [img]
        stem = p.parent.name if p.stem.startswith('texture') else p.stem
        for n, colour in enumerate(pal, 1):
            out_arr = recolour(arr, mask, colour)
            if barks:
                # bark index walks the bark list at a different stride than the leaves, so leaf/bark pairs differ per variant
                out_arr = recolour(out_arr, bmask, barks[(n * 5) % len(barks)])
            v = Image.fromarray((out_arr * 255 + .5).astype(np.uint8))
            v.save(out / f'{stem}_{a.biome}_{n}.png')
            tiles.append(v)
        sheet = Image.new('RGB', (a.size * len(tiles), a.size))
        for i, t in enumerate(tiles):
            sheet.paste(t, (i * a.size, 0))
        sheet.save(out / f'{stem}_{a.biome}_sheet.png')
        print(f'{p} -> {len(pal)} variants, leaf share {100 * (mask > .5).mean():.0f}%')
    return 0


if __name__ == '__main__':
    sys.exit(main())
