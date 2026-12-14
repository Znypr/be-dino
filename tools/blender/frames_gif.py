"""Join clip_preview.py frame folders into one labelled GIF grid (max 2 columns, phone-readable).

    python tools/blender/frames_gif.py out.gif fps "Label=frames_dir" ["Label=frames_dir" ...]

Shorter clips loop inside the grid until the longest one ends.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

out, fps = sys.argv[1], int(sys.argv[2])
cells = []
for spec in sys.argv[3:]:
    label, d = spec.split("=", 1)
    frames = [Image.open(os.path.join(d, f)).convert("RGB") for f in sorted(os.listdir(d)) if f.endswith(".png")]
    cells.append((label, frames))
w, h = cells[0][1][0].size
bar = 40
cols = min(2, len(cells))
rows = (len(cells) + cols - 1) // cols
n = max(len(f) for _, f in cells)
try:
    font = ImageFont.truetype("arialbd.ttf", 22)
except OSError:
    font = ImageFont.load_default()
pages = []
for i in range(n):
    page = Image.new("RGB", (cols * w + (cols - 1) * 6, rows * (h + bar) + (rows - 1) * 6), (58, 58, 58))
    d = ImageDraw.Draw(page)
    for k, (label, frames) in enumerate(cells):
        x, y = (k % cols) * (w + 6), (k // cols) * (h + bar + 6)
        d.rectangle([x, y, x + w, y + bar], fill=(24, 24, 24))
        d.text((x + 10, y + 8), label, fill=(255, 255, 255), font=font)
        page.paste(frames[i % len(frames)], (x, y + bar))
    pages.append(page.quantize(colors=255, method=Image.Quantize.MEDIANCUT))
pages[0].save(out, save_all=True, append_images=pages[1:], duration=int(1000 / fps), loop=0, disposal=2)
print("wrote", out, len(pages), "frames", pages[0].size)
