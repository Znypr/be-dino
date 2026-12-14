#!/usr/bin/env python3
"""Phone texture memory (lead 2026-12-14): MEASURE the real texture size of every shipped low-poly dino part, instead of the
forecast's fixed assumption (tools/qa/phone_forecast.py LOWPOLY_PART_PX = 1024 for every part of every species).

Downloads each species' published model (src/shared/LowPolyDinoAssets.luau assetId) with tools/blender/fetch_roblox_mesh.py's
Asset Delivery route (read-only; key from ROBLOX_OPEN_CLOUD_KEY, never printed), reads its texture PNGs and writes
tools/qa/dino_texture_sizes.json: species -> [[w, h], ...] per textured part, plus the RGBA8 + mips MiB per species.

    python tools/qa/dino_texture_sizes.py [--cache build/phone-tex] [--only compy,raptor]
Downloads are cached under --cache (ignored build folder); the JSON is the only tracked output.
"""
import argparse
import io
import json
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'blender'))
sys.path.insert(0, str(ROOT / 'tools'))
import fetch_roblox_mesh as frm  # noqa: E402

OUT = ROOT / 'tools' / 'qa' / 'dino_texture_sizes.json'
MIB = 1024 * 1024
MIP = 4 / 3


def species_assets():
    text = (ROOT / 'src/shared/LowPolyDinoAssets.luau').read_text(encoding='utf-8')
    return {m.group(1): int(m.group(2)) for m in re.finditer(r'^\s*(\w+) = \{assetId = (\d+), version = "(\w+)"', text, re.M)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--cache', default=str(ROOT / 'build' / 'phone-tex'))
    ap.add_argument('--only', default='')
    a = ap.parse_args()
    only = set(a.only.split(',')) - {''}
    cache = Path(a.cache)
    cache.mkdir(parents=True, exist_ok=True)
    key = frm.get_key()
    if not key:
        sys.exit('ROBLOX_OPEN_CLOUD_KEY is not set')
    result = json.loads(OUT.read_text(encoding='utf-8')) if OUT.exists() else {}
    for sp, aid in species_assets().items():
        if only and sp not in only:
            continue
        d = cache / sp
        d.mkdir(exist_ok=True)
        model = d / 'model.rbxm'
        if not model.exists():
            try:
                model.write_bytes(frm.download(aid, key))
            except (RuntimeError, OSError, ValueError) as exc:
                print(f'{sp}: model {aid}: {frm.scrub(exc, key)}', file=sys.stderr)
                continue
        raw = model.read_bytes()
        ids = sorted({int(m) for payload in frm.chunks(raw) for m in frm.ID_RE.findall(payload)} - {aid})
        sizes = []
        for tid in ids:
            p = d / f'{tid}.bin'
            if not p.exists():
                try:
                    p.write_bytes(frm.download(tid, key))
                except (RuntimeError, OSError, ValueError) as exc:
                    print(f'  {sp} {tid}: {frm.scrub(exc, key)}', file=sys.stderr)
                    continue
            if p.read_bytes().startswith(b'version '):
                continue                                   # a mesh
            try:
                im = Image.open(io.BytesIO(p.read_bytes()))
                sizes.append([im.size[0], im.size[1]])
            except Exception:
                continue                                   # a mesh, not an image
        mib = sum(w * h * 4 * MIP for w, h in sizes) / MIB
        result[sp] = {'assetId': aid, 'textures': sizes, 'mib': round(mib, 2)}
        print(f'{sp}: {len(sizes)} textures {sorted(set(map(tuple, sizes)))} -> {mib:.1f} MiB')
    OUT.write_text(json.dumps(result, indent=1, sort_keys=True) + '\n', encoding='utf-8')
    print('wrote', OUT.relative_to(ROOT))


if __name__ == '__main__':
    main()
