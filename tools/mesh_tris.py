"""Real triangle counts of the meshes in the repo (BD-1349) and the table the phone budget estimator reads (tools/mesh_tris.json).

Readers: binary FBX (Blender exports in assets/blender/world), OBJ and GLB/glTF, all offline, pure Python, no Blender needed.
Triangles of a polygon with n corners = n - 2 (what Blender's triangulate gives, and what Roblox draws).

tools/mesh_tris.json:
  shipped  kit id (or WorldFill key) -> {tris, source, how}: the mesh the V3 playtest scene really draws. Overrides the flat GEN_TRIS estimate in
           tools/estimate_world_budget.py. A Roblox generate_mesh asset has NO repo file, so those ids appear here only after somebody measured the
           published mesh (how = "studio"); until then the estimator keeps GEN_TRIS for them and says so.
  fallback kit id -> {tris, source}: the repo FBX of an id that is drawn by a generated mesh when it loads (the model that shows if the load fails).
           Informative only, never used as the scene count.
Usage: python tools/mesh_tris.py --write | --check | FILE...
"""
from pathlib import Path
import argparse, json, re, struct, sys, zlib
ROOT = Path(__file__).resolve().parents[1]
TABLE = ROOT / 'tools' / 'mesh_tris.json'
FBX_DIR = 'assets/blender/world/fbx'


def fbx_tris(data):
    """Triangles of a binary FBX: every Geometry node's PolygonVertexIndex (a negative index ends a polygon)."""
    assert data[:18] == b'Kaydara FBX Binary', 'not a binary FBX'
    ver = struct.unpack_from('<I', data, 23)[0]
    wide = ver >= 7500
    total, stack_end = 0, len(data)

    def prop(pos):
        t = chr(data[pos]); pos += 1
        sizes = {'Y': 2, 'C': 1, 'I': 4, 'F': 4, 'D': 8, 'L': 8}
        if t in sizes:
            return None, pos + sizes[t]
        if t in 'SR':
            n = struct.unpack_from('<I', data, pos)[0]
            return None, pos + 4 + n
        n, enc, clen = struct.unpack_from('<III', data, pos); pos += 12
        w = {'f': 4, 'd': 8, 'l': 8, 'i': 4, 'b': 1}[t]
        raw = data[pos:pos + clen]
        if enc == 1:
            raw = zlib.decompress(raw)
        val = struct.unpack('<%d%s' % (n, 'i' if t == 'i' else 'b'), raw) if t in 'ib' else None
        return val, pos + clen

    def nodes(pos, end, parent):
        nonlocal total
        while pos < end:
            if wide:
                eo, npr, plen, nl = struct.unpack_from('<QQQB', data, pos); pos += 25
            else:
                eo, npr, plen, nl = struct.unpack_from('<IIIB', data, pos); pos += 13
            if eo == 0:
                return
            name = data[pos:pos + nl].decode('ascii', 'replace'); pos += nl
            p = pos
            if name == 'PolygonVertexIndex' and parent == 'Geometry':
                vals, _ = prop(p)
                n = 0
                for v in vals:
                    n += 1
                    if v < 0:
                        total += n - 2
                        n = 0
            else:
                nodes(pos + plen, eo, name)
            pos = eo

    nodes(27, len(data), '')
    return total


def obj_tris(text):
    t = 0
    for line in text.splitlines():
        if line.startswith('f '):
            t += max(0, len(line.split()) - 3)
    return t


def glb_tris(data):
    if data[:4] == b'glTF':
        n = struct.unpack_from('<I', data, 12)[0]
        doc = json.loads(data[20:20 + n])
    else:
        doc = json.loads(data)
    t = 0
    for m in doc.get('meshes', []):
        for pr in m['primitives']:
            if pr.get('mode', 4) != 4:
                continue
            acc = doc['accessors'][pr['indices']] if 'indices' in pr else doc['accessors'][pr['attributes']['POSITION']]
            t += acc['count'] // 3
    return t


def count(path):
    p = Path(path)
    ext = p.suffix.lower()
    if ext == '.fbx':
        return fbx_tris(p.read_bytes())
    if ext == '.obj':
        return obj_tris(p.read_text(errors='ignore'))
    if ext in ('.glb', '.gltf'):
        return glb_tris(p.read_bytes())
    raise ValueError('unsupported mesh file: %s' % p)


def kit_tris():
    """kit id -> triangles recorded in src/shared/WorldKitData.luau."""
    text = (ROOT / 'src/shared/WorldKitData.luau').read_text(encoding='utf-8')
    return {m.group(1): int(m.group(2)) for m in re.finditer(r'(world_\w+)=\{kind="\w+",[^}]*?triangles=(\d+)', text)}


def build(gen_ids):
    """The table for the kit ids that have a repo FBX. gen_ids = kit ids drawn by a generated mesh (their FBX is the fallback only)."""
    shipped, fallback = {}, {}
    for kid in sorted(kit_tris()):
        f = ROOT / FBX_DIR / (kid + '.fbx')
        if not f.exists():
            continue
        entry = dict(tris=count(f), source=FBX_DIR + '/' + kid + '.fbx')
        if kid in gen_ids:
            fallback[kid] = entry
        else:
            shipped[kid] = dict(entry, how='fbx')
    return shipped, fallback


def load():
    return json.loads(TABLE.read_text(encoding='utf-8')) if TABLE.exists() else dict(shipped={}, fallback={})


def gen_ids_from_source():
    text = (ROOT / 'src/shared/WorldGeneratedMeshes.luau').read_text(encoding='utf-8')
    ids = set(re.findall(r'(world_\w+)\s*=\s*"\w+"', text))  # KitMap (TREES) values and BARE keys
    ids |= set(re.findall(r'(world_\w+)\s*=\s*true', text))
    return ids


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('files', nargs='*')
    ap.add_argument('--write', action='store_true', help='rebuild tools/mesh_tris.json from the repo FBX (keeps the "studio" measurements)')
    ap.add_argument('--check', action='store_true', help='fail when the table is out of date or disagrees with WorldKitData triangles')
    a = ap.parse_args()
    for f in a.files:
        print(f, count(f))
    if not (a.write or a.check):
        return
    shipped, fallback = build(gen_ids_from_source())
    old = load()
    for k, v in old.get('shipped', {}).items():
        if v.get('how') == 'studio':
            shipped[k] = v
    new = dict(note='BD-1349: real triangle counts. See tools/mesh_tris.py. "shipped" overrides the GEN_TRIS estimate, "fallback" is informative.', shipped=shipped, fallback=fallback)
    kt = kit_tris()
    bad = [(k, v['tris'], kt[k]) for k, v in list(shipped.items()) + list(fallback.items()) if k in kt and v.get('how') != 'studio' and v['tris'] != kt[k]]
    for k, got, rec in bad:
        print('MISMATCH %s: FBX %d vs WorldKitData %d' % (k, got, rec))
    if a.write:
        TABLE.write_text(json.dumps(new, indent=1, sort_keys=True) + '\n', encoding='utf-8')
        print('wrote %s: %d shipped, %d fallback' % (TABLE.name, len(shipped), len(fallback)))
    else:
        if old != new or bad:
            sys.exit('tools/mesh_tris.json is out of date: run python tools/mesh_tris.py --write')
        print('mesh_tris.json OK: %d shipped, %d fallback' % (len(shipped), len(fallback)))


if __name__ == '__main__':
    main()
