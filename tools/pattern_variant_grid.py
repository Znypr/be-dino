#!/usr/bin/env python3
"""Gene patterns x mutation colours on Compy V4 (OWNER 2026-12-13 "check out how the current patterns we came up with would look with
the colors"; docs/270 s7). The game's own paint path, offline:

  * src/shared/LowPolyPattern.luau  -> mask3 / dots3 / noise3 / hash2 / seed / threshold / coverage / compute, ported 1:1 to numpy in
    float64 (Luau numbers are doubles, bit32 truncates to uint32 the same way), checked against the REAL module on the pinned Luau
    runner by --check (same mask values, same seeds);
  * src/shared/LowPolyRecolor.luau  -> bodyWeight / shade / pixel (the gene colour keeps the baked facet shading);
  * LowPolyTexture: the bake size per role (body/head 256 px, limbs 128 px, nearest-sampled from the 1024 px texture), the species base
    colour measured from the texture, the position map quantised to u8 over -1..1 (model centre, longest side = 1, y up, -z forward);
  * the seed name is "compy|<role>" (LowPolyDinos), the gene colours come from ProgressionConfig.EggColors.

Columns: Base (gene colours, what the game paints today) + every palette of tools/variant_palettes.json (Gold, the 7 event mutations,
Shadow, Void). Two ways of combining a mutation with a pattern:
  repaint: the mutation colour replaces BOTH gene colours; the pattern survives as lighter or darker marks in the mutation hue
           (contrast rule: lighter marks on a dark palette, darker marks on a light one);
  keep:    the mutation colour replaces the primary gene colour only; the pattern marks keep the gene's secondary colour.
Both: belly and claws take the palette's belly/accent colours (tools/variant_bake.py regions), eyes never change, no sparkle, no FX.

    python tools/pattern_variant_grid.py --check                 # twin vs the real Luau module (needs the pinned runner)
    python tools/pattern_variant_grid.py --bake                  # textures -> build/variant-bake/patterns/<mode>/<pattern>/<column>/<part>.png
    blender --background assets/blender/creatures/Compy_V4.blend --python tools/blender/compy_pattern_grid.py   # -> .../shots/
    python tools/pattern_variant_grid.py --sheet                 # -> docs/evidence/2026-12-13-mutation-variants/patterns-*.png
"""
from __future__ import annotations

import json
import math
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import variant_bake as vb  # noqa: E402

OUT = ROOT / 'build' / 'variant-bake' / 'patterns'
EVID = ROOT / 'docs' / 'evidence' / '2026-12-13-mutation-variants'
PARTS = {'body': ('body', 256), 'head': ('head', 256), 'leftarm': ('arm', 128), 'rightarm': ('arm', 128),
         'leftleg': ('leg', 128), 'rightleg': ('leg', 128), 'tail': ('tail', 128)}
# Compy V4 bounds in Blender (x right, y tail->snout, z up), the box the position maps were baked over
LO = np.array([-0.74553, 0.16466, -0.96519])
HI = np.array([0.74226, 3.1646, 2.06071])
IDS = ['01_blank', '02_emerald_islands', '03_round_spots', '04_bold_patches', '05_horizontal_bands', '06_wavy_stripes', '07_diamond_scales', '08_freckles']
# kid names (ProgressionConfig.EggPatterns) and a usual two-colour gene pair per pattern (EggColors ids), blend 60
NAMES = {'01_blank': 'Plain', '02_emerald_islands': 'Islands', '03_round_spots': 'Dots', '04_bold_patches': 'Patches', '05_horizontal_bands': 'Bands',
         '06_wavy_stripes': 'Waves', '07_diamond_scales': 'Diamonds', '08_freckles': 'Freckles'}
GENES = {'01_blank': ('green', 'lime'), '02_emerald_islands': ('teal', 'lime'), '03_round_spots': ('blue', 'sky'), '04_bold_patches': ('clay', 'white'),
         '05_horizontal_bands': ('green', 'gold'), '06_wavy_stripes': ('violet', 'lilac'), '07_diamond_scales': ('navy', 'gold'), '08_freckles': ('pink', 'white')}
BLEND = 60
U32 = 0xFFFFFFFF


