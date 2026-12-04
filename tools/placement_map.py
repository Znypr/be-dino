#!/usr/bin/env python3
"""BD-1321 top-down placement map of the playtest island (World V3 + toon + vegetation v2), no Studio needed.

Runs the REAL BiomePlacement in the pinned Luau runtime (tools/world_colliders.dump) and reports:
  * placements per layer;
  * Clark-Evans R of the trees (mean nearest-neighbour distance / the value of a random scatter of the same density):
    R ~ 1 = random scatter ("polka dots"), R < 1 = clustered, R > 1 = evenly spaced (docs/251 s1.2: cluster, never scatter);
  * the share of trees that stand in a group (a neighbour within GROUP studs) and the group sizes;
  * open share: land cells (8 x 8 studs, inside the placed area, off the paths) that no tree crown, shrub or rock covers (docs/251 s3).
With --png it also draws the map (trees by crown size, shrubs, rocks, paths) for the evidence folder.

    python tools/placement_map.py --runner <luau.exe> [--png out.png] [--json out.json]
"""
from pathlib import Path
import argparse
import json
import math
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import world_colliders  # noqa: E402

GROUP = 14.0   # studs: a tree with another tree trunk this close stands in a group
CELL = 8.0     # studs: open-share grid
PLAZA_MARGIN = 25.0   # studs beyond the plaza edge that stay clear (keep-out ring = plaza + 12)
TREE_LAYERS = ('tree', 'colossal')


def _mul32(a, b):
    lo, hi = a % 65536, a // 65536
    return (lo * b + ((hi * b) % 65536) * 65536) % 4294967296


def lhash(*vals):
    """BiomePlacement.hash (Luau) in Python: FNV-style 32-bit mix of integers, result in [0, 1)."""
    h = 2166136261
    for v in vals:
        h = _mul32((h ^ (math.floor(v) % 4294967296)), 16777619)
    h = _mul32(h ^ (h >> 15), 2246822519)
    h = h ^ (h >> 13)
    return h / 4294967296


def slot_group(i):
    """VegetationV2 slotGroup (which kit group a slot id belongs to)."""
    if i.startswith('world_tree_'):
        return 'tree'
    if i in ('world_bush_a', 'world_bush_b'):
        return 'bush'
    if i == 'world_mushrooms_a':
        return 'small'
    if i in ('world_fern_a', 'world_fern_b', 'world_horsetail_a'):
        return 'leafy'
    if i == 'world_flowers_a':
        return 'flowers'
    if i in ('world_grass_a', 'world_grass_b'):
        return 'grass'
    return None


def kit_density(biome):
    """VegetationV2.KitDensity, read from the Luau source so the two never drift."""
    text = (ROOT / 'src' / 'shared' / 'VegetationV2.luau').read_text(encoding='utf-8')
    m = re.search(r'%s = table\.freeze\(\{([^}]*)\}\)' % biome, text)
    return {k: float(v) for k, v in re.findall(r'(\w+) = ([0-9.]+)', m.group(1))} if m else None


def hide_for_biome(props, biome):
    """The placements a biome still shows (VegetationV2.kitHidden: collider-free groups and standing trees thin out; the rest always show)."""
    props = [p for p in props if biome == 'jungle' or not p.get('jungle')]   # BD-1381: the jungle-only layer shows only in the jungle
    d = kit_density(biome) if biome != 'meadow' else None
    if not d:
        return list(props)
    out = []
    for p in props:
        g = slot_group(p['id'])
        keep = d.get(g) if g else None
        if keep is None or p['layer'] in ('log', 'colossal'):
            out.append(p)
            continue
        roll = lhash(math.floor(p['x'] * 8), math.floor(p['z'] * 8), 77)
        if (roll * 7.31 + .137) % 1 < keep:
            out.append(p)
    return out


