#!/usr/bin/env python3
"""BD-1424: join the gold texture uploads into species -> MeshPart name -> image id (writes tools/gold_bake_images.json).

    python tools/gold_bake_map.py build/gold-bake/images.txt     # images.txt = "<decalId> <imageId>" lines from tools/decal_image_ids.py

Reads tools/gold_bake_sources.json (part names) and docs/evidence/roblox-uploads.json (decal id -> uploaded file name
gold_<species>_<safe part>.png, see tools/gold_bake.py). Exit 1 if any part of a species that has uploads is missing.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from gold_bake import safe  # noqa: E402


def main(argv):
    decal_to_image = {}
    for line in Path(argv[0]).read_text(encoding="utf-8").split("\n"):
        bits = line.split()
        if len(bits) == 2 and bits[0].isdigit() and bits[1].isdigit():
            decal_to_image[bits[0]] = bits[1]
    file_to_image = {}
    for row in json.loads((ROOT / "docs" / "evidence" / "roblox-uploads.json").read_text(encoding="utf-8")):
        if row.get("assetId") in decal_to_image:
            file_to_image[row["file"]] = decal_to_image[row["assetId"]]
    sources = {k: v for k, v in json.loads((ROOT / "tools" / "gold_bake_sources.json").read_text(encoding="utf-8")).items() if not k.startswith("_")}
    out, ok = {}, True
    for species, parts in sources.items():
        got = {part: file_to_image.get(f"gold_{species}_{safe(part)}.png") for part in parts}
        if not any(got.values()):
            continue
        missing = [p for p, v in got.items() if not v]
        if missing:
            print("ERROR %s: no gold image for %s" % (species, ", ".join(missing)), file=sys.stderr)
            ok = False
        out[species] = {p: v for p, v in got.items() if v}
    (ROOT / "tools" / "gold_bake_images.json").write_text(json.dumps(out, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    print("gold images: %d species, %d parts" % (len(out), sum(len(v) for v in out.values())))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
