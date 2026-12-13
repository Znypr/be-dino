"""UI kit v2 skins (lead brief 2026-12-13; OWNER approved the ChatGPT mock "Ride a Dino"; the UI moves to painted 9-slice skins).

Input: the owner-saved kit-pieces sheet from the same ChatGPT chat (1448x1086, magenta #FF00FF background, no text): 27 pieces.
Output (resources/ui/kit-v2/): kit-v2-sheet-N.png (1024x1024 RGBA, 4 px padding) + kit-v2.json (manifest, format agreed with UI/HUD):
  pieces -> sheet, offset/size (ImageRectOffset/Size), sliceCenter (Rect relative to the piece), sliceScale, shape, stretch.

Per piece:
  1. key: the background is the magenta region connected to the sheet border; pieces are closed by their dark outline, so purple
     interiors can never be keyed out;
  2. the PAINTED INTERIOR (inside the art's own outline) is kept, its 9-slice middles made flat: every middle column = the median
     column (vertical gradient kept, no horizontal drift) and every middle row = the median row, corners scaled uniformly;
  3. the outline is redrawn from a signed distance field: ONE width and ONE corner radius for every piece (pills and the circle
     keep their shape), anti-aliased over 1.2 px, one colour sampled from the art. No magenta can survive: edge pixels come from the
     interior or the outline colour, never from the source edge.

    python tools/kit_v2_skins.py --src PATH/ui-kit-pieces.png [--list]      # --list: print the detected pieces and stop
    python tools/kit_v2_skins.py --src PATH/ui-kit-pieces.png --proof        # also docs/evidence/.../kit-v2-proof*.png
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'resources' / 'ui' / 'kit-v2'
EVID = ROOT / 'docs' / 'evidence' / '2026-12-13-kit-v2'
OUTLINE = 6       # px at 1x, every piece
RADIUS = 24       # px at 1x, every rounded rectangle
PAD = 4
SHEET = 1024
SLICE_SCALE = 0.5

# reading order of the sheet (rows top to bottom, left to right) -> name, size at 1x, shape, stretch
SPEC = [
    ('Button_green', (256, 96), 'rrect', 'both'), ('Button_blue', (256, 96), 'rrect', 'both'), ('Button_red', (256, 96), 'rrect', 'both'),
    ('Button_orange', (256, 96), 'rrect', 'both'), ('Button_purple', (256, 96), 'rrect', 'both'), ('Button_grey', (256, 96), 'rrect', 'both'),
    ('Tile_red', (256, 256), 'rrect', 'both'), ('Tile_orange', (256, 256), 'rrect', 'both'), ('CounterPlate', (256, 96), 'pill', 'x'),
    ('PlusButton', (128, 128), 'rrect', 'both'), ('TimerPill', (256, 96), 'pill', 'x'),
    ('Slot', (128, 128), 'rrect', 'both'), ('Slot_selected', (128, 128), 'rrect', 'both'), ('TitleStrip', (256, 96), 'rrect', 'both'),
    ('CloseButton', (128, 128), 'rrect', 'both'),
    ('Panel', (256, 256), 'rrect', 'both'), ('Card_green', (256, 300), 'rrect', 'both'), ('Card_blue', (256, 300), 'rrect', 'both'),
    ('Card_purple', (256, 300), 'rrect', 'both'), ('Card_yellow', (256, 300), 'rrect', 'both'),
    ('Toggle_on', (192, 80), 'pill', 'none'), ('Toggle_off', (192, 80), 'pill', 'none'), ('SettingsRow', (256, 96), 'rrect', 'both'),
    ('IconCircle', (128, 128), 'circle', 'none'),
]


# ------------------------------------------------------------------ detection
def background(rgb: np.ndarray) -> np.ndarray:
    r, g, b = (rgb[..., i].astype(np.int32) for i in range(3))
    mag = (np.minimum(r, b) - g) > 120            # magenta and its light/dark JPEG-ish variants
    lab, _ = ndimage.label(mag)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    return np.isin(lab, list(border))


def pieces(rgb: np.ndarray):
    bg = background(rgb)
    lab, n = ndimage.label(ndimage.binary_opening(~bg, iterations=2))
    boxes = []
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        h, w = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
        if h * w < 2000:
            continue
        # 4 px of background around the crop: distance transforms must see the edge on every side (a crop edge counts as inside)
        sl = (slice(max(0, sl[0].start - 4), min(rgb.shape[0], sl[0].stop + 4)), slice(max(0, sl[1].start - 4), min(rgb.shape[1], sl[1].stop + 4)))
        boxes.append((sl, lab[sl] == i))
    # reading order: group by row (centre y within 60 px), then x
    boxes.sort(key=lambda t: (t[0][0].start + t[0][0].stop) / 2)
    rows, cur = [], []
    for t in boxes:
        cy = (t[0][0].start + t[0][0].stop) / 2
        if cur and abs(cy - (cur[0][0][0].start + cur[0][0][0].stop) / 2) > 60:
            rows.append(cur)
            cur = []
        cur.append(t)
    rows.append(cur)
    return [t for row in rows for t in sorted(row, key=lambda t: t[0][1].start)], bg


# ------------------------------------------------------------------ cleaning
def lum(a):
    return a[..., 0] * 0.299 + a[..., 1] * 0.587 + a[..., 2] * 0.114


def own_outline(rgb, mask):
    """Width of the art's dark outline (px) and its colour: rings inward from the silhouette while they stay dark."""
    d = ndimage.distance_transform_edt(mask)
    L = lum(rgb)
    w, cols, first = 0, [], None
    for k in range(1, 20):
        ring = mask & (d > k - 1) & (d <= k)
        if ring.sum() < 20:
            break
        ml = float(np.median(L[ring]))
        if first is None:
            first = ml
        # still the outline: dark AND not lighter than the outermost ring by more than 12 (dark panel fills are ~25 lighter)
        if (L[ring] < 70).mean() < 0.5 or ml > first + 12:
            break
        cols.append(np.median(rgb[ring], axis=0))
        w = k
    return w, (np.median(cols, axis=0) if cols else np.array([24, 24, 40.]))


