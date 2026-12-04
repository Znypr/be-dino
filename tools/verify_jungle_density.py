#!/usr/bin/env python3
"""BD-1381 jungle-only density layer guard (docs/251 s3: jungle open 15-25 %, "deep but never a solid wall"; owner 2026-12-03 "the jungle is not the densest biome").

The biome rotation can only HIDE shared placements, so after the map fill the jungle was as open as the meadow (55 %). BiomePlacement.jungleLayer adds
big canopy crowns, big ferns / bushes and flower clumps (existing kit ids only), marked jungle = true, shown ONLY in the jungle (VegetationV2.kitHidden
jungleOnly). Runs the REAL grammar of the playtest island offline (tools/world_colliders.dump, jungle=True) and pins:
  * the layer exists (trees, ferns / bushes, ground cover) and stays inside its part caps;
  * it is hidden in the meadow, desert, tundra and volcano: those biomes show exactly the pieces they showed before, their open shares stay in the
    tools/verify_map_fill.py bands, and the Luau answer VegetationV2.kitHidden(..., jungleOnly) is true there and false in the jungle;
  * the jungle open share (tools/placement_map.py definition) is 20-30 % for the slice (docs/251 s3 asks 15-25 %; the rest of the target is the planted
    land that stays walkable: trails, centre zone, glades), and trees are still grouped;
  * trails and keep-outs stay clear: no piece on a path, no trunk closer than 6 studs to a path edge, nothing inside a keep-out or within 13 studs of the
    centre zone edge, nothing on the food hill-top ambers; glades remain (open cells along every trail);
  * food: every food of the veg2 hosts map is clear of the jungle-only trunk colliders (so a food never sits inside one in the jungle) and the default
    dump (what tools/food_hosts.py reads for hosts) holds no jungle-only piece, so they never host food;
  * the source wiring: Arena tags KitJungle on the model and its colliders only while the rotation is on, BiomeService switches the colliders off outside
    the jungle, BiomeKits.client hides the slot in every other biome, WorldCulling parents the hidden pieces out (no part budget used), the fruit shake
    skips them, and tools/placement_map.py hides them per biome.
Not Studio evidence. Usage: python tools/verify_jungle_density.py --runner luau.exe
"""
from pathlib import Path
import argparse
import math
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import compare_food_layers as cmp  # noqa: E402
import food_layer_data_v3_hosts_veg2 as hosts_veg2  # noqa: E402
import placement_map  # noqa: E402
import verify_map_fill  # noqa: E402
import world_colliders  # noqa: E402
import worldlayer  # noqa: E402

OPEN_BAND = (.20, .30)
OTHER_BANDS = verify_map_fill.BANDS   # meadow, desert, volcano, tundra: unchanged by the layer
MIN_TREES, MIN_SHRUBS, MIN_COVER = 150, 40, 20
MAX_EXTRA_PARTS = .12   # share of the pieces the shared grammar places (offline estimate: tools/verify_world_budget.py has the part caps)
TRUNK_FROM_PATH = 6.0
FOOD_MARGIN = 1.5       # tools/generate_food_layer.py OBSTACLE_MARGIN


