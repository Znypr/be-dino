"""BD-1530: slots, upload and ids for the shop test v2 art in resources/ui/v3/<set>/<stem>.png.

    python tools/v3_art_slots.py names             # print the slot names (v3_<set>_<stem>)
    python tools/v3_art_slots.py slots             # add empty slots to tools/asset_slots.json, AssetSlots.luau, docs/120 (idempotent)
    python tools/v3_art_slots.py upload            # upload each PNG (Open Cloud key from the environment only), resolve the
                                                   # Decal id to an IMAGE id, save build/bd-1530/ids.json (resumable), then run
                                                   # python tools/bind_assets.py build/bd-1530/ids.json

Only the standard library plus the repo's own upload tools. The key is never printed.
"""
import json
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

ROOT = Path(__file__).resolve().parents[1]
V3 = ROOT / 'resources/ui/v3'
OUT = ROOT / 'build/bd-1530'
IDS = OUT / 'ids.json'
FAILED = OUT / 'failed.json'
LUAU = ROOT / 'src/shared/AssetSlots.luau'
JSON_PATH = ROOT / 'tools/asset_slots.json'
DOC120 = ROOT / 'docs/120-pending-owner-uploads-checklist.md'
PENDING = 'BD-1530: UI sessions read v3_* via AssetSlots.image(name) (shop test v2 art)'


def slot_of(path):
    stem = path.stem.lower().replace('-', '_')
    return f'v3_{path.parent.name}_{stem}'


def files():
    return sorted(V3.glob('*/*.png'), key=lambda p: (p.parent.name, p.name))


def cmd_names():
    for p in files():
        print(slot_of(p))
    print(f'{len(files())} names')


def cmd_slots():
    fs = files()
    data = json.loads(JSON_PATH.read_text(encoding='utf-8'))
    have = {s['name'] for s in data['slots']}
    new = [slot_of(p) for p in fs if slot_of(p) not in have]
    for n in new:
        data['slots'].append({'name': n, 'kind': 'image', 'target': 'slot', 'file': 'src/shared/AssetSlots.luau', 'key': n,
                              'group': f'Images.{n}', 'table': 'Images', 'pending': PENDING})
    JSON_PATH.write_text(json.dumps(data, indent=1) + '\n', encoding='utf-8', newline='')
    text = LUAU.read_text(encoding='utf-8')
    marker = '    -- bind:end Images'
    lines = ''.join(f'    {n} = "", -- BD-1530 {n.split("_")[1]} resources/ui/v3\n' for n in new if f'\n    {n} = ' not in text)
    if lines:
        text = text.replace(marker, lines + marker, 1)
        LUAU.write_text(text, encoding='utf-8', newline='')
    doc = DOC120.read_text(encoding='utf-8')
    sets = {}
    for p in fs:
        sets.setdefault(p.parent.name, []).append(slot_of(p))
    rows = []
    for s, names in sets.items():
        if f'Images.{names[0]}`' in doc:
            continue
        toks = '<br>'.join(f'`src/shared/AssetSlots.luau:Images.{n}`' for n in names)
        rows.append(f'| Shop test v2 art, set `{s}` ({len(names)} PNGs, owner-approved 2026-12-14) | [BD-1530](kanban/rows/BD-1530.md) | owner mock | '
                    f'`resources/ui/v3/{s}/` | RGBA PNG, uploaded as Image | not yet: UI sessions read `AssetSlots.image` | AUTO (`tools/v3_art_slots.py upload`) | '
                    f'{toks}<br>names: {", ".join(names)} |')
    if rows:
        anchor = 'Note: the older fx-v2 smoke'
        i = doc.index(anchor)
        doc = doc[:i].rstrip('\n') + '\n' + '\n'.join(rows) + '\n\n' + doc[i:]
        DOC120.write_text(doc, encoding='utf-8', newline='')
    print(f'{len(new)} slots added, {len(rows)} docs/120 rows added')


def cmd_upload():
    import roblox_asset_upload as up
    import decal_image_ids as di
    key = up.get_key()
    if not key:
        print('ROBLOX_OPEN_CLOUD_KEY not set', file=sys.stderr)
        return 1
    creator = up.load_creator()
    OUT.mkdir(parents=True, exist_ok=True)
    ids = json.loads(IDS.read_text(encoding='utf-8')) if IDS.exists() else {}
    failed = {}
    for p in files():
        n = slot_of(p)
        if n in ids:
            continue
        try:
            entry = up.upload_one(str(p), up.clean_name(n, n), 'Be Dino! shop test v2 art (BD-1530)', creator, key, log=lambda *_: None)
            image = di.image_id(entry['assetId'], key)
            ids[n] = image
            print(f'ok {n} decal={entry["assetId"]} image={image} moderation={entry["moderation"]}', flush=True)
        except Exception as exc:  # noqa: BLE001
            failed[n] = up.scrub(exc, key)[:300]
            print(f'FAIL {n}: {failed[n]}', flush=True)
        IDS.write_text(json.dumps(ids, indent=1) + '\n', encoding='utf-8')
        FAILED.write_text(json.dumps(failed, indent=1) + '\n', encoding='utf-8')
        time.sleep(3)
    print(f'{len(ids)} ids, {len(failed)} failed')
    return 0 if not failed else 2


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    fn = {'names': cmd_names, 'slots': cmd_slots, 'upload': cmd_upload}.get(cmd)
    if not fn:
        print(__doc__)
        sys.exit(1)
    sys.exit(fn() or 0)
