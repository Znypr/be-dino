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
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import world_colliders  # noqa: E402

GROUP = 14.0   # studs: a tree with another tree trunk this close stands in a group
CELL = 8.0     # studs: open-share grid
TREE_LAYERS = ('tree', 'colossal')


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
    open_share = 1 - len(occupied & land) / max(1, len(land))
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
        'grouped_share': round(grouped, 3), 'group_sizes': hist, 'open_share': round(open_share, 3),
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
        else:
            d.point((x, y), fill=(170, 220, 110))
    d.rectangle([0, 0, W, 40], fill=(30, 30, 30))
    d.text((10, 12), title, fill=(255, 255, 255))
    img.save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--runner', required=True)
    ap.add_argument('--png')
    ap.add_argument('--json')
    a = ap.parse_args()
    props, cols, ext, _ = world_colliders.dump(a.runner, 'playtest', 'v3', toon=True, veg2=True)
    m = metrics(props, ext)
    print(json.dumps(m, indent=1))
    if a.json:
        Path(a.json).write_text(json.dumps(m, indent=1) + '\n', encoding='utf-8')
    if a.png:
        draw(props, ext, a.png, 'trees %d  Clark-Evans R %.2f  grouped %.0f%%  open %.0f%%' % (m['trees'], m['clark_evans_R'], 100 * m['grouped_share'], 100 * m['open_share']))


if __name__ == '__main__':
    main()