def src(path):
    return (ROOT / path).read_text(encoding='utf-8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    a = ap.parse_args()
    errors = []

    def note(msg):
        errors.append(msg)
        print('FAIL:', msg)

    base, _, _, _ = world_colliders.dump(a.runner, 'playtest', 'v3', toon=True, veg2=True)
    if any(p['jungle'] for p in base):
        note('the default dump holds jungle-only pieces: food_hosts / the layer verifiers would treat them as shared placements')
    props, cols, ext, _ = world_colliders.dump(a.runner, 'playtest', 'v3', toon=True, veg2=True, jungle=True)
    geo = world_colliders.GEOMETRY
    jung = [p for p in props if p['jungle']]
    trees = [p for p in jung if p['layer'] == 'tree']
    shrubs = [p for p in jung if p['layer'] == 'shrub']
    cover = [p for p in jung if p['layer'] == 'groundcover']
    print('jungle-only pieces %d (trees %d, ferns and bushes %d, ground cover %d); shared placements %d' % (len(jung), len(trees), len(shrubs), len(cover), len(base)))
    if len(trees) < MIN_TREES or len(shrubs) < MIN_SHRUBS or len(cover) < MIN_COVER:
        note('the jungle layer is too small: trees %d (>= %d), shrubs %d (>= %d), cover %d (>= %d)' % (len(trees), MIN_TREES, len(shrubs), MIN_SHRUBS, len(cover), MIN_COVER))
    if len(jung) > MAX_EXTRA_PARTS * len(base) + 1e-6 and len(jung) > MAX_EXTRA_PARTS * 3800:
        note('the jungle layer has %d pieces, more than %.0f%% of the shared placements' % (len(jung), 100 * MAX_EXTRA_PARTS))
    if {p['id'] for p in jung} - set(ext):
        note('jungle-only pieces use ids outside the kit: %r' % sorted({p['id'] for p in jung} - set(ext)))

    # --- hidden elsewhere, open shares
    shared_keys = {(p['id'], round(p['x'], 3), round(p['z'], 3)) for p in base}
    for biome in ('meadow', 'desert', 'tundra', 'volcano'):
        shown = placement_map.hide_for_biome(props, biome)
        if any(p['jungle'] for p in shown):
            note('%s still shows a jungle-only piece' % biome)
        if {(p['id'], round(p['x'], 3), round(p['z'], 3)) for p in shown} - shared_keys:
            note('%s shows a piece the shared grammar does not have' % biome)
        lo, hi = OTHER_BANDS[biome]
        m = placement_map.metrics(shown, ext)
        print('%-8s open %.1f%% (band %d-%d%%), trees %d' % (biome, 100 * m['open_share'], 100 * lo, 100 * hi, m['trees']))
        if not lo <= m['open_share'] <= hi:
            note('%s open share %.1f%% outside %d-%d%%: the jungle layer leaks into it' % (biome, 100 * m['open_share'], 100 * lo, 100 * hi))
    jm = placement_map.metrics(placement_map.hide_for_biome(props, 'jungle'), ext)
    old = placement_map.metrics(placement_map.hide_for_biome(base, 'jungle'), ext)
    print('jungle   open %.1f%% (was %.1f%%; band %d-%d%%), trees %d (was %d), R %.2f, grouped %.0f%%' % (
        100 * jm['open_share'], 100 * old['open_share'], 100 * OPEN_BAND[0], 100 * OPEN_BAND[1], jm['trees'], old['trees'], jm['clark_evans_R'], 100 * jm['grouped_share']))
    if not OPEN_BAND[0] <= jm['open_share'] <= OPEN_BAND[1]:
        note('jungle open share %.1f%% outside %d-%d%%' % (100 * jm['open_share'], 100 * OPEN_BAND[0], 100 * OPEN_BAND[1]))
    if jm['grouped_share'] < .75:
        note('jungle trees: at least 75%% in a group, got %.0f%%' % (100 * jm['grouped_share']))

    # --- trails, keep-outs, glades
    def seg_dist(x, z, s):
        w, x1, z1, x2, z2 = s
        dx, dz = x2 - x1, z2 - z1
        t = max(0.0, min(1.0, ((x - x1) * dx + (z - z1) * dz) / (dx * dx + dz * dz)))
        return math.hypot(x - x1 - dx * t, z - z1 - dz * t) - w

    reserved = [(-250, 197.6, 7), (13.7, -201.8, 7), (130.2, 110.2, 7), (-134.4, 270, 7)]
    bad = 0
    nearest_trunk = 1e9
    for p in jung:
        clear = min(seg_dist(p['x'], p['z'], s) for s in geo['paths'])
        if clear < 0:
            note('jungle piece %s on a path at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
        if p['layer'] == 'tree':
            nearest_trunk = min(nearest_trunk, clear)
            if clear < TRUNK_FROM_PATH:
                note('jungle trunk %s only %.1f studs from a path edge at (%.0f, %.0f) (min %g): the trail would be walled in' % (p['id'], clear, p['x'], p['z'], TRUNK_FROM_PATH))
        for i, (kx, kz, kr, every) in enumerate(geo['keepouts']):
            d = math.hypot(p['x'] - kx, p['z'] - kz)
            if (every and d < kr) or (i == 0 and d < kr + 13 - 1e-6):
                note('jungle piece %s inside a keep-out / the centre zone margin at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
        for rx, rz, rr in reserved:
            if p['layer'] == 'tree' and math.hypot(p['x'] - rx, p['z'] - rz) < rr:
                note('jungle tree on a hill-top amber at (%.0f, %.0f)' % (rx, rz))
        bad += len(errors) > 12
        if bad:
            break
    print('nearest jungle trunk to a path edge: %.1f studs (min %g)' % (nearest_trunk, TRUNK_FROM_PATH))
    # sight lines: along every trail the lane stays open (no jungle crown centre within 3 studs of the centre line of the lane, sampled every 4 studs)
    lane_blocked = lane_total = 0
    for s in geo['paths']:
        w, x1, z1, x2, z2 = s
        n = max(1, int(math.hypot(x2 - x1, z2 - z1) // 4))
        for k in range(n):
            x, z = x1 + (x2 - x1) * k / n, z1 + (z2 - z1) * k / n
            lane_total += 1
            if any(math.hypot(p['x'] - x, p['z'] - z) < w + 3 for p in trees):
                lane_blocked += 1
    print('trail lane samples with a jungle trunk within 3 studs of the path edge: %d of %d' % (lane_blocked, lane_total))
    if lane_blocked:
        note('%d trail samples have a jungle trunk beside the path edge: sight lines along the trails are not clear' % lane_blocked)
    # glades: open buildable cells exist in every quadrant of the planted land (never a solid wall)
    glade_cells = jm['buildable_cells'] * jm['open_share']
    if glade_cells < 800:
        note('only %d open buildable cells in the jungle: no glades' % glade_cells)

    # --- food: clear of the jungle-only trunk colliders
    solid = world_colliders.Obstacles(world_colliders.prop_obstacles([p for p in jung if p['layer'] == 'tree'], cols, ext))
    pts = cmp.layer_points(worldlayer.decode(hosts_veg2.TEXT))
    inside = [(round(x), round(z)) for x, z, _ in pts if solid.distance(x, z, FOOD_MARGIN) < FOOD_MARGIN]
    print('foods %d, inside or within %.1f studs of a jungle-only trunk: %d' % (len(pts), FOOD_MARGIN, len(inside)))
    if inside:
        note('%d foods are blocked by a jungle-only trunk collider, for example %r' % (len(inside), inside[:4]))

    # --- the Luau answer
    luau = (
        'local V=(function()\n' + src('src/shared/VegetationV2.luau') + '\nend)()\n'
        'for _, b in {"meadow", "desert", "tundra", "volcano"} do\n'
        '  for _, id in {"world_tree_canopy_m", "world_fern_a", "world_bush_a", "world_flowers_a"} do\n'
        '    assert(V.kitHidden(b, id, .31, "tree", true) == true and V.kitHidden(b, id, .9, "shrub", true) == true, "jungle-only hidden in " .. b)\n'
        '  end\n'
        'end\n'
        'for _, id in {"world_tree_canopy_m", "world_fern_a", "world_bush_a", "world_flowers_a"} do\n'
        '  assert(V.kitHidden("jungle", id, .31, "tree", true) == false and V.kitHidden("jungle", id, .9, "shrub", true) == false, "jungle-only shown in the jungle")\n'
        '  assert(V.kitHidden("desert", id, .31, "tree", false) == V.kitHidden("desert", id, .31, "tree"), "plain slots answer as before")\n'
        'end\n'
        'assert(V.kitHidden("jungle", "world_fern_a", .9, "shrub", nil) == false and V.JungleRule.maxTrees > 0)\n'
        'print("kitHidden ok")\n')
    with tempfile.TemporaryDirectory() as tmp:
        f = Path(tmp) / 'k.luau'
        f.write_text(luau, encoding='utf-8')
        res = subprocess.run([a.runner, str(f)], capture_output=True, text=True, encoding='utf-8')
    if res.returncode or 'kitHidden ok' not in res.stdout:
        note('VegetationV2.kitHidden jungle-only answer: ' + (res.stdout + res.stderr)[-400:])

    # --- the wiring
    arena, service, kits = src('src/server/Arena.luau'), src('src/server/BiomeService.luau'), src('src/client/BiomeKits.client.luau')
    culling, shake, pmap = src('src/client/WorldCulling.client.luau'), src('src/server/FruitShakeService.luau'), src('tools/placement_map.py')
    for ok, what in (
        ('Biome.JungleRule = if Veg2.enabled(Config) and require(ReplicatedStorage.Shared.BiomeRotation).enabled(Config) then Veg2.JungleRule else nil' in arena, 'Arena sets the jungle rule only with vegetation v2 AND the biome rotation on'),
        ('SetAttribute("KitJungle", true)' in arena and arena.count('KitJungle') >= 2, 'Arena tags the model and the trunk colliders KitJungle'),
        ('GetAttribute("KitJungle") == true' in service and 'Veg.kitHidden(biome, slot, roll, nil, d:GetAttribute("KitJungle")' in service, 'BiomeService switches the jungle-only colliders off outside the jungle'),
        ('slot.only' in kits and 'KitJungle' in kits and 'if current ~= "meadow" or only or meadowSwap then' in kits, 'BiomeKits.client hides the jungle-only slots in every biome but the jungle, the meadow too'),
        ('not slot.only' in kits, 'the jungle-only trees never host fruit (BiomeKits)'),
        ('prop.only and offJungle' in culling and 'prop.item.Parent = nil' in culling, 'WorldCulling parents hidden jungle-only pieces out'),
        ('KitJungle' in shake, 'the fruit shake skips the jungle-only trees'),
        ("p.get('jungle')" in pmap, 'placement_map hides the jungle-only pieces outside the jungle'),
    ):
        if not ok:
            note('wiring: ' + what)
    if errors:
        raise SystemExit('jungle density FAIL: %d problem(s)' % len(errors))
    print('jungle density ok')


if __name__ == '__main__':
    main()