def egg_colors() -> dict:
    text = (ROOT / 'src/shared/ProgressionConfig.luau').read_text(encoding='utf-8')
    return {m.group(1): [int(v) for v in m.group(2).split(',')] for m in re.finditer(r'\{id="(\w+)",name="[^"]*",rarity="\w+",weight=\d+,rgb=\{([\d,]+)\}\}', text)}


# ------------------------------------------------------------------ LowPolyPattern twin (float64, bit32 semantics)
def band(v):
    """bit32.band(v, 0xFFFFFFFF) on a Luau double: truncate toward zero to an integer, keep the low 32 bits."""
    return np.trunc(v).astype(np.int64) & U32


def seed(text: str) -> int:
    h = 2166136261
    for ch in text.encode('utf-8'):
        h = h ^ ch
        h = int(np.trunc(np.float64(h) * np.float64(16777619))) & U32
    return h


def hash2(ix, iy, s):
    ix, iy = np.asarray(ix, np.float64), np.asarray(iy, np.float64)
    h = band(ix * 374761393.0 + iy * 668265263.0 + np.float64(s) * 1274126177.0)
    h = band((h ^ (h >> 13)).astype(np.float64) * 1274126177.0)
    h = h ^ (h >> 16)
    return (h % 65536) / 65535.0


def smooth(t):
    return t * t * (3 - 2 * t)


def tri(v):
    f = v - np.floor(v)
    return 1 - np.abs(f * 2 - 1)


def noise3(x, y, z, cell, s):
    fx, fy, fz = x / cell + 64, y / cell + 64, z / cell + 64
    ix, iy, iz = np.floor(fx), np.floor(fy), np.floor(fz)
    tx, ty, tz = smooth(fx - ix), smooth(fy - iy), smooth(fz - iz)

    def at(dx, dy, dz):
        return hash2(ix + dx + (iz + dz) * 131, iy + dy, s)

    lerp = lambda a, b, t: a + (b - a) * t
    c00 = lerp(at(0, 0, 0), at(1, 0, 0), tx)
    c10 = lerp(at(0, 1, 0), at(1, 1, 0), tx)
    c01 = lerp(at(0, 0, 1), at(1, 0, 1), tx)
    c11 = lerp(at(0, 1, 1), at(1, 1, 1), tx)
    return lerp(lerp(c00, c10, ty), lerp(c01, c11, ty), tz)


def dots3(x, y, z, cell, s):
    best = np.zeros_like(x)
    cx, cy, cz = np.floor(x / cell + 64), np.floor(y / cell + 64), np.floor(z / cell + 64)
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                gx, gy, gz = cx + dx, cy + dy, cz + dz
                jx, jy, jz = hash2(gx + gz * 131, gy, s), hash2(gx + gz * 131, gy, s + 77), hash2(gx + gz * 131, gy, s + 151)
                px, py, pz = (gx - 64 + 0.25 + 0.5 * jx) * cell, (gy - 64 + 0.25 + 0.5 * jy) * cell, (gz - 64 + 0.25 + 0.5 * jz) * cell
                d = np.sqrt((x - px) ** 2 + (y - py) ** 2 + (z - pz) ** 2)
                v = (1 - np.minimum(1, d / (cell * 0.8))) ** 1.5
                best = np.maximum(best, v)
    return best


def mask3(pid, x, y, z, s):
    if pid == '02_emerald_islands':
        return noise3(x, y, z, 0.26, s) * 0.7 + noise3(x, y, z, 0.13, s + 3) * 0.3
    if pid == '03_round_spots':
        return dots3(x, y, z, 0.17, s)
    if pid == '04_bold_patches':
        return noise3(x, y, z, 0.16, s + 9) * 0.6 + noise3(x, y, z, 0.08, s + 11) * 0.4
    if pid == '05_horizontal_bands':
        wobble = (noise3(x, y, z, 0.3, s + 5) - 0.5) * 0.04
        return smooth(tri((y + wobble) / 0.14))
    if pid == '06_wavy_stripes':
        wave = np.sin(y * math.pi * 7) * 0.03
        return smooth(tri((z + wave + x * 0.15) / 0.12))
    if pid == '07_diamond_scales':
        p = 0.11
        h = p * 0.72
        yy, zz = y + 64 * p, z + 64 * p
        row = np.floor(yy / h)
        best = np.full_like(x, 2.0)
        for dr in (-1, 0, 1):
            r = row + dr
            off = np.where(np.mod(r, 2) == 1, p / 2, 0.0)
            cyy = yy - (r + 0.5) * h
            czz = np.mod(zz + off, p) - p / 2
            d = (np.abs(czz) / (p / 2)) ** 1.6 + (np.abs(cyy) / (h * 0.62)) ** 1.6
            best = np.minimum(best, d)
        return np.clip(best, 0, 1)
    if pid == '08_freckles':
        return dots3(x, y, z, 0.07, s + 21) * (0.55 + 0.45 * noise3(x, y, z, 0.2, s + 23))
    return np.zeros_like(x)


