#!/usr/bin/env python3
"""BD-1390: evidence pictures for the flower tree without its turf disc (Pillow; lays out existing renders, draws no art).

    python tools/blender/compose_flower_disc.py --work build/flower-disc/out --out docs/evidence/2026-12-11-flower-tree-disc

01-before-after-<view>.jpg: Blender render of the published original (left) and of the rework (right), same camera, meadow ground,
back faces culled like Roblox. 02-readback.jpg: the uploaded asset downloaded back from Roblox (render_readback_culled.py), no ground.
"""
import argparse
import os

from PIL import Image, ImageDraw

H = 480


def fit(path):
    im = Image.open(path).convert("RGB")
    return im.resize((round(im.width * H / im.height), H), Image.LANCZOS)


def row(paths, labels, out):
    ims = [fit(p) for p in paths]
    sheet = Image.new("RGB", (sum(i.width for i in ims) + 8 * (len(ims) - 1), H + 28), (30, 30, 30))
    d = ImageDraw.Draw(sheet)
    x = 0
    for im, lab in zip(ims, labels):
        sheet.paste(im, (x, 28))
        d.text((x + 6, 8), lab, fill=(235, 235, 235))
        x += im.width + 8
    sheet.save(out, quality=88)
    print("wrote", out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    for i, view in enumerate(("a", "b", "foot", "footlow1", "footlow2"), 1):
        row([os.path.join(a.work, "render_before_%s.png" % view), os.path.join(a.work, "render_after_%s.png" % view)],
            ["before: 77092440397911 (turf disc + mushrooms)", "after: rework, roots into the ground"],
            os.path.join(a.out, "01-before-after-%d-%s.jpg" % (i, view)))
    row([os.path.join(a.work, "readback_above.png"), os.path.join(a.work, "readback_side.png")],
        ["read back 98626848596470 (single-sided, no ground)", "read back, low side view at the foot"],
        os.path.join(a.out, "02-readback.jpg"))


if __name__ == "__main__":
    main()
