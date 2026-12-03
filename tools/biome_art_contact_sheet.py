"""BD-1347: contact sheet of the Blender biome art (Pillow only crops, scales and lays out the renders).

    python tools/biome_art_contact_sheet.py [--art build/biome-art] [--out docs/evidence/2026-12-03-biome-art/contact-sheet.png]

Row 1: the steam vent from three angles at 100 px (the in-game read), the high view at 100 px, and the close-up at 400 px.
Row 2: the mirage shimmer strip over a sand-coloured background (at 1x and enlarged), plus the raw alpha on a checker.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SAND = (226, 196, 140)  # desert terrain colour family (BiomeRotation.Terrain desert, sunlit)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--art", default=str(ROOT / "build/biome-art"))
    ap.add_argument("--out", default=str(ROOT / "docs/evidence/2026-12-03-biome-art/contact-sheet.png"))
    a = ap.parse_args(argv)
    art = Path(a.art)
    pad = 10
    sheet = Image.new("RGB", (4 * 100 + 400 + 6 * pad, 400 + 330 + 5 * pad), (40, 40, 44))
    d = ImageDraw.Draw(sheet)
    x = pad
    for name in ("a0", "a1", "a2", "top"):
        im = Image.open(art / "preview" / ("vent_%s.png" % name)).convert("RGB").resize((100, 100), Image.LANCZOS)
        sheet.paste(im, (x, pad + 16))
        d.text((x, pad), "vent %s 100px" % name, fill=(220, 220, 220))
        x += 100 + pad
    close = Image.open(art / "preview" / "vent_close.png").convert("RGB").resize((400, 400), Image.LANCZOS)
    sheet.paste(close, (x, pad))
    d.text((x + 4, pad + 4), "close-up", fill=(255, 255, 255))
    y = 400 + 2 * pad
    mir = Image.open(art / "mirage_shimmer.png").convert("RGBA")
    bg = Image.new("RGBA", mir.size, SAND + (255,))
    over = Image.alpha_composite(bg, mir).convert("RGB")
    sheet.paste(over, (pad, y + 16))
    d.text((pad, y), "mirage over sand 1x (512x128)", fill=(220, 220, 220))
    big = over.resize((1024 // 2 + 0, 128 * 1), Image.LANCZOS)
    chk = Image.new("RGBA", mir.size, (60, 60, 64, 255))
    for cy in range(0, mir.size[1], 16):
        for cx in range(0, mir.size[0], 16):
            if (cx // 16 + cy // 16) % 2:
                ImageDraw.Draw(chk).rectangle([cx, cy, cx + 15, cy + 15], fill=(90, 90, 96, 255))
    raw = Image.alpha_composite(chk, mir).convert("RGB")
    sheet.paste(raw, (pad, y + 16 + 128 + pad + 12))
    d.text((pad, y + 16 + 128 + pad), "mirage raw alpha on checker", fill=(220, 220, 220))
    # the mirage as the game would show it: far away, small, a thin strip over open sand
    far = Image.new("RGB", (400, 160), SAND)
    small = mir.resize((256, 64), Image.LANCZOS)
    far.paste(Image.alpha_composite(Image.new("RGBA", small.size, SAND + (255,)), small).convert("RGB"), (72, 48))
    sheet.paste(far, (pad + 512 + pad, y + 16))
    d.text((pad + 512 + pad, y), "mirage at 256x64 on sand", fill=(220, 220, 220))
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(a.out)
    print("wrote", a.out)


if __name__ == "__main__":
    main()