COVERAGE = {'03_round_spots': (0.55, 0.05, 0.28), '08_freckles': (0.40, 0.04, 0.20), '07_diamond_scales': (0.50, 0.10, 0.30)}


def coverage(pid, share):
    s = min(max(share, 0), 1)
    if pid not in COVERAGE:
        return s
    sc, lo, hi = COVERAGE[pid]
    return 1 - min(max((1 - s) * sc, lo), hi)


def compute(pid, s, weights, share, same, pos):
    """Pattern.compute with a position map (every body texel covered: the 3D path). Returns the secondary weight per texel."""
    out = np.zeros(weights.shape)
    if pid == '01_blank':
        return out
    body = weights > 0
    m = np.clip(mask3(pid, pos[..., 0], pos[..., 1], pos[..., 2], s), 0, 1)
    q = np.floor(m[body] * 254 + 0.5).astype(int)
    hist = np.bincount(q, minlength=255)
    count = int(body.sum())
    if count == 0:
        return out
    target = math.floor(count * min(max(coverage(pid, 0.5 if same else share), 0), 1))
    cum, cut = 0, 1.0
    for rank in range(255):
        cum += hist[rank]
        if cum >= target:
            cut = (rank + 0.5) / 255
            break
    out[body] = np.clip((m[body] - cut) / 0.04 + 0.5, 0, 1)
    return out


# ------------------------------------------------------------------ LowPolyRecolor twin
def body_weight(rgb):
    mx, mn = rgb.max(-1), rgb.min(-1)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-9), 0)

    def sm(v, a, b):
        t = np.clip((v - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)

    return np.where(mx <= 0, 0, sm(mx, 0.2, 0.3) * sm(sat, 0.34, 0.44))


def lum(rgb):
    return 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]


def pixel(src, target, base):
    """Recolor.pixel per texel: src, target (H,W,3) 0..1; returns the painted rgb."""
    w = body_weight(src)[..., None]
    k = np.clip(lum(src) / max(0.299 * base[0] + 0.587 * base[1] + 0.114 * base[2], 0.05), 0.3, 1.6)[..., None]
    return np.where(w > 0, src + (np.clip(target * k, 0, 1) - src) * w, src)


# ------------------------------------------------------------------ inputs per part
def part_inputs(part):
    role, size = PARTS[part]
    full = np.asarray(Image.open(vb.TEX / f'compy_v4_{part}.png').convert('RGBA'))
    posf = np.load(vb.OUT / 'pos' / f'{part}.npy')
    H, W = full.shape[:2]
    ys = np.minimum(H - 1, np.floor((np.arange(size) + 0.5) * H / size)).astype(int)
    xs = np.minimum(W - 1, np.floor((np.arange(size) + 0.5) * W / size)).astype(int)
    src8 = full[ys][:, xs]
    n = posf[ys][:, xs]
    # Blender normalised (0..1 over the bounds) -> Roblox model space: centre, longest side = 1, y up, -z forward; then the u8 round trip
    P = LO + n[..., :3] * (HI - LO)
    c, L = (LO + HI) / 2, float((HI - LO).max())
    rb = np.stack([(P[..., 0] - c[0]) / L, (P[..., 2] - c[2]) / L, -(P[..., 1] - c[1]) / L], -1)
    rb = np.clip(np.floor((rb + 1) * 127.5 + 0.5), 0, 255) / 127.5 - 1
    src = src8[..., :3].astype(np.float64) / 255
    w = body_weight(src)
    sel = w > 0.5
    base = (src[sel] * w[sel][:, None]).sum(0) / w[sel].sum() if w[sel].sum() > 50 * (size / 256) ** 2 else np.array([0.5, 0.5, 0.5])
    return {'src8': src8, 'src': src, 'w': w, 'base': base, 'pos': rb, 'npos': n, 'seed': seed('compy|' + role), 'size': size}