def metrics(props, ext):
    trees = [p for p in props if p['layer'] in TREE_LAYERS]
    counts = {}
    for p in props:
        counts[p['layer']] = counts.get(p['layer'], 0) + 1
    xs = [p['x'] for p in props]
    zs = [p['z'] for p in props]
    # land = cells within 20 studs of any placement (an estimate of the planted island; the plaza and the sea stay out)
    occupied, land = set(), set()
    for p in props:
        cx, cz = int(p['x'] // CELL), int(p['z'] // CELL)
        for dx in range(-2, 3):
            for dz in range(-2, 3):
                land.add((cx + dx, cz + dz))
    for p in props:
        if p['layer'] not in ('tree', 'colossal', 'shrub', 'rock', 'log'):
            continue
        e = ext.get(p['id'])
        r = max(e[1], e[3]) * .5 * p['scale'] if e else 2.0
        if p['layer'] in TREE_LAYERS:
            r *= .8   # crown
        cx, cz = p['x'] / CELL, p['z'] / CELL
        k = int(math.ceil(r / CELL))
        for ix in range(int(cx) - k, int(cx) + k + 1):
            for iz in range(int(cz) - k, int(cz) + k + 1):
                if ((ix + .5) * CELL - p['x']) ** 2 + ((iz + .5) * CELL - p['z']) ** 2 <= r * r:
                    occupied.add((ix, iz))
    open_old = 1 - len(occupied & land) / max(1, len(land))   # BD-1321 definition: paths, plaza and keep-outs count as open ground
    # buildable land (docs/251 s3 "off the paths"): drop the cells on a path, inside a keep-out circle, or within PLAZA_MARGIN studs of the plaza
    geo = world_colliders.GEOMETRY
    plaza = geo['keepouts'][0] if geo['keepouts'] else None

    def unbuildable(ix, iz):
        x, z = (ix + .5) * CELL, (iz + .5) * CELL
        for w, x1, z1, x2, z2 in geo['paths']:
            dx, dz = x2 - x1, z2 - z1
            t = max(0.0, min(1.0, ((x - x1) * dx + (z - z1) * dz) / (dx * dx + dz * dz)))
            if math.hypot(x - x1 - dx * t, z - z1 - dz * t) < w:
                return True
        for i, (kx, kz, kr, every) in enumerate(geo['keepouts']):
            if (every or i == 0) and math.hypot(x - kx, z - kz) < kr + (PLAZA_MARGIN - 12 if i == 0 else 0):
                return True
        return False
    buildable = {c for c in land if not unbuildable(*c)} if geo['paths'] else set(land)
    open_share = 1 - len(occupied & buildable) / max(1, len(buildable))
    # bare = buildable cells with no placement of any layer (ground cover included) within reach: the "hollow" look
    covered = set(occupied)
    for p in props:
        if p['layer'] == 'groundcover':
            covered.add((int(p['x'] // CELL), int(p['z'] // CELL)))
    bare_share = 1 - len(covered & buildable) / max(1, len(buildable))
    area = len(land) * CELL * CELL
    nn = []
    grid = {}
    for i, t in enumerate(trees):
        grid.setdefault((int(t['x'] // 40), int(t['z'] // 40)), []).append(i)
    for i, t in enumerate(trees):
        best = math.inf
        gx, gz = int(t['x'] // 40), int(t['z'] // 40)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((gx + dx, gz + dz), ()):
                    if j != i:
                        best = min(best, math.hypot(t['x'] - trees[j]['x'], t['z'] - trees[j]['z']))
        nn.append(best if best < math.inf else 80.0)
    density = len(trees) / max(area, 1)
    expected = .5 / math.sqrt(density) if density > 0 else 1
    R = (sum(nn) / len(nn)) / expected if nn else 0
    grouped = sum(1 for d in nn if d <= GROUP) / max(1, len(nn))
    # group sizes: connected components with GROUP linkage
    parent = list(range(len(trees)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for i, t in enumerate(trees):
        gx, gz = int(t['x'] // 40), int(t['z'] // 40)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((gx + dx, gz + dz), ()):
                    if j > i and math.hypot(t['x'] - trees[j]['x'], t['z'] - trees[j]['z']) <= GROUP:
                        parent[find(i)] = find(j)
    sizes = {}
    for i in range(len(trees)):
        sizes[find(i)] = sizes.get(find(i), 0) + 1
    hist = {}
    for s in sizes.values():
        b = '1' if s == 1 else '2' if s == 2 else '3-4' if s <= 4 else '5-7' if s <= 7 else '8+'
        hist[b] = hist.get(b, 0) + 1
    return {
        'counts': counts, 'placements': len(props), 'trees': len(trees),
        'clark_evans_R': round(R, 3), 'mean_nn': round(sum(nn) / max(1, len(nn)), 2),
        'grouped_share': round(grouped, 3), 'group_sizes': hist, 'open_share': round(open_share, 3), 'open_share_old_definition': round(open_old, 3), 'buildable_cells': len(buildable), 'land_cells': len(land), 'bare_share': round(bare_share, 3),
        'bounds': [min(xs), max(xs), min(zs), max(zs)],
    }


def draw(props, ext, path, title):
    from PIL import Image, ImageDraw
    b = 460
    px = 2.0
    W = int(2 * b * px)
    img = Image.new('RGB', (W, W + 40), (126, 196, 92))
    d = ImageDraw.Draw(img)

    def P(x, z):
        return ((x + b) * px, (z + b) * px + 40)
    geo = world_colliders.GEOMETRY
    # BD-1371: the prop-free corridor (pale green), the painted path itself (sand, WorldV3.PathHalfWidth) and the paved plaza on top
    v3 = (world_colliders.ROOT / 'src' / 'shared' / 'WorldV3.luau').read_text(encoding='utf-8')
    hw = float(re.search(r'WorldV3\.PathHalfWidth = ([\d.]+)', v3).group(1))
    plaza = float(re.search(r'WorldV3\.PlazaRadius = ([\d.]+)', v3).group(1))
    for w, x1, z1, x2, z2 in geo['paths']:
        d.line([P(x1, z1), P(x2, z2)], fill=(150, 206, 116), width=max(2, int(2 * w * px)))
    for w, x1, z1, x2, z2 in geo['paths']:
        d.line([P(x1, z1), P(x2, z2)], fill=(222, 204, 150), width=max(2, int(2 * min(w, hw) * px)))
    if geo['keepouts']:
        cx, cy = P(geo['keepouts'][0][0], geo['keepouts'][0][1])
        d.ellipse([cx - plaza * px, cy - plaza * px, cx + plaza * px, cy + plaza * px], fill=(222, 204, 150))
    for i, (kx, kz, kr, every) in enumerate(geo['keepouts']):
        if every or i == 0:
            cx, cy = P(kx, kz)
            rr = (kr + (PLAZA_MARGIN - 12 if i == 0 else 0)) * px
            d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=(240, 240, 240), width=2)
    order = {'groundcover': 0, 'shrub': 1, 'log': 2, 'rock': 3, 'landmark': 4, 'tree': 5, 'colossal': 6}
    for p in sorted(props, key=lambda q: order.get(q['layer'], 0)):
        e = ext.get(p['id'])
        r = max(e[1], e[3]) * .5 * p['scale'] if e else 2.0
        x, y = P(p['x'], p['z'])
        if p['layer'] in TREE_LAYERS:
            rr = r * .8 * px
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(34, 110, 48), outline=(16, 64, 26))
            d.ellipse([x - 1.5, y - 1.5, x + 1.5, y + 1.5], fill=(90, 60, 30))
        elif p['layer'] == 'shrub':
            rr = max(1.5, r * px)
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(70, 150, 60))
        elif p['layer'] in ('rock', 'log'):
            rr = max(1.5, r * px * .8)
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(140, 136, 128))
        elif p['layer'] == 'landmark':
            d.rectangle([x - 6, y - 6, x + 6, y + 6], fill=(230, 200, 80))
        else:  # ground cover: a small clump dot (BD-1371: visible, so the planted beds read on the map)
            d.ellipse([x - 1.6, y - 1.6, x + 1.6, y + 1.6], fill=(236, 214, 120) if 'flower' in p['id'] else (172, 222, 112))
    d.rectangle([0, 0, W, 40], fill=(30, 30, 30))
    d.text((10, 12), title, fill=(255, 255, 255))
    img.save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--runner', required=True)
    ap.add_argument('--png')
    ap.add_argument('--json')
    ap.add_argument('--biome', default='meadow', choices=['meadow', 'jungle', 'desert', 'tundra', 'volcano', 'all'],
                    help='show the island as this biome kit does (hidden slots dropped); all = one line per biome')
    a = ap.parse_args()
    props, cols, ext, _ = world_colliders.dump(a.runner, 'playtest', 'v3', toon=True, veg2=True, jungle=True)
    if a.biome == 'all':
        allm = {}
        for b in ('meadow', 'jungle', 'desert', 'tundra', 'volcano'):
            mm = metrics(hide_for_biome(props, b), ext)
            allm[b] = {k: mm[k] for k in ('trees', 'clark_evans_R', 'grouped_share', 'open_share', 'open_share_old_definition', 'bare_share', 'placements')}
            print('%-8s trees %3d  R %.2f  grouped %.0f%%  open %.0f%%  bare %.0f%%  parts %d' % (b, mm['trees'], mm['clark_evans_R'], 100 * mm['grouped_share'], 100 * mm['open_share'], 100 * mm['bare_share'], mm['placements']))
        if a.json:
            Path(a.json).write_text(json.dumps(allm, indent=1) + '\n', encoding='utf-8')
        return
    props = hide_for_biome(props, a.biome)
    m = metrics(props, ext)
    print(json.dumps(m, indent=1))
    if a.json:
        Path(a.json).write_text(json.dumps(m, indent=1) + '\n', encoding='utf-8')
    if a.png:
        draw(props, ext, a.png, 'trees %d  Clark-Evans R %.2f  grouped %.0f%%  open %.0f%%' % (m['trees'], m['clark_evans_R'], 100 * m['grouped_share'], 100 * m['open_share']))


if __name__ == '__main__':
    main()
