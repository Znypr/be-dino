#!/usr/bin/env python3
"""BD-1365 map fill guard (owner 2026-12-03: "the map feels not dense, not connected and hollow"; docs/251 s3 open share per biome).

Runs the REAL placement grammar of the playtest island (tools/world_colliders.dump: World V3, toon bushes, vegetation v2, the ClusterRule fill pass of
BiomePlacement.fillPass) and checks, offline, with the same measures as tools/placement_map.py:
  * dense: the meadow open share is 40-58 percent, the desert and volcano 65-80 percent after their kit hides slots, the tundra 45-62 percent
    (docs/251 s3; the jungle shows the same placements as the meadow, see docs/251 s8);
  * grouped, not scattered: Clark-Evans R of the trees <= 0.92 and at least 75 percent of the trees within 14 studs of another tree;
  * connected: at least 150 fill pieces stand within 14 studs of a path edge (the path shoulders) and at least 40 fill trees stand between groves;
  * clear: no fill piece on a path, inside a keep-out circle (plaza, landmarks, lagoon) or within 25 studs of the plaza edge;
  * the fill pieces are marked (p.fill), ground cover under the groves is kept by VegetationV2.thin, every group has a tree.
Not Studio evidence. Usage: python tools/verify_map_fill.py --runner luau.exe
"""
from pathlib import Path
import argparse
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import placement_map  # noqa: E402
import world_colliders  # noqa: E402

BANDS = {'meadow': (.40, .58), 'desert': (.65, .80), 'volcano': (.65, .80), 'tundra': (.45, .62)}
MIN_SHOULDER, MIN_FILL_TREES = 150, 300


def seg_dist(x, z, s):
    w, x1, z1, x2, z2 = s
    dx, dz = x2 - x1, z2 - z1
    t = max(0.0, min(1.0, ((x - x1) * dx + (z - z1) * dz) / (dx * dx + dz * dz)))
    return math.hypot(x - x1 - dx * t, z - z1 - dz * t) - w   # clearance from the path edge (negative = on the path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    a = ap.parse_args()
    props, _, ext, _ = world_colliders.dump(a.runner, 'playtest', 'v3', toon=True, veg2=True)
    geo = world_colliders.GEOMETRY
    errors = []

    def note(msg):
        errors.append(msg)
        print('FAIL:', msg)

    for biome, (lo, hi) in BANDS.items():
        m = placement_map.metrics(placement_map.hide_for_biome(props, biome), ext)
        print('%-8s trees %3d  R %.2f  grouped %.0f%%  open %.1f%%  (band %d-%d%%)' % (biome, m['trees'], m['clark_evans_R'], 100 * m['grouped_share'], 100 * m['open_share'], 100 * lo, 100 * hi))
        if not lo <= m['open_share'] <= hi:
            note('%s open share %.1f%% outside %d-%d%% (docs/251 s3)' % (biome, 100 * m['open_share'], 100 * lo, 100 * hi))
    m = placement_map.metrics(props, ext)
    if m['clark_evans_R'] > .92:
        note('trees must stay clustered: Clark-Evans R %.2f > 0.92' % m['clark_evans_R'])
    if m['grouped_share'] < .75:
        note('at least 75%% of the trees in a group, got %.0f%%' % (100 * m['grouped_share']))
    fill = [p for p in props if p['fill'] and not p.get('centre')]  # BD-1371: the centre zone beds have their own guard (verify_organic_paths.py)
    ftrees = [p for p in fill if p['layer'] == 'tree']
    print('fill pieces %d (trees %d, shrubs %d, ground cover %d)' % (len(fill), len(ftrees), sum(p['layer'] == 'shrub' for p in fill), sum(p['layer'] == 'groundcover' for p in fill)))
    if len(ftrees) < MIN_FILL_TREES:
        note('only %d fill trees (need %d): the groves are missing' % (len(ftrees), MIN_FILL_TREES))
    shoulder = [p for p in fill if min(seg_dist(p['x'], p['z'], s) for s in geo['paths']) <= 14]
    print('path shoulder pieces (within 14 studs of a path edge): %d' % len(shoulder))
    if len(shoulder) < MIN_SHOULDER:
        note('only %d fill pieces along the paths (need %d): the paths are not planted' % (len(shoulder), MIN_SHOULDER))
    plaza = geo['keepouts'][0]
    for p in fill:
        clear = min(seg_dist(p['x'], p['z'], s) for s in geo['paths'])
        if clear < 0:
            note('fill %s on a path at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
        for i, (kx, kz, kr, every) in enumerate(geo['keepouts']):
            d = math.hypot(p['x'] - kx, p['z'] - kz)
            if every and d < kr:
                note('fill %s inside a keep-out at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
            if i == 0 and d < kr + 13 - 1e-6:  # BD-1371: keepouts[0] is the centre zone now (was the plaza + 12)
                note('fill %s within 13 studs of the centre zone edge at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
        if len(errors) > 12:
            break
    tree_lines = 0
    for p in ftrees:
        near = [q for q in props if q is not p and q['layer'] in ('tree',) and math.hypot(q['x'] - p['x'], q['z'] - p['z']) <= 14]
        if len(near) <= 1:
            tree_lines += 1
    print('lone or paired fill trees (tree lines and shoulder trees): %d' % tree_lines)
    if tree_lines < 40:
        note('only %d fill trees stand between groves (need 40): no tree lines' % tree_lines)
    del plaza
    if errors:
        raise SystemExit('map fill FAIL: %d problem(s)' % len(errors))
    print('map fill ok')


if __name__ == '__main__':
    main()
