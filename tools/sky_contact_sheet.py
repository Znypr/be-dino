"""BD-1355: contact sheet of the Blender biome skyboxes (Pillow only crops, scales and lays out the renders).

    python tools/sky_contact_sheet.py [--sky build/sky] [--out build/sky/contact-sheet.png] [--cell 160] [--studio DIR]

One row per biome: the four side faces in ring order (Lf Ft Rt Bk, so a seam shows where two faces meet), the Up face, the Dn
face, and a small panorama of the ring's upper halves (the thumbnail read). With --studio, the row ends
with that biome's Studio capture (first JPG in DIR whose name starts with the biome id) for the side-by-side check.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ORDER = ["meadow", "jungle", "desert", "tundra", "volcano"]
RING = ["Lf", "Ft", "Rt", "Bk"]


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--sky", default=str(ROOT / "build/sky"))
    ap.add_argument("--out", default=str(ROOT / "build/sky/contact-sheet.png"))
    ap.add_argument("--cell", type=int, default=160)
    ap.add_argument("--studio", default="")
    a = ap.parse_args(argv)
    sky, cell, pad, label = Path(a.sky), a.cell, 6, 70
    studio = Path(a.studio) if a.studio else None
    thumb_w = cell * 2
    cols_w = label + 6 * (cell + pad) + thumb_w + pad + (cell * 16 // 9 + pad if studio else 0)
    sheet = Image.new("RGB", (cols_w, len(ORDER) * (cell + pad) + pad), (40, 40, 44))
    draw = ImageDraw.Draw(sheet)
    for r, biome in enumerate(ORDER):
        y = pad + r * (cell + pad)
        draw.text((6, y + cell // 2 - 6), biome, fill=(240, 240, 240))
        faces = {f: Image.open(sky / biome / ("sky_%s_%s.png" % (biome, f))).convert("RGB") for f in RING + ["Up", "Dn"]}
        x = label
        for f in RING + ["Up", "Dn"]:
            sheet.paste(faces[f].resize((cell, cell), Image.LANCZOS), (x, y))
            x += cell + pad
        # thumbnail: the ring's upper halves side by side, scaled down hard (the size the owner sees on the board)
        size = faces["Ft"].width
        ring = Image.new("RGB", (size * 4, size // 2))
        for i, f in enumerate(RING):
            ring.paste(faces[f].crop((0, 0, size, size // 2)), (i * size, 0))
        sheet.paste(ring.resize((thumb_w, cell), Image.LANCZOS), (x, y))
        x += thumb_w + pad
        if studio:
            shots = sorted(studio.glob(biome + "*.jpg"))
            if shots:
                shot = Image.open(shots[0]).convert("RGB")
                sheet.paste(shot.resize((cell * 16 // 9, cell), Image.LANCZOS), (x, y))
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.suffix.lower() in (".jpg", ".jpeg"):
        sheet.save(out, quality=86)
    else:
        sheet.save(out)
    print("SHEET", out)


if __name__ == "__main__":
    main()
