"""Finish a picked 2D icon (ChatGPT concept the owner picked, docs/115) to the HUD icon rule of docs/267 s2 "HUD icons: one outline".

Input: an RGBA cutout (made with `rembg i -m isnet-general-use IN OUT`: never the default BRIA model, it is non-commercial).
Output: 512 x 512 RGBA where
  * the outline is ONE flat near-black #10100B band (UiTokens.Outline.icon) 30 px wide at 512, round joins: the art's own dark edge
    (measured) is recoloured to #10100B and the plate is grown by the missing width, so the total is 30 px, never doubled;
  * the outlined silhouette's longer side is 88 % of the canvas, centred;
  * the alpha edge is a clean 1.5 px anti-aliased edge (no rembg halo).
Optional --face-lift L: lifts the lightness of the art's warm reds/oranges by L (0..1) for the orange-button contrast check.

    python tools/finish_icon.py --in CUT.png --out resources/ui/v2/icons/hud-mydinos-v1.png [--face-lift 0.12]
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

SIZE, LINE, FILL = 512, 30, 0.88
INK = np.array([0x10, 0x10, 0x0B], np.float64)


def measure_own_edge(rgb, alpha):
    """Median width (px) of the dark band just inside the silhouette, sampled all round the edge via the distance transform."""
    inside = alpha > 0.5
    d = ndimage.distance_transform_edt(inside)
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    widths = []
    for k in range(1, 60):
        ring = inside & (d > k - 1) & (d <= k)
        if ring.sum() < 50:
            break
        widths.append((lum[ring] < 75).mean())
    w = 0
    for share in widths:
        if share < 0.6:
            break
        w += 1
    return w


def finish(src, out, face_lift=0.0):
    im = np.asarray(Image.open(src).convert('RGBA')).astype(np.float64)
    a = im[..., 3] / 255
    ys, xs = np.where(a > 0.5)
    im = im[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    a = im[..., 3] / 255
    own = measure_own_edge(im[..., :3], a)
    M = max(im.shape[:2])
    target = SIZE * FILL
    # final scale s: own edge becomes own*s, the plate adds add = LINE - own*s on every side; (M*s + 2*add) = target
    s = (target - 2 * LINE) / (M - 2 * own)
    add = LINE - own * s
    if add < 0:                      # the art's own edge is already thicker than the rule: no plate, plain fit
        add, s = 0.0, target / M
    w, h = round(im.shape[1] * s), round(im.shape[0] * s)
    art = Image.fromarray(im.astype(np.uint8), 'RGBA').resize((w, h), Image.LANCZOS)
    canvas = np.zeros((SIZE, SIZE, 4), np.float64)
    ox, oy = (SIZE - w) // 2, (SIZE - h) // 2
    canvas[oy:oy + h, ox:ox + w] = np.asarray(art).astype(np.float64)
    rgb, al = canvas[..., :3], canvas[..., 3] / 255
    solid = al > 0.5
    dist_out = ndimage.distance_transform_edt(~solid)       # outside: distance to the art
    dist_in = ndimage.distance_transform_edt(solid)          # inside: distance to the edge
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    # the art's own dark edge -> exact ink (only dark texels within own*s+3 px of the edge)
    edge = solid & (dist_in <= own * s + 3) & (lum < 90)
    rgb[edge] = INK
    if face_lift > 0:
        r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        warm = solid & ~edge & (r > 140) & (r > g * 1.25) & (r > b * 1.4)
        rgb[warm] = rgb[warm] + (255 - rgb[warm]) * face_lift
    # plate: round-joined band `add` px wide behind the art, anti-aliased outer edge
    plate = np.clip(add + 0.75 - dist_out, 0, 1.5) / 1.5 if add > 0 else np.zeros_like(al)
    out_a = np.maximum(al, plate)
    mix = np.clip(al, 0, 1)[..., None]
    out_rgb = rgb * mix + INK * (1 - mix)
    res = np.concatenate([np.clip(out_rgb, 0, 255), (out_a * 255)[..., None]], -1).astype(np.uint8)
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(res, 'RGBA').save(out)
    ys, xs = np.where(res[..., 3] > 128)
    fill = max(xs.max() - xs.min() + 1, ys.max() - ys.min() + 1) / SIZE
    print(f'{out}: own dark edge {own} px at source ({own * s:.1f} px at 512), plate +{add:.1f} px -> outline {own * s + add:.1f} px; fill {fill:.3f}')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--in', dest='src', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--face-lift', type=float, default=0.0)
    a = ap.parse_args()
    finish(a.src, a.out, a.face_lift)
