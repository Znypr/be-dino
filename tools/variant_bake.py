#!/usr/bin/env python3
"""Mutation variant bake (pilot, lead brief 2026-12-13; OWNER "can we do this for mutations?"): generalises tools/gold_bake.py (BD-1424).

gold_bake pushes every pixel onto ONE ramp. Here every texel is first put in a REGION, and each region gets its own colour role per
variant (tools/variant_palettes.json), like the reference buffalo (fur, horns and bells each recoloured on their own):
    eye     near-black eyes + their white glints          -> never touched
    accent  grey/dark claws (horns, spikes, plates)        -> the variant's accent colour
    belly   the cream underside                           -> the variant's belly colour
    body    everything else (the species colour)           -> the variant's body colour or a 3D gradient, plus optional sparkle
The source VALUE is kept: a texel's luma relative to its region's mean luma scales the new colour, so baked shading, stripes and
soft edges survive and only hue / saturation change. Gradients and sparkle read the baked model-space position maps
(tools/blender/compy_variants.py --bake-pos), so they run across head, body and tail without breaking at UV seams.

    python tools/variant_bake.py --bake                 # Compy V4 textures -> build/variant-bake/compy/<variant>/<part>.png
    python tools/variant_bake.py --sheet [--ref FRAME]  # build/variant-bake/shots/*.png -> sheet.png + phone.png (--ref: local only)
    python tools/variant_bake.py --scale                # upload count for the full rollout (species x variants x parts)
    python tools/variant_bake.py --selftest
Output is build/ (ignored). Nothing is uploaded.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
PALETTES = ROOT / "tools" / "variant_palettes.json"
TEX = ROOT / "assets" / "blender" / "creatures" / "textures" / "compy_v4"
OUT = ROOT / "build" / "variant-bake"
PARTS = ["body", "head", "leftarm", "leftleg", "rightarm", "rightleg", "tail"]
AXIS = {"x": 0, "y": 1, "z": 2}


def hsl_parts(rgb: np.ndarray):
    mx, mn = rgb.max(axis=-1), rgb.min(axis=-1)
    light = (mx + mn) / 510.0
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1), 0.0)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    d = np.maximum(mx - mn, 1e-6)
    hue = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    return mx, sat, light, hue


def regions(rgb: np.ndarray) -> dict[str, np.ndarray]:
    """Boolean masks per region (they never overlap)."""
    mx, sat, light, hue = hsl_parts(rgb)
    eye = ((mx < 70) & (sat < 0.6)) | ((light > 0.86) & (sat < 0.10))
    accent = ~eye & (mx < 170) & (sat < 0.22)
    belly = ~eye & ~accent & (hue >= 15) & (hue <= 55) & (sat < 0.42) & (light > 0.5)
    body = ~eye & ~accent & ~belly
    return {"eye": eye, "accent": accent, "belly": belly, "body": body}


def luma(rgb: np.ndarray) -> np.ndarray:
    return 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]


def colour_field(spec, pos: np.ndarray, shape) -> np.ndarray:
    """(H, W, 3) target colour: a flat [r,g,b] or a gradient along a model axis (stretched over 10-90 % of that axis)."""
    if isinstance(spec, dict):
        a, b = np.array(spec["from"], np.float32), np.array(spec["to"], np.float32)
        t = pos[..., AXIS[spec.get("axis", "z")]]
        t = np.clip((t - 0.1) / 0.8, 0, 1)[..., None]
        return a + (b - a) * t
    return np.broadcast_to(np.array(spec, np.float32), shape + (3,)).copy()


def sparkle_mask(pos: np.ndarray, share: float, cells: int = 140) -> np.ndarray:
    """Deterministic 3D hash: a texel sparkles when its model-space cell's hash falls under `share` (seam-free, same on every part)."""
    q = np.floor(pos[..., :3] * cells).astype(np.int64)
    h = (q[..., 0] * 73856093) ^ (q[..., 1] * 19349663) ^ (q[..., 2] * 83492791)
    h = (h ^ (h >> 13)) * 1274126177
    r = ((h >> 8) & 0xFFFF) / 65535.0
    return r < share


