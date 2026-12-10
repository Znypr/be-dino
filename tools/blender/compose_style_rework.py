#!/usr/bin/env python3
"""BD-1390: side-by-side evidence pictures for the volcano style rework (Pillow; lays out existing pictures, draws no art).

    python tools/blender/compose_style_rework.py --audit <dir with 01-..04- jpgs> --work build/style-rework --out docs/evidence/2026-12-11-style-rework

Per piece: [Studio picture of the original (BD-1390 audit)] [Blender render of the original mesh + texture] [Blender render of the
new piece on volcano ground] [the uploaded asset read back from Roblox, neutral light]. Writes <out>/<nn>-<name>.jpg.
"""
import argparse
import os

from PIL import Image, ImageDraw

H = 420
PIECES = [
    ("01-volcano-crystals", "01-volcano-closeup-crystals-green-tree.jpg", "107214976859144", "volcano_crystals_v2", "119734351958287"),
    ("02-volcano-charred-tree", "01-volcano-closeup-crystals-green-tree.jpg", "136574200915810", "volcano_charred_tree_v2",
     "104595982603890"),
    ("03-lagoon-arch-volcano", "04-volcano-arch-flat-basalt.jpg", "98605517737411", "lagoon_arch_volcano", "110169860316149"),
]


def fit(path):
    im = Image.open(path).convert("RGB")
    return im.resize((round(im.width * H / im.height), H), Image.LANCZOS)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--audit", required=True)
    ap.add_argument("--work", default="build/style-rework")
    ap.add_argument("--out", default="docs/evidence/2026-12-11-style-rework")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    for nn, studio, old, name, new in PIECES:
        cols = [
            ("Studio: original in game", os.path.join(a.audit, studio)),
            ("Blender: original %s" % old, os.path.join(a.work, "orig", old, "orig_a.png")),
            ("Blender: new %s" % name, os.path.join(a.work, "out", "render_%s_a.png" % name)),
            ("Read back from Roblox: %s" % new, os.path.join(a.work, "new", new, "orig_a.png")),
        ]
        ims = [fit(p) for _, p in cols]
        sheet = Image.new("RGB", (sum(i.width for i in ims) + 10 * (len(ims) + 1), H + 44), (24, 24, 24))
        d = ImageDraw.Draw(sheet)
        x = 10
        for (label, _), im in zip(cols, ims):
            sheet.paste(im, (x, 34))
            d.text((x, 10), label, fill=(240, 240, 240))
            x += im.width + 10
        path = os.path.join(a.out, nn + ".jpg")
        sheet.save(path, quality=86)
        print(path)


if __name__ == "__main__":
    main()