def paint(inp, pid, col, mode, genes, pal):
    """One part texture (uint8 RGBA) for a pattern, a column (palette key or 'base') and a mode."""
    a = np.array(genes[0], np.float64) / 255
    b = np.array(genes[1], np.float64) / 255
    same = genes[0] == genes[1]
    m = compute(pid, inp['seed'], inp['w'], BLEND / 100, same, inp['pos'])[..., None]
    shape = inp['w'].shape
    src = inp['src']
    if col == 'base':
        tgt = a + (b - a) * m
        rgb = pixel(src, tgt, inp['base'])
    else:
        var = pal[col]
        # belly / claws / (not body) from the palette, like round 1 (eyes never change)
        rec = vb.recolour(inp['src8'], inp['npos'], {k: v for k, v in var.items() if k in ('belly', 'accent')}).astype(np.float64)[..., :3] / 255
        C = vb.colour_field(var['body'], inp['npos'], shape) / 255.0
        if mode == 'repaint':
            # contrast rule: marks go AWAY from the palette's own lightness (dark palette -> lighter marks, light -> darker), so every
            # pattern keeps the same luma gap whatever the gene pair was; the pattern shape is the gene's, the colour the mutation's
            lighter = float(lum(C).mean()) < 0.5
            mark = C + (1 - C) * 0.42 if lighter else C * 0.58
            tgt = C + (mark - C) * m
        else:
            tgt = C + (b - C) * m
        rgb = pixel(rec, tgt, inp['base'])
    return np.concatenate([np.clip(rgb * 255 + 0.5, 0, 255).astype(np.uint8), inp['src8'][..., 3:4]], -1)


def columns(pal):
    return ['base'] + [k for k in pal if k != 'base']


def bake():
    pal = vb.palettes()
    eggs = egg_colors()
    inputs = {p: part_inputs(p) for p in PARTS}
    n = 0
    for pid in IDS:
        genes = (eggs[GENES[pid][0]], eggs[GENES[pid][1]])
        for col in columns(pal):
            for mode in ('repaint', 'keep'):
                if col == 'base' and mode == 'keep':
                    continue
                d = OUT / mode / pid / col
                d.mkdir(parents=True, exist_ok=True)
                for part, inp in inputs.items():
                    Image.fromarray(paint(inp, pid, col, mode, genes, pal), 'RGBA').save(d / f'{part}.png')
                n += 1
    print('baked', n, 'looks x', len(PARTS), 'parts ->', OUT.relative_to(ROOT))


# ------------------------------------------------------------------ twin check against the real Luau module
def check():
    runner = os.environ.get('LUAU_RUNNER') or str(Path.home() / '.cache/be-dino/luau-0.741/luau.exe')
    rng = np.random.default_rng(7)
    pts = rng.uniform(-0.55, 0.55, (120, 3))
    seeds = [seed('compy|body'), seed('compy|arm'), seed('raptor|tail')]
    lines = ['local Pattern = ' + '(function()\n' + (ROOT / 'src/shared/LowPolyPattern.luau').read_text(encoding='utf-8') + '\nend)()',
             'print("SEED", Pattern.seed("compy|body"), Pattern.seed("compy|arm"), Pattern.seed("raptor|tail"))',
             'local P = {' + ','.join('{%r,%r,%r}' % tuple(float(v) for v in p) for p in pts) + '}',
             'for _, id in Pattern.Ids do for _, s in {' + ','.join(str(s) for s in seeds) + '} do',
             '  local t = {} for _, p in P do table.insert(t, string.format("%.9f", Pattern.mask3(id, p[1], p[2], p[3], s))) end',
             '  print("M", id, s, table.concat(t, ","))',
             'end end']
    with tempfile.TemporaryDirectory() as tmp:
        f = Path(tmp) / 'twin.luau'
        f.write_text('\n'.join(lines).replace('--!strict', ''), encoding='utf-8')
        res = subprocess.run([runner, str(f)], capture_output=True, text=True, timeout=120)
    if res.returncode != 0:
        print(res.stdout[-2000:], res.stderr[-2000:])
        sys.exit('luau run failed')
    worst = 0.0
    for line in res.stdout.splitlines():
        parts = line.split()
        if parts[0] == 'SEED':
            got = [int(float(v)) for v in parts[1:]]
            assert got == seeds, f'seed mismatch {got} vs {seeds}'
        elif parts[0] == 'M':
            pid, s = parts[1], int(float(parts[2]))
            luau = np.array([float(v) for v in parts[3].split(',')])
            py = mask3(pid, pts[:, 0], pts[:, 1], pts[:, 2], s)
            worst = max(worst, float(np.abs(luau - py).max()))
    assert worst < 1e-6, f'twin differs from LowPolyPattern.mask3 by {worst}'
    print(f'pattern twin ok: mask3 for {len(IDS)} ids x {len(seeds)} seeds x {len(pts)} points equals the Luau module (max diff {worst:.1e}); seeds equal')


