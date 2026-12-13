"""Gate sheet for the HUD right-column icons ("HUD icons: one outline", docs/267 s2).

A review mock, not game art: it puts the Blender icon renders on the kit's own button surface (the UiTokens egg / paw roles: 2-tone
vertical gradient, 2.5 px dark outline #1f1a01, ~8 % corner radius, the icon at 76 % of the tile like HudV3.placePaw) at phone size,
then shows the same at 4x with nearest-neighbour pixels so outline weights can be compared pixel by pixel. Row "before" = the icons
the HUD wears today (egg-green-v1 + dinos), row "after" = the new set. It also prints the measured outline width of each icon.

    python tools/hud_icon_gate.py --out docs/evidence/2026-12-13-hud-icons/gate.png [--tile 48] [--icons DIR]
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ICONS = ROOT / 'resources/ui/v2/icons'
ROLES = {'egg': ('#fc525b', '#db272a'), 'paw': ('#f4b77c', '#e1782a'), 'blue': ('#6fc8ff', '#2a8be0')}  # UiTokens.Roles
BTN_LINE = '#1f1a01'
BG = (52, 120, 70)  # a grassy game-view stand-in behind the column


def hexrgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def button(size, role, ss=4):
    """The kit button surface, drawn supersampled then reduced (a mock of UiKit.Button, not an asset)."""
    S = size * ss
    top, bot = hexrgb(ROLES[role][0]), hexrgb(ROLES[role][1])
    grad = np.zeros((S, S, 4), np.uint8)
    t = np.linspace(0, 1, S)[:, None]
    for c in range(3):
        grad[:, :, c] = (top[c] + (bot[c] - top[c]) * t).astype(np.uint8)
    grad[:, :, 3] = 255
    img = Image.fromarray(grad, 'RGBA')
    mask = Image.new('L', (S, S), 0)
    r = int(S * 0.08)
    lw = int(2.5 * ss)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], r, fill=255)
    out = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    ImageDraw.Draw(out).rounded_rectangle([0, 0, S - 1, S - 1], r, outline=hexrgb(BTN_LINE) + (255,), width=lw)
    return out.resize((size, size), Image.LANCZOS)


def on_button(icon, size, role):
    b = button(size, role)
    s = int(size * 0.76)
    ic = icon.resize((s, s), Image.LANCZOS)
    b.alpha_composite(ic, ((size - s) // 2, (size - s) // 2))
    return b


def outline_px(icon):
    """Measured dark edge width (px at the file's own size): along the middle row, from the first opaque pixel to the first light one."""
    a = np.asarray(icon.convert('RGBA')).astype(int)
    widths = []
    for y in (a.shape[0] // 2, a.shape[0] // 3, 2 * a.shape[0] // 3):
        row = a[y]
        xs = np.where(row[:, 3] > 128)[0]
        if len(xs) == 0:
            continue
        x0 = xs[0]
        lum = row[:, :3].mean(axis=1)
        x = x0
        while x < len(row) and lum[x] < 70:
            x += 1
        widths.append(x - x0)
    fill = 0
    ys, xs = np.where(a[:, :, 3] > 128)
    if len(xs):
        fill = max(xs.max() - xs.min(), ys.max() - ys.min()) / a.shape[0]
    return widths, round(fill, 3)


def sheet(rows, tile, zoom=4):
    """rows: lists of (icon, role). Each row: every icon on its button at 4x, then the buttons at phone size stacked (gap 1/3), then
    the bare icons at phone icon size shown 2x."""
    pad = 12
    n = max(len(r) for r in rows)
    s = int(tile * 0.76)
    W = pad + (tile * zoom + pad) * n + (tile + pad) + s * 2 + pad
    rowh = max(tile * zoom, n * tile + (n - 1) * (tile // 3), n * (s * 2 + 4))
    H = pad + len(rows) * (rowh + pad)
    out = Image.new('RGBA', (W, H), BG + (255,))
    for i, row in enumerate(rows):
        y = pad + i * (rowh + pad)
        x = pad
        for icon, role in row:
            b = on_button(icon, tile, role)
            out.alpha_composite(b.resize((tile * zoom, tile * zoom), Image.NEAREST), (x, y))
            x += tile * zoom + pad
        x = pad + (tile * zoom + pad) * n
        gap = tile // 3
        for j, (icon, role) in enumerate(row):
            out.alpha_composite(on_button(icon, tile, role), (x, y + j * (tile + gap)))
        x += tile + pad
        for j, (icon, _role) in enumerate(row):
            small = icon.resize((s, s), Image.LANCZOS).resize((s * 2, s * 2), Image.NEAREST)
            out.alpha_composite(small, (x, y + j * (s * 2 + 4)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', required=True)
    ap.add_argument('--tile', type=int, default=48)
    ap.add_argument('--row', action='append', default=[], metavar='EGG.png,PAW.png',
                    help='an extra row after "before" (repeat; default: the current hud-egg-v2 / hud-paw-v2). Icons may carry a role: '
                         'PATH:blue (roles egg, paw, blue; default egg then paw then blue)')
    ap.add_argument('--ref', help='LOCAL ONLY reference frame (third-party, never committed): pasted to the right, cropped by --ref-box')
    ap.add_argument('--ref-box', default='745,112,790,248', help='x0,y0,x1,y1 of the crop in the reference frame')
    a = ap.parse_args()
    rows = [[(Image.open(ICONS / 'egg-green-v1.png').convert('RGBA'), 'egg'), (Image.open(ICONS / 'dinos.png').convert('RGBA'), 'paw')]]
    specs = a.row or [f'{ICONS / "hud-egg-v2.png"},{ICONS / "hud-paw-v2.png"}']
    default_roles = ['egg', 'paw', 'blue']
    for spec in specs:
        row = []
        for k, item in enumerate(spec.split(',')):
            path, _, role = item.rpartition(':') if item.rsplit(':', 1)[-1] in ROLES else (item, '', default_roles[k])
            row.append((Image.open(path).convert('RGBA'), role))
        rows.append(row)
    for r, row in enumerate(rows):
        for im, role in row:
            w, fill = outline_px(im)
            print(f'row {r} {role}: {im.size[0]} px, dark edge px {w} ({[round(x / im.size[0] * 100, 1) for x in w]} % of canvas), fill {fill}')
    img = sheet(rows, a.tile)
    if a.ref:
        x0, y0, x1, y1 = (int(v) for v in a.ref_box.split(','))
        crop = Image.open(a.ref).convert('RGBA').crop((x0, y0, x1, y1))
        k = (img.size[1] - 24) / crop.size[1]
        crop = crop.resize((int(crop.size[0] * k), int(crop.size[1] * k)), Image.NEAREST)
        wide = Image.new('RGBA', (img.size[0] + crop.size[0] + 12, img.size[1]), BG + (255,))
        wide.alpha_composite(img, (0, 0))
        wide.alpha_composite(crop, (img.size[0], 12))
        img = wide
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out)
    print('wrote', out)


if __name__ == '__main__':
    main()
