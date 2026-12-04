"""Put the six views rendered by tools/voxel_dino.py into one 3x2 sheet (same layout as the
ChatGPT turnaround sheets) for side-by-side review.

Usage: python tools/voxel_contact_sheet.py build/voxel-dinos/<species>
"""
import os
import sys

from PIL import Image, ImageDraw

ORDER = [("front", "FRONT"), ("back", "BACK"), ("left", "LEFT SIDE"),
         ("right", "RIGHT SIDE"), ("top", "TOP"), ("three_quarter", "3/4 FRONT")]


def main():
    out = sys.argv[1]
    ims = [Image.open(os.path.join(out, "views", f"{n}.png")).convert("RGB") for n, _ in ORDER]
    w, h = ims[0].size
    sheet = Image.new("RGB", (w * 3, h * 2), (200, 200, 204))
    draw = ImageDraw.Draw(sheet)
    for i, (im, (_, label)) in enumerate(zip(ims, ORDER)):
        x, y = (i % 3) * w, (i // 3) * h
        sheet.paste(im, (x, y))
        draw.text((x + 12, y + 10), label, fill=(30, 30, 30))
    path = os.path.join(out, "sheet.png")
    sheet.save(path)
    print(path)


main()
