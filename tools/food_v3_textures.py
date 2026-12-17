"""V3 food texture fixes (owner 2026-12-14), written to build/food-v3-fix/out/<key>.png for tools/blender/fix_food_v3.py:

    python tools/food_v3_textures.py

* fruit_a (apple): the white painted highlight patches are filled with the surrounding apple colour (nearest non-patch pixels).
* fruit_b (orange) and the ambers: WorldGeneratedMeshes.Food.tint is ignored on a textured MeshPart, so the tint is multiplied into the
  texture here (on the fruit/amber pixels only: leaf-green pixels keep their colour) and the tint entry is dropped from the game data.
* every other food: copied unchanged (the Blender step reads <key>.png when it exists).
"""
import os
import shutil

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ORIG = os.path.join(ROOT, "build", "food-v3-fix", "orig")
OUT = os.path.join(ROOT, "build", "food-v3-fix", "out")
ASSETS = {"berry_a": "99045170762079", "berry_b": "139581304104090", "fruit_a": "129705634874362", "fruit_b": "88917163545445",
          "egg_a": "117479980654305", "egg_b": "84298170121399", "amber_a": "89498247826218", "amber_b": "113390214356638"}
# the colours WorldGeneratedMeshes.Food carried as tint (src/shared/WorldGeneratedMeshes.luau before this fix)
TINT = {"fruit_b": (255, 165, 50), "amber_a": (255, 172, 48), "amber_b": (255, 190, 50)}


def leafy(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    return (g > 64) & (g > r * 1.25) & (g > b * 1.2)


def fill(rgb, mask, passes=60):
    """Grow the colour of the unmasked pixels into the masked ones (mean of known 8-neighbours, ring by ring)."""
    out = rgb.copy()
    known = ~mask
    for _ in range(passes):
        if known.all():
            break
        acc = np.zeros_like(out)
        cnt = np.zeros(mask.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                k = np.roll(np.roll(known, dy, 0), dx, 1)
                v = np.roll(np.roll(out, dy, 0), dx, 1)
                acc += v * k[..., None]
                cnt += k
        grow = ~known & (cnt > 0)
        out[grow] = acc[grow] / cnt[grow][:, None]
        known = known | grow
    return out


SAT, CONTRAST, GAMMA = 1.6, 1.3, 1.25


def vivid(path):
    """Owner 2026-12-14 "food is okay, but looks too pale, and flat": more saturation, more contrast, deeper shade (gamma), alpha kept."""
    im = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32)
    rgb = im[..., :3]
    lum = (rgb * np.array([.299, .587, .114], np.float32)).sum(-1, keepdims=True)
    rgb = lum + (rgb - lum) * SAT
    # contrast and depth on the brightness only, so every colour keeps its hue (per-channel gamma turned the orange red)
    new = np.clip((lum - 128) * CONTRAST + 128, 1, 255)
    new = 255 * (new / 255) ** GAMMA
    rgb = rgb * (new / np.maximum(lum, 1))
    im[..., :3] = rgb
    Image.fromarray(np.clip(im, 0, 255).astype(np.uint8), "RGBA").save(path)


def main():
    os.makedirs(OUT, exist_ok=True)
    for key, asset in ASSETS.items():
        src = os.path.join(ORIG, asset, "texture_0.png")
        dst = os.path.join(OUT, key + ".png")
        fix_one(key, src, dst)
        os.makedirs(os.path.join(OUT, "pale"), exist_ok=True)
        shutil.copyfile(dst, os.path.join(OUT, "pale", key + ".png"))  # the first approved fix, for the before/after sheet
        vivid(dst)


def fix_one(key, src, dst):
    if True:
        if key == "fruit_a":
            im = np.asarray(Image.open(src).convert("RGBA")).astype(np.float32)
            rgb = im[..., :3]
            hi, lo = rgb.max(-1), rgb.min(-1)
            patch = (lo > 170) & (hi - lo < 60)
            grown = patch.copy()
            for _ in range(4):  # include the soft edge of the patch
                grown = grown | np.roll(grown, 1, 0) | np.roll(grown, -1, 0) | np.roll(grown, 1, 1) | np.roll(grown, -1, 1)
            im[..., :3] = fill(rgb, grown)
            Image.fromarray(np.clip(im, 0, 255).astype(np.uint8), "RGBA").save(dst)
            print(key, "white patch pixels filled:", int(grown.sum()))
        elif key in TINT:
            im = np.asarray(Image.open(src).convert("RGBA")).astype(np.float32)
            rgb = im[..., :3]
            keep = leafy(rgb)
            t = np.array(TINT[key], np.float32) / 255
            im[..., :3] = np.where(keep[..., None], rgb, rgb * t)
            Image.fromarray(np.clip(im, 0, 255).astype(np.uint8), "RGBA").save(dst)
            print(key, "tint baked", TINT[key], "leaf pixels kept:", int(keep.sum()))
        else:
            shutil.copyfile(src, dst)
            print(key, "copied")


if __name__ == "__main__":
    main()