# ------------------------------------------------------------------ sheets
def sheet():
    pal = vb.palettes()
    cols = columns(pal)
    names = {'base': 'Base (genes)'} | {k: v['name'].replace(' (idea)', '*') for k, v in pal.items()}
    eggs = egg_colors()
    cname = {m.group(1): m.group(2) for m in re.finditer(r'\{id="(\w+)",name="([^"]*)",rarity="\w+",weight=\d+,rgb=',
                                                         (ROOT / 'src/shared/ProgressionConfig.luau').read_text(encoding='utf-8'))}
    tw, th, lw, hh = 200, 200, 190, 46
    try:
        f_big, f_small = ImageFont.truetype('arialbd.ttf', 20), ImageFont.truetype('arial.ttf', 15)
    except OSError:
        f_big = f_small = ImageFont.load_default()
    EVID.mkdir(parents=True, exist_ok=True)
    for mode, title in (('repaint', 'FULL REPAINT: the mutation colour replaces both gene colours; the pattern stays as marks (lighter on dark palettes, darker on light)'),
                        ('keep', 'PATTERN KEEPS ITS COLOURS: the mutation recolours the body; the pattern marks keep the gene colour')):
        W, H = lw + tw * len(cols), 36 + hh + th * len(IDS)
        im = Image.new('RGB', (W, H), (24, 24, 28))
        d = ImageDraw.Draw(im)
        d.text((10, 8), title, fill=(255, 255, 255), font=f_big)
        for j, col in enumerate(cols):
            d.text((lw + j * tw + 8, 36 + 12), names[col], fill=(255, 255, 255), font=f_big)
        for i, pid in enumerate(IDS):
            y = 36 + hh + i * th
            d.text((10, y + 70), NAMES[pid], fill=(255, 255, 255), font=f_big)
            g = GENES[pid]
            d.text((10, y + 98), f'{cname[g[0]]} + {cname[g[1]]}' if pid != '01_blank' else cname[g[0]], fill=(200, 200, 200), font=f_small)
            for k, gid in enumerate(g if pid != '01_blank' else g[:1]):
                d.rectangle([10 + k * 26, y + 122, 32 + k * 26, y + 144], fill=tuple(eggs[gid]), outline=(255, 255, 255))
            for j, col in enumerate(cols):
                m = 'repaint' if col == 'base' else mode
                shot = OUT / 'shots' / m / pid / f'{col}.png'
                if shot.exists():
                    im.paste(Image.open(shot).convert('RGB').resize((tw, th), Image.LANCZOS), (lw + j * tw, y))
        out = EVID / f'patterns-{mode}.png'
        im.save(out)
        # one row at 1:1 (the Dots row) and the whole sheet at phone size
        row = im.crop((0, 36 + hh + 2 * th, W, 36 + hh + 3 * th))
        hdr = im.crop((0, 36, W, 36 + hh))
        both = Image.new('RGB', (W, hh + th), (24, 24, 28))
        both.paste(hdr, (0, 0))
        both.paste(row, (0, hh))
        both.save(EVID / f'patterns-{mode}-row-dots.png')
        # phone size: a tile at 80 px (the dino about 60 px tall, as in a pen or the Index on a phone)
        im.resize((int(W * 0.4), int(H * 0.4)), Image.LANCZOS).save(EVID / f'patterns-{mode}-phone.png')
        print('wrote', out.relative_to(ROOT))


if __name__ == '__main__':
    a = sys.argv[1:]
    if '--check' in a:
        check()
    elif '--bake' in a:
        bake()
    elif '--sheet' in a:
        sheet()
    else:
        print(__doc__)