def recolour(rgba: np.ndarray, pos: np.ndarray, var: dict) -> np.ndarray:
    if var.get("keep"):
        return rgba.copy()
    rgb = rgba[..., :3].astype(np.float32)
    masks = regions(rgb)
    out = rgb.copy()
    lum = luma(rgb)
    shape = rgb.shape[:2]
    for name in ("body", "belly", "accent"):
        m = masks[name]
        if name not in var or not m.any():
            continue
        target = colour_field(var[name], pos, shape)
        rel = lum / max(float(lum[m].mean()), 1.0)            # the value the source had, relative to its region
        out[m] = np.clip(target[m] * np.clip(rel[m], 0.35, 1.6)[:, None], 0, 255)
    if var.get("sparkle", 0) > 0:
        sp = sparkle_mask(pos, float(var["sparkle"])) & masks["body"]
        out[sp] = np.array(var.get("sparkle_rgb", [255, 255, 255]), np.float32)
    return np.concatenate([out.astype(np.uint8), rgba[..., 3:4]], axis=-1)


def palettes() -> dict:
    return {k: v for k, v in json.loads(PALETTES.read_text(encoding="utf-8")).items() if not k.startswith("_")}


def bake() -> int:
    pals = palettes()
    for part in PARTS:
        src = np.asarray(Image.open(TEX / f"compy_v4_{part}.png").convert("RGBA"))
        pos_path = OUT / "pos" / f"{part}.npy"
        if not pos_path.exists():
            print("ERROR: no position map %s: run tools/blender/compy_variants.py --bake-pos first" % pos_path, file=sys.stderr)
            return 1
        pos = np.load(pos_path)
        if pos.shape[:2] != src.shape[:2]:
            print("ERROR: %s position map %s vs texture %s" % (part, pos.shape, src.shape), file=sys.stderr)
            return 1
        for key, var in pals.items():
            dst = OUT / "compy" / key / f"{part}.png"
            dst.parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(recolour(src, pos, var), "RGBA").save(dst)
    m = regions(np.asarray(Image.open(TEX / "compy_v4_head.png").convert("RGB")).astype(np.float32))
    print("baked %d variants x %d parts -> %s (head regions: %s)" % (len(pals), len(PARTS), (OUT / "compy").relative_to(ROOT),
          {k: round(float(v.mean()), 3) for k, v in m.items()}))
    return 0


def label(img: Image.Image, text: str) -> None:
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("arialbd.ttf", 22)
    except OSError:
        font = ImageFont.load_default()
    d.rectangle([0, 0, img.size[0], 30], fill=(30, 30, 30))
    d.text((8, 3), text, fill=(255, 255, 255), font=font)


