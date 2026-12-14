#!/usr/bin/env python3
"""Vegetation overlap gate for the REAL island (World V3 + toon + vegetation v2, playtest profile): trees whose crowns or trunks run into each other.

The owner saw trees growing through each other in the lab (2026-12-14; the lab moved 82 of them by hand). tools/verify_world_overlap.py only
checks solid collider boxes on the old island and lets canopies interleave on purpose; this one judges what a player SEES on today's map:

  * placements come from the real BiomePlacement run in the pinned Luau runner (tools/world_colliders.dump, world='v3', toon, veg2, and the
    jungle layer), exactly as Arena.build() places them;
  * a tree's crown is the disc of its fitted kit box: VegetationV2 fits the mesh into the kit extent x prop scale, so the crown radius is
    max(extent x, extent z) / 2 x scale; the trunk is the disc TRUNK_SHARE of that;
  * CROWN clash: two trees of similar height closer than CROWN_SHARE x (Ra + Rb) (crowns may overlap, as in a real grove, but one crown may
    not grow through the middle of the other; a tree under UNDER_SHARE of its neighbour's height stands under the canopy);
  * TRUNK clash: one tree's trunk inside the other's inner crown (distance < TRUNK_SHARE x the bigger crown + the smaller trunk).
Fails when either count is above its cap (the caps only go down).

    python tools/verify_vegetation_overlap.py --runner <luau.exe> [--list] [--json out.json] [--png out.png]
"""
from pathlib import Path
import argparse
import json
import math
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import world_colliders  # noqa: E402

TREE_LAYERS = ('tree', 'colossal')
# the same numbers as BiomePlacement.CrownRule (the placement drops the smaller tree of a clashing pair; this proves none is left)
CROWN_SHARE = .45  # centres closer than this share of the summed crown radii = one crown grows through the other
JUNGLE_SHARE = .27  # the same when either tree is a jungle-only piece (rain-forest canopies interlock)
TRUNK_SHARE = .3   # inner crown / trunk zone, as a share of the crown radius
UNDER_SHARE = .6   # a tree under this share of its neighbour's height stands under the canopy: only the trunk zone counts
CAPS = {'crown': 0, 'trunk': 0}


def trees(props, ext):
    out = []
    for p in props:
        if p['layer'] not in TREE_LAYERS or p['id'] not in ext:
            continue
        e = ext[p['id']]
        r = max(e[1], e[3]) * .5 * p['scale']
        out.append(dict(p, crown=r, height=e[2] * p['scale']))
    return out


def clashes(ts):
    """Pairs (i, j, kind, distance) on a grid (the island holds a few thousand trees)."""
    cell = max(t['crown'] for t in ts) * 2 if ts else 1
    grid = {}
    for i, t in enumerate(ts):
        grid.setdefault((math.floor(t['x'] / cell), math.floor(t['z'] / cell)), []).append(i)
    found = []
    for i, a in enumerate(ts):
        gx, gz = math.floor(a['x'] / cell), math.floor(a['z'] / cell)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((gx + dx, gz + dz), []):
                    if j <= i:
                        continue
                    b = ts[j]
                    d = math.hypot(a['x'] - b['x'], a['z'] - b['z'])
                    big, small = (a, b) if a['crown'] >= b['crown'] else (b, a)
                    if d < TRUNK_SHARE * big['crown'] + TRUNK_SHARE * .5 * small['crown']:
                        found.append((i, j, 'trunk', d))
                    elif small['height'] >= UNDER_SHARE * big['height'] and d < (
                            JUNGLE_SHARE if a.get('jungle') or b.get('jungle') else CROWN_SHARE) * (a['crown'] + b['crown']):
                        found.append((i, j, 'crown', d))
    return found


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    ap.add_argument('--list', action='store_true')
    ap.add_argument('--json')
    ap.add_argument('--png')
    a = ap.parse_args(argv)
    props, _cols, ext, _hub = world_colliders.dump(a.runner, 'playtest', world='v3', toon=True, veg2=True, jungle=True)
    ts = trees(props, ext)
    found = clashes(ts)
    counts = {k: sum(1 for f in found if f[2] == k) for k in CAPS}
    involved = len({i for f in found for i in f[:2]})
    print(f'trees {len(ts)}: crown clashes {counts["crown"]} (cap {CAPS["crown"]}), trunk clashes {counts["trunk"]} (cap {CAPS["trunk"]}), '
          f'trees involved {involved} ({100 * involved / max(1, len(ts)):.1f}%)')
    if a.list:
        for i, j, kind, d in found[:200]:
            t, u = ts[i], ts[j]
            print(f'  {kind:5} {t["id"]}@({t["x"]:.0f},{t["z"]:.0f}) r{t["crown"]:.1f}  x  {u["id"]}@({u["x"]:.0f},{u["z"]:.0f}) r{u["crown"]:.1f}  d {d:.1f}')
    if a.json:
        Path(a.json).write_text(json.dumps({'counts': counts, 'trees': len(ts), 'pairs': [
            {'a': ts[i]['id'], 'b': ts[j]['id'], 'ax': ts[i]['x'], 'az': ts[i]['z'], 'bx': ts[j]['x'], 'bz': ts[j]['z'], 'kind': k, 'd': d,
             'ra': ts[i]['crown'], 'rb': ts[j]['crown']}
            for i, j, k, d in found]}, indent=1), encoding='utf-8')
    if a.png:
        draw(ts, found, a.png)
    bad = [k for k in CAPS if counts[k] > CAPS[k]]
    if bad:
        print('FAIL: ' + ', '.join(f'{k} {counts[k]} > cap {CAPS[k]}' for k in bad))
        return 1
    print('OK')
    return 0


def draw(ts, found, out):
    from PIL import Image, ImageDraw
    size, half = 1600, 480.0
    im = Image.new('RGB', (size, size), (236, 232, 214))
    d = ImageDraw.Draw(im)
    f = size / (2 * half)
    bad = {i for x in found for i in x[:2]}
    for i, t in enumerate(ts):
        cx, cz, r = (t['x'] + half) * f, (t['z'] + half) * f, t['crown'] * f
        d.ellipse([cx - r, cz - r, cx + r, cz + r], outline=(200, 40, 40) if i in bad else (60, 130, 60), width=2 if i in bad else 1)
    im.save(out)


if __name__ == '__main__':
    sys.exit(main())
