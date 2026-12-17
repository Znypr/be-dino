"""Vegetation HQ slice 1: turn the Blender renders/bakes of tools/blender/build_veg_hq.py into the three 512 px SurfaceAppearance maps
per MeshPart (ColorMap RGBA, NormalMap, RoughnessMap) in build/veg-hq/out/<key>/.

    python tools/veg_hq_maps.py [tree bush fern]

* Crown atlas (2 x 2 cells of 256): three leaf clumps with a soft round edge, and one opaque darker clump for the crown core.
* NEUTRAL leaves (owner 2026-12-14: a colour palette per biome, every tree a bit different): leaf colour is mostly desaturated and
  lifted to a light grey-green, so SurfaceAppearance.Color picks the hue per biome and per plant (src/shared/VegPalette.luau).
* Edge bleed: transparent pixels take the colour of the nearest leaves, so mipmaps on phones show no dark fringe.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "build", "veg-hq", "out")
SRC = os.path.join(ROOT, "build", "veg-hq", "src")
SAT_KEEP = .3  # share of the leaf saturation kept (the rest comes from the palette tint)
LEAF_LUM = .78  # mean brightness of the leaves after the lift (tint multiplies it)


def load(path, size=None):
    im = Image.open(path).convert("RGBA")
    if size and im.size != (size, size):
        im = im.resize((size, size), Image.LANCZOS)
    return np.asarray(im).astype(np.float32) / 255


def save(arr, path, mode="RGBA"):
    a = np.clip(arr * 255 + .5, 0, 255).astype(np.uint8)
    Image.fromarray(a if mode == "RGBA" else a[..., :3], "RGBA" if mode == "RGBA" else "RGB").save(path)


def neutral(rgb, alpha):
    lum = rgb @ np.array([.2126, .7152, .0722], np.float32)
    grey = lum[..., None].repeat(3, -1)
    out = grey + (rgb - grey) * SAT_KEEP
    m = alpha > .5
    mean = float(lum[m].mean()) if m.any() else .5
    return np.clip(out * (LEAF_LUM / max(mean, 1e-3)), 0, 1)


def soft_round(size):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    r = np.hypot(x - size / 2 + .5, y - size / 2 + .5) / (size / 2)
    return np.clip((1 - r) / .22, 0, 1)


def bleed(rgba, passes=24):
    rgb, a = rgba[..., :3].copy(), (rgba[..., 3] > .02).astype(np.float32)
    w = a.copy()
    acc = rgb * w[..., None]
    for _ in range(passes):
        acc_p = np.pad(acc, ((1, 1), (1, 1), (0, 0)), mode="edge")
        w_p = np.pad(w, 1, mode="edge")
        s_acc = sum(acc_p[1 + dy:acc_p.shape[0] - 1 + dy, 1 + dx:acc_p.shape[1] - 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
        s_w = sum(w_p[1 + dy:w_p.shape[0] - 1 + dy, 1 + dx:w_p.shape[1] - 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
        grow = (w == 0) & (s_w > 0)
        acc[grow] = s_acc[grow] / s_w[grow][:, None] * 1
        w[grow] = 1
        acc = np.where(w[..., None] > 0, np.where(a[..., None] > 0, rgb, acc / np.maximum(w[..., None], 1e-6)), 0)
        acc = acc * w[..., None]
    fill = np.where(w[..., None] > 0, acc / np.maximum(w[..., None], 1e-6), rgb.mean((0, 1)))
    out = rgba.copy()
    out[..., :3] = np.where(a[..., None] > 0, rgb, fill)
    return out


def crown(key):
    folder = os.path.join(OUT, key)
    cell = 256
    mask = soft_round(cell)
    color = np.zeros((512, 512, 4), np.float32)
    normal = np.zeros((512, 512, 4), np.float32)
    normal[...] = (.5, .5, 1, 1)
    rough = np.full((512, 512, 4), .75, np.float32)
    rough[..., 3] = 1
    slots = [(0, 0), (0, cell), (cell, 0), (cell, cell)]  # (row, col) top-left of cells 0..3 in image space
    leaf_mean = None
    for i, (r0, c0) in enumerate(slots):
        c = load(os.path.join(folder, f"cell{i}_c.png"), cell)
        n = load(os.path.join(folder, f"cell{i}_n.png"), cell)
        a = c[..., 3]
        rgb = neutral(c[..., :3], a)
        if leaf_mean is None:
            leaf_mean = rgb[a > .5].mean(0)
        if i < 3:
            a = a * mask
            tile = np.dstack([rgb, a])
        else:  # core: the clump over its own darker colour, opaque
            base = np.broadcast_to(leaf_mean * .72, rgb.shape)
            rgb = rgb * .85 * a[..., None] + base * (1 - a[..., None])
            tile = np.dstack([rgb, np.ones_like(a)])
            rough[r0:r0 + cell, c0:c0 + cell, :3] = .9
        color[r0:r0 + cell, c0:c0 + cell] = tile
        nn = n[..., :3] * n[..., 3:4] + np.array([.5, .5, 1], np.float32) * (1 - n[..., 3:4])
        normal[r0:r0 + cell, c0:c0 + cell, :3] = nn
    color = bleed(color)
    save(color, os.path.join(folder, "Crown_color.png"))
    save(normal, os.path.join(folder, "Crown_normal.png"), "RGB")
    save(rough, os.path.join(folder, "Crown_rough.png"), "RGB")
    if os.path.exists(os.path.join(folder, "trunk_color.png")):
        t = load(os.path.join(folder, "trunk_color.png"), 512)
        t[..., 3] = 1
        save(t, os.path.join(folder, "Trunk_color.png"))
        tn = load(os.path.join(folder, "trunk_normal.png"), 512)
        save(tn, os.path.join(folder, "Trunk_normal.png"), "RGB")
        tr = np.full((512, 512, 4), .9, np.float32)
        save(tr, os.path.join(folder, "Trunk_rough.png"), "RGB")
    print("maps", key)


def fern(key="fern"):
    folder = os.path.join(OUT, key)
    tex = os.path.join(SRC, "fern_02", "textures")
    files = os.listdir(tex)
    pick = lambda word: os.path.join(tex, next(f for f in files if word in f))  # noqa: E731
    c = load(pick("diff"), 512)
    raw = Image.open(pick("alpha"))  # Poly Haven alpha maps are 16-bit greyscale: scale by the real range, not clip at 255
    arr = np.asarray(raw).astype(np.float32)
    arr = arr / (65535.0 if arr.max() > 255 else 255.0)
    a = np.asarray(Image.fromarray((arr * 255).astype(np.uint8), "L").resize((512, 512), Image.LANCZOS)).astype(np.float32) / 255
    rgba = np.dstack([neutral(c[..., :3], a), a])
    save(bleed(rgba), os.path.join(folder, "Fern_color.png"))
    save(load(pick("nor_gl"), 512), os.path.join(folder, "Fern_normal.png"), "RGB")
    arm = load(pick("arm"), 512)  # ambient occlusion, roughness, metal in R, G, B
    save(np.dstack([arm[..., 1:2].repeat(3, -1), np.ones_like(a)]), os.path.join(folder, "Fern_rough.png"), "RGB")
    print("maps", key)


if __name__ == "__main__":
    for k in sys.argv[1:] or ["tree", "bush", "fern"]:
        fern(k) if k == "fern" else crown(k)