def sheet(ref: str | None) -> int:
    pals = palettes()
    shots = [(k, v["name"], OUT / "shots" / f"{k}.png") for k, v in pals.items() if (OUT / "shots" / f"{k}.png").exists()]
    if not shots:
        print("ERROR: no shots in build/variant-bake/shots", file=sys.stderr)
        return 1
    w, h = 300, 220
    cols = 4
    rows = (len(shots) + cols - 1) // cols
    grid = Image.new("RGB", (cols * w, rows * h), (0, 0, 0))
    for i, (_k, name, p) in enumerate(shots):
        im = Image.open(p).convert("RGB").resize((w, h), Image.LANCZOS)
        label(im, f"{i + 1} {name}")
        grid.paste(im, ((i % cols) * w, (i // cols) * h))
    out = grid
    if ref:
        r = Image.open(ref).convert("RGB")
        r = r.resize((int(r.size[0] * grid.size[1] / r.size[1]), grid.size[1]), Image.LANCZOS)
        out = Image.new("RGB", (grid.size[0] + r.size[0] + 10, grid.size[1]), (0, 0, 0))
        out.paste(grid, (0, 0))
        out.paste(r, (grid.size[0] + 10, 0))
    sheet_name = "sheet-with-ref-LOCAL.png" if ref else "sheet.png"
    out.save(OUT / sheet_name)
    # phone check: the whole shot at 120 x 88 px (the dino about 60 px tall, as in a pen or the Index on a phone), shown 2x nearest
    pw, ph = 120, 88
    phone = Image.new("RGB", (len(shots) * pw * 2, ph * 2 + 24), (20, 20, 20))
    for i, (_k, name, p) in enumerate(shots):
        im = Image.open(p).convert("RGB").resize((pw, ph), Image.LANCZOS).resize((pw * 2, ph * 2), Image.NEAREST)
        phone.paste(im, (i * pw * 2, 24))
        ImageDraw.Draw(phone).text((i * pw * 2 + 4, 6), name, fill=(255, 255, 255))
    phone.save(OUT / "phone.png")
    print("wrote", (OUT / sheet_name).relative_to(ROOT), "and", (OUT / "phone.png").relative_to(ROOT))
    return 0


def scale() -> int:
    src = {k: v for k, v in json.loads((ROOT / "tools" / "gold_bake_sources.json").read_text(encoding="utf-8")).items() if not k.startswith("_")}
    species = len(src)
    parts = sum(len(v) for v in src.values())
    variants = sum(1 for v in palettes().values() if not v.get("keep") and not v.get("idea"))
    print(f"species {species}, part textures {parts} (avg {parts / species:.1f} per species)")
    print(f"variants that ship (base and ideas excluded): {variants} -> uploads {parts * variants} "
          f"(gold alone was {parts}); with the 2 idea variants: {parts * (variants + 2)}")
    return 0


def selftest() -> int:
    px = np.array([[[20, 20, 22, 255], [250, 250, 250, 255], [110, 104, 100, 255], [222, 202, 172, 255], [120, 210, 100, 255]]], np.uint8)
    m = regions(px[..., :3].astype(np.float32))
    assert m["eye"][0, 0] and m["eye"][0, 1], "black eye and white glint are eye"
    assert m["accent"][0, 2], "grey claw is accent"
    assert m["belly"][0, 3], "cream is belly"
    assert m["body"][0, 4], "green is body"
    pos = np.full((1, 5, 4), 0.5, np.float32)
    out = recolour(px, pos, {"body": [255, 0, 0], "belly": [0, 0, 255], "accent": [0, 255, 0]})
    assert out[0, :2].tolist() == px[0, :2].tolist(), "eyes untouched"
    assert out[0, 4, 0] > 200 and out[0, 4, 1] < 40, "body goes to the body colour: %s" % out[0, 4]
    assert out[0, 3, 2] > 200 and out[0, 3, 0] < 40, "belly goes to the belly colour"
    assert out[0, 2, 1] > 200, "claw goes to the accent colour"
    assert recolour(px, pos, {"keep": True}).tolist() == px.tolist(), "base keeps everything"
    two = np.array([[[120, 210, 100, 255], [60, 105, 50, 255]]], np.uint8)
    o2 = recolour(two, np.full((1, 2, 4), 0.5, np.float32), {"body": [200, 100, 50]}).astype(int)
    assert o2[0, 0, 0] > o2[0, 1, 0] * 1.5, "a darker source texel stays darker (value kept): %s" % o2
    print("variant_bake selftest ok")
    return 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--bake", action="store_true")
    ap.add_argument("--sheet", action="store_true")
    ap.add_argument("--ref", help="LOCAL ONLY third-party reference frame pasted beside the sheet (never commit the result)")
    ap.add_argument("--scale", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args(argv)
    if a.selftest:
        return selftest()
    if a.bake:
        return bake()
    if a.sheet:
        return sheet(a.ref)
    if a.scale:
        return scale()
    ap.print_help()
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