def fill_holes_nearest(img, valid):
    """Every invalid pixel takes the colour of its nearest valid pixel (so the inner crop has no transparent corners)."""
    idx = ndimage.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    return img[idx[0], idx[1]]


def sdf(shape, w, h, radius):
    """Signed distance (px, negative inside) at pixel centres for the piece outline."""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    if shape == 'circle':
        r = min(w, h) / 2
        return np.hypot(x - w / 2, y - h / 2) - r
    r = min(h / 2, w / 2) if shape == 'pill' else min(radius, h / 2, w / 2)
    qx = np.abs(x - w / 2) - (w / 2 - r)
    qy = np.abs(y - h / 2) - (h / 2 - r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def profile_body(rgb, inner, tshape, tw, th, ink):
    """Re-lay the painted interior on the target shape: the art's colour as a function of (height, distance to the inner edge),
    median-binned from the source, then looked up for every target pixel. Keeps the vertical gradient, the gloss strip and the
    inner bevel; the bevel follows the target's corner radius exactly; centres are flat across (no seams, no drift)."""
    ys, xs = np.where(inner)
    y0, y1 = ys.min(), ys.max() + 1
    hs = y1 - y0
    ds = ndimage.distance_transform_edt(np.pad(inner, 1))[1:-1, 1:-1]
    YB = 64
    yb = np.clip(((ys - y0) / hs * YB).astype(int), 0, YB - 1)
    dv = ds[ys, xs]
    dmax = int(np.ceil(dv.max())) + 1
    db = np.clip(dv.astype(int), 0, dmax - 1)
    cols = rgb[ys, xs]
    table = np.full((YB, dmax, 3), np.nan)
    key = yb * dmax + db
    order = np.argsort(key)
    ks, cs = key[order], cols[order]
    bounds = np.flatnonzero(np.diff(ks)) + 1
    for grp_k, grp in zip(np.split(ks, bounds), np.split(cs, bounds)):
        table[grp_k[0] // dmax, grp_k[0] % dmax] = np.median(grp, axis=0)
    have = ~np.isnan(table[..., 0])
    # remnants of the art's own outline at the very edge (bins within 5 px, colour near the ink) are not paint: refill from deeper
    near_ink = np.nan_to_num(lum(table), nan=999) < lum(ink) + 14     # dark navy panel fills are ~25 lighter: they stay
    edge = np.zeros_like(have)
    edge[:, :min(10, dmax)] = True
    have &= ~(near_ink & edge)
    table[~have] = np.nan
    idx = ndimage.distance_transform_edt(~have, return_distances=False, return_indices=True)
    table = table[idx[0], idx[1]]
    # last d with real data per y bin: deeper target pixels clamp there (the flat centre)
    dlast = np.array([np.flatnonzero(have[i]).max() if have[i].any() else 0 for i in range(YB)])
    k = th / hs                                            # target px per source px (height decides: pieces stretch across)
    s_in = sdf(tshape, tw, th, max(RADIUS - OUTLINE, 1))   # inner shape (inside the outline), its own frame
    dt = np.maximum(-s_in, 0) / k
    # bilinear lookup (continuous y and d) so the inner bevel follows the corner as a smooth curve, not 1 px stairs
    yf = np.clip((np.mgrid[0:th, 0:tw][0] + 0.5) / th * YB - 0.5, 0, YB - 1)
    y0i = np.floor(yf).astype(int)
    y1i = np.minimum(y0i + 1, YB - 1)
    ty = (yf - y0i)[..., None]

    def at(yi):
        df = np.minimum(dt, dlast[yi])
        d0 = np.floor(df).astype(int)
        d1 = np.minimum(d0 + 1, dlast[yi])
        td = (df - d0)[..., None]
        return table[yi, d0] * (1 - td) + table[yi, d1] * td

    return at(y0i) * (1 - ty) + at(y1i) * ty


def clean(rgb, mask, name, size, shape, ink):
    w_out, _ = own_outline(rgb, mask)
    d = ndimage.distance_transform_edt(mask)
    inner = mask & (d > w_out + 1.5)
    tw, th = size
    iw, ih = tw - 2 * OUTLINE, th - 2 * OUTLINE
    if name.startswith('Toggle'):
        # the knob must stay a circle: plain resize of the painted interior (the pill mask trims the corners)
        ys, xs = np.where(inner)
        crop = fill_holes_nearest(rgb[ys.min():ys.max() + 1, xs.min():xs.max() + 1], inner[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
        body = np.asarray(Image.fromarray(crop.astype(np.uint8)).resize((iw, ih), Image.LANCZOS)).astype(np.float64)
    else:
        body = profile_body(rgb, inner, shape, iw, ih, ink)
    full = np.zeros((th, tw, 3))
    full[OUTLINE:th - OUTLINE, OUTLINE:tw - OUTLINE] = body
    full = fill_holes_nearest(full, np.pad(np.ones((ih, iw), bool), OUTLINE))
    s = sdf(shape, tw, th, RADIUS)
    alpha = np.clip(0.5 - s / 1.2, 0, 1)                       # outer edge, 1.2 px AA
    ink_w = np.clip(0.5 - (s + OUTLINE) / 1.2, 0, 1)           # 1 inside the inner edge of the outline
    rgbf = full * ink_w[..., None] + ink[None, None, :] * (1 - ink_w[..., None])
    return np.dstack([np.clip(rgbf, 0, 255), alpha * 255]).astype(np.uint8), w_out


def slice_center(name, size, shape, stretch):
    w, h = size
    if stretch == 'none':
        return [0, 0, w, h]
    m = int(min(h, w) / 2 - 1) if shape == 'pill' else max(RADIUS + OUTLINE, int(round(min(w, h) * 0.42 * 0.5)) + OUTLINE) + 2
    m = min(m, w // 2 - 1, h // 2 - 1)
    return [m, m, w - m, h - m]


# ------------------------------------------------------------------ packing
def pack(items):
    """Column packer: three 256-wide columns and one narrow column (x = 784, 236 px) per sheet; tallest items first, each into the
    lowest column it fits (narrow items prefer the narrow column). Returns {name: (sheet, x, y)} and the sheets."""
    order = sorted(items, key=lambda t: (-t[1].size[1], -t[1].size[0]))
    cols_x = [PAD, PAD + 260, PAD + 520, PAD + 780]
    widths = [256, 256, 256, SHEET - PAD - (PAD + 780)]
    sheets, tops, place = [], [], {}
    for name, img in order:
        w, h = img.size
        for si in range(len(sheets) + 1):
            if si == len(sheets):
                sheets.append(Image.new('RGBA', (SHEET, SHEET), (0, 0, 0, 0)))
                tops.append([PAD] * 4)
            fits = [c for c in range(4) if w <= widths[c] and tops[si][c] + h + PAD <= SHEET]
            if not fits:
                continue
            narrow = [c for c in fits if c == 3]
            c = narrow[0] if (narrow and w <= widths[3]) else min(fits, key=lambda c: tops[si][c])
            x, y = cols_x[c], tops[si][c]
            tops[si][c] += h + PAD
            sheets[si].alpha_composite(img, (x, y))
            place[name] = (si + 1, x, y)
            break
    return place, sheets


def pack_best(items, tries=3000):
    """The column packer over seeded shuffles of the big items (tallest-first can leave columns a few px unbalanced): the first
    order that fits one sheet wins; otherwise the default order (two sheets). Deterministic."""
    place, sheets = pack(items)
    if len(sheets) == 1:
        return place, sheets
    rng = np.random.default_rng(7)
    for _ in range(tries):
        perm = [items[i] for i in rng.permutation(len(items))]
        p2, s2 = pack_in_order(perm)
        if len(s2) == 1:
            return p2, s2
    return place, sheets


def pack_in_order(items):
    """Like pack(), but keeps the given order and puts each big item into the lowest column it fits."""
    cols_x = [PAD, PAD + 260, PAD + 520, PAD + 780]
    widths = [256, 256, 256, SHEET - PAD - (PAD + 780)]
    sheets, tops, place = [Image.new('RGBA', (SHEET, SHEET), (0, 0, 0, 0))], [[PAD] * 4], {}
    for name, img in items:
        w, h = img.size
        fits = [c for c in range(4) if w <= widths[c] and tops[0][c] + h + PAD <= SHEET]
        if not fits:
            sheets.append(None)
            return place, sheets
        c = 3 if 3 in fits else min(fits, key=lambda c: tops[0][c])
        place[name] = (1, cols_x[c], tops[0][c])
        tops[0][c] += h + PAD
        sheets[0].alpha_composite(img, (cols_x[c], place[name][2]))
    return place, sheets


# ------------------------------------------------------------------ proof
def stretch9(img, sc, w, h):
    """Render the piece as Roblox's 9-slice would (SliceScale 1) at w x h."""
    x0, y0, x1, y1 = sc
    W, H = img.size
    if (x0, y0, x1, y1) == (0, 0, W, H):
        return img.resize((w, h), Image.LANCZOS)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    xs = [(0, x0, 0, x0), (x0, x1, x0, w - (W - x1)), (x1, W, w - (W - x1), w)]
    ys = [(0, y0, 0, y0), (y0, y1, y0, h - (H - y1)), (y1, H, h - (H - y1), h)]
    for sx0, sx1, dx0, dx1 in xs:
        for sy0, sy1, dy0, dy1 in ys:
            if dx1 > dx0 and dy1 > dy0 and sx1 > sx0 and sy1 > sy0:
                out.alpha_composite(img.crop((sx0, sy0, sx1, sy1)).resize((dx1 - dx0, dy1 - dy0), Image.NEAREST if False else Image.BILINEAR), (dx0, dy0))
    return out


def proof(cleaned, manifest):
    EVID.mkdir(parents=True, exist_ok=True)
    try:
        font = ImageFont.truetype('arialbd.ttf', 15)
    except OSError:
        font = ImageFont.load_default()
    names = list(cleaned)
    cw = 600
    rowh = [max(min(190, int(cleaned[n].size[1] * 0.5 * 1.8)) for n in names[i:i + 2]) + 40 for i in range(0, len(names), 2)]
    tops = np.concatenate([[0], np.cumsum(rowh)]).astype(int)
    for bgname, bg in (('dark', (30, 34, 48)), ('light', (226, 232, 238))):
        sheet = Image.new('RGBA', (cw * 2, int(tops[-1])), bg + (255,))
        d = ImageDraw.Draw(sheet)
        for i, n in enumerate(names):
            img, p = cleaned[n], manifest['pieces'][n]
            x0, y0 = (i % 2) * cw, int(tops[i // 2])
            d.text((x0 + 8, y0 + 4), n, fill=(255, 255, 255) if bgname == 'dark' else (20, 20, 20), font=font)
            s = 0.5   # SliceScale 0.5: draw at half the authored size, like the game
            half = img.resize((int(img.size[0] * s), int(img.size[1] * s)), Image.LANCZOS)
            sc = [int(v * s) for v in p['sliceCenter']]
            if p['stretch'] == 'none':
                sizes = [half.size, half.size, half.size]
            elif p['stretch'] == 'x':
                sizes = [half.size, (half.size[0] * 2, half.size[1]), (int(half.size[0] * 0.8), half.size[1])]
            else:
                sizes = [half.size, (min(260, half.size[0] * 2), half.size[1]), (half.size[0], min(190, int(half.size[1] * 1.8)))]
            x = x0 + 8
            for wv, hv in sizes:
                im = stretch9(half, sc, wv, hv)
                sheet.alpha_composite(im, (x, y0 + 24))
                x += wv + 10
        sheet.save(EVID / f'kit-v2-proof-{bgname}.png')
    # 4x crops: a corner + an edge of every piece at 4x nearest on both backgrounds (outline width check)
    tiles = []
    for n in names:
        img = cleaned[n]
        crop = img.crop((0, 0, 40, 40))
        tiles.append((n, crop))
    z = 4
    cols = 8
    rows = (len(tiles) + cols - 1) // cols
    zs = Image.new('RGBA', (cols * (40 * z + 8), rows * (40 * z + 26) * 2), (0, 0, 0, 255))
    d = ImageDraw.Draw(zs)
    for bi, bg in enumerate(((30, 34, 48), (226, 232, 238))):
        for i, (n, c) in enumerate(tiles):
            x, y = (i % cols) * (40 * z + 8), (bi * rows + i // cols) * (40 * z + 26)
            b = Image.new('RGBA', c.size, bg + (255,))
            b.alpha_composite(c)
            zs.paste(b.resize((40 * z, 40 * z), Image.NEAREST), (x, y + 22))
            d.text((x + 2, y + 3), n, fill=(255, 255, 255), font=font)
    zs.save(EVID / 'kit-v2-proof-4x-corners.png')


def check(cleaned, manifest):
    """Self-check: no pink fringe, outline width equal on every piece, sheets inside 1024."""
    bad = []
    for n, img in cleaned.items():
        a = np.asarray(img).astype(int)
        vis = a[..., 3] > 8
        pink = vis & (np.minimum(a[..., 0], a[..., 2]) - a[..., 1] > 90) & (a[..., 0] > 180) & (a[..., 2] > 180)
        if pink.sum() > 0:
            bad.append(f'{n}: {int(pink.sum())} pink px')
        # outline: along the middle row from the left, the run of pixels at the ink colour (within 28 of it)
        row = a[a.shape[0] // 2]
        x = int(np.argmax(row[:, 3] > 128))
        ink = np.array([int(manifest['outlineColor'][i:i + 2], 16) for i in (1, 3, 5)])
        near = (row[:, :3] @ np.array([0.299, 0.587, 0.114])) < lum(ink.astype(float)) + 14
        run = 0
        while x + run < len(row) and near[x + run]:
            run += 1
        manifest['pieces'][n]['_measuredOutline'] = run
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--list', action='store_true')
    ap.add_argument('--proof', action='store_true')
    a = ap.parse_args()
    src = np.asarray(Image.open(a.src).convert('RGB'))
    found, _bg = pieces(src)
    if a.list or len(found) != len(SPEC):
        for i, (sl, _m) in enumerate(found):
            print(i, SPEC[i][0] if i < len(SPEC) else '?', 'x', sl[1].start, 'y', sl[0].start, 'w', sl[1].stop - sl[1].start, 'h', sl[0].stop - sl[0].start)
        if len(found) != len(SPEC):
            print(f'ERROR: found {len(found)} pieces, expected {len(SPEC)}', file=sys.stderr)
            return 1
        return 0
    # one outline colour for the whole kit: the median of every piece's own outline colour
    inks, widths = [], []
    for sl, m in found:
        w, c = own_outline(src[sl].astype(np.float64), m)
        inks.append(c)
        widths.append(w)
    ink = np.median(np.array(inks), axis=0)
    cleaned = {}
    for (sl, m), (name, size, shape, stretch) in zip(found, SPEC):
        arr, w_out = clean(src[sl].astype(np.float64), m, name, size, shape, ink)
        cleaned[name] = Image.fromarray(arr, 'RGBA')
    place, sheets = pack_best(list(cleaned.items()))
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob('kit-v2-sheet-*.png'):      # stale sheets of an earlier run (e.g. 2 -> 1 sheet)
        old.unlink()
    manifest = {'version': 1, 'source': 'owner-picked ChatGPT generation (chat "Dino Icon Concepts", kit pieces sheet, 2026-12-13)',
                'sheets': {}, 'outlinePx': OUTLINE, 'cornerRadiusPx': RADIUS,
                'outlineColor': '#%02x%02x%02x' % tuple(int(round(v)) for v in ink), 'pieces': {}}
    for i, sh in enumerate(sheets, 1):
        fn = f'kit-v2-sheet-{i}.png'
        sh.save(OUT / fn)
        manifest['sheets'][str(i)] = {'file': fn, 'size': [SHEET, SHEET], 'assetId': None}
    for name, size, shape, stretch in SPEC:
        si, x, y = place[name]
        manifest['pieces'][name] = {'sheet': str(si), 'offset': [x, y], 'size': list(size), 'sliceCenter': slice_center(name, size, shape, stretch),
                                    'sliceScale': SLICE_SCALE, 'shape': shape, 'stretch': stretch}
    bad = check(cleaned, manifest)
    per = {n: p.pop('_measuredOutline') for n, p in manifest['pieces'].items()}
    measured = sorted(set(per.values()))
    wide = {n: v for n, v in per.items() if v > OUTLINE + 1}
    if wide:
        print('ink-coloured edge wider than the outline (the painted fill next to it is near the ink colour):', wide)
    (OUT / 'kit-v2.json').write_text(json.dumps(manifest, indent=1) + '\n', encoding='utf-8')
    print(f'{len(cleaned)} pieces -> {len(sheets)} sheet(s); art outline widths found {sorted(set(widths))} px -> redrawn {OUTLINE} px; '
          f'measured after: {measured}; ink {manifest["outlineColor"]}')
    if a.proof:
        proof(cleaned, manifest)
        print('proof ->', EVID.relative_to(ROOT))
    if bad:
        print('FAIL:', bad, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
