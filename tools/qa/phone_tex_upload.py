#!/usr/bin/env python3
"""Upload the phone dino textures (build/phone-tex/upload/*.png) through tools/roblox_asset_upload.py, at most 5 files per run as that
tool allows, with a pause between runs. Resume-safe: a file already in docs/evidence/roblox-uploads.json is skipped. Then turns the decal ids
into image ids (tools/decal_image_ids.py) into build/phone-tex/images.txt for tools/qa/phone_dino_textures.py --map.

    python tools/qa/phone_tex_upload.py            # dry run: lists what would be sent
    python tools/qa/phone_tex_upload.py --upload
"""
import json
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UP = ROOT / 'build' / 'phone-tex' / 'upload'
REG = ROOT / 'docs' / 'evidence' / 'roblox-uploads.json'


def registry():
    return json.loads(REG.read_text(encoding='utf-8')) if REG.exists() else []


def main():
    send = '--upload' in sys.argv
    done = {Path(r['file']).name for r in registry() if r.get('assetId')}
    todo = [p for p in sorted(UP.glob('phone_*.png')) if p.name not in done]
    print(f'{len(todo)} to upload, {len(done & {p.name for p in UP.glob("phone_*.png")})} already uploaded')
    if not send:
        return 0
    for i in range(0, len(todo), 5):
        batch = [str(p) for p in todo[i:i + 5]]
        r = subprocess.run([sys.executable, str(ROOT / 'tools' / 'roblox_asset_upload.py'), *batch, '--upload', '--register'],
                           capture_output=True, text=True)
        print(f'batch {i // 5 + 1}: exit {r.returncode}', flush=True)
        if r.returncode != 0:
            print(r.stdout[-800:], r.stderr[-800:], flush=True)
            return 1
        time.sleep(3)
    names = {p.name for p in UP.glob('phone_*.png')}
    decals = [r['assetId'] for r in registry() if Path(r['file']).name in names and r.get('assetId')]
    out = ROOT / 'build' / 'phone-tex' / 'images.txt'
    lines = []
    for i in range(0, len(decals), 20):
        r = subprocess.run([sys.executable, str(ROOT / 'tools' / 'decal_image_ids.py'), *decals[i:i + 20]], capture_output=True, text=True)
        lines.append(r.stdout)
        if r.returncode != 0:
            print('decal_image_ids failed:', r.stderr[-600:], flush=True)
    out.write_text(''.join(lines), encoding='utf-8')
    print(f'{len(decals)} decals -> {out.relative_to(ROOT)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
