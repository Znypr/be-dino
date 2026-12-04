"""Offline mobile budget guard (BD-321, docs/107). Fails when the playtest world grows past a cap.

Caps are the numbers tools/estimate_world_budget.py produced for the V3 playtest scene on 2026-12-03 (BD-1325) plus about 20 percent headroom. Exceeding one means
a placement/density/culling change made the phone scene heavier: re-run the estimate, read docs/107, then raise the cap on
purpose (and re-check on a phone, BD-085). Rule-of-thumb phone guidance overruns are printed as WARN, never as failures.
Usage: python tools/verify_world_budget.py --runner luau.exe
"""
from pathlib import Path
import argparse, sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import estimate_world_budget as est

PT = lambda r: r['profiles']['v3']
# name -> (cap, getter). Re-baselined 2026-12-03 (BD-1325) on the V3 playtest scene = what ships: WorldV3 round island, ToonWorld, VegetationV2,
# WorldFill ground detail + set pieces + moved food, IslandLife (phone caps). Cap = measured value (in the comment) + about 20 percent.
# The old island numbers (2026-10-16, BD-473) are gone from here: the old island no longer ships; estimate()['profiles']['playtest'] still has them.
CAPS = {
    # BD-1371 (organic map, owner 2026-12-03 "not dense ... hallow"): thinner trails + the planted centre zone add about 10 percent props;
    # caps re-set to the new measure + about 5 percent, a LEAD decision to confirm on a phone (BD-085).
    'playtest MeshPart props': (3150, lambda r: PT(r)['mesh_parts']),  # 3,107 after BD-1381 (the jungle-only layer, hidden and parented out in the other biomes); 2,704 after BD-1371 (2,361 after BD-1373, was 1,465)
    'world fill pieces (ground detail + set pieces)': (110, lambda r: PT(r)['fill']['pieces']),  # 92
    'playtest kit parts incl. colliders': (4500, lambda r: PT(r)['kit_parts_total']),  # 4,433 after BD-1381 (+748); 3,683 after BD-1371 (3,247 after BD-1373)
    'playtest parts loaded at join': (8700, lambda r: PT(r)['join_parts']),  # 8,633 after BD-1381 (+9 %, jungle-only pieces cost nothing in the other biomes: WorldCulling parents them out); 7,883 after BD-1371 (7,447 after BD-1373)
    'phone props kept at spawn': (1410, lambda r: PT(r)['cull']['Phone']['spawn'][1]),  # 1,400 after BD-1381 (the phone culling budget, jungle); 1,267 after BD-1371 (964 after BD-1373; the centre beds sit at spawn)
    'phone props kept, worst spot': (1440, lambda r: PT(r)['cull']['Phone']['worst'][1]),  # 1,362 after BD-1371 (1,096 after BD-1373)
    'phone scene parts, worst spot': (4600, lambda r: PT(r)['phone_scene']['world_parts_lowpoly']),  # 4,411 after BD-1381 (jungle worst spot); 4,026 after BD-1371 (3,667 after BD-1373) (incl. 44 island life parts)
    'phone scene tris (est), worst spot': (1_540_000, lambda r: PT(r)['phone_scene']['world_tris_mid']),  # 1,484,422 after BD-1381 (+10 %, jungle worst spot); 1,347,528 after BD-1371 (1,124,780 after BD-1373)
    'island life parts at the phone caps': (53, lambda r: r['island_life_phone_parts']),  # 44
    'low-poly dino parts, 12 players + NPCs': (145, lambda r: r['dinos']['low_parts_peak']),  # 119
    'low-poly dino images MiB at cap': (24, lambda r: r['dinos']['img_mib_cap']),  # 19.2 of the 80 MiB budget
    'combat HP replication KB/s, worst': (2.5, lambda r: r['combat']['worst_kbs']),  # 2.04
}
# The 2026-10-16 caps of the OLD island (+20 percent), still the yardstick of tools/verify_colossal_lod.py, which compares the old island with fake ids.
LEGACY_OLD_ISLAND_CAPS = {'parts loaded at join': 9150, 'phone scene parts, worst spot': 3980}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    r = est.estimate(args.runner, v3=True)
    bad = []
    for name, (cap, get) in CAPS.items():
        v = get(r)
        print(f"{'OK  ' if v <= cap else 'FAIL'} {name}: {v:,} <= {cap:,}")
        if v > cap:
            bad.append(name)
    # BD-1349: how much of the triangle number is real. Measured = repo FBX counts (tools/mesh_tris.json); the rest is GEN_TRIS per Roblox-generated mesh.
    w, cov = PT(r)['cull']['Phone']['worst'], PT(r)['coverage']
    print(f"INFO phone worst-spot triangles: {w[4]:,} measured + {w[3]} generated meshes x {est.GEN_TRIS:,} estimate = {w[3] * est.GEN_TRIS:,} "
          f"({w[3] * est.GEN_TRIS / max(1, w[2]):.0%} estimated); ids measured {cov['measured_ids']} / {cov['ids']}, estimated {cov['estimated_ids']} (no repo file)")
    g, ps = r['guidance'], PT(r)['phone_scene']
    for label, v, key in (('phone scene parts', ps['world_parts_lowpoly'], 'attached_parts'),
                          ('phone scene triangles (est)', ps['world_tris_mid'], 'triangles'),
                          ('parts loaded at join', PT(r)['join_parts'], 'attached_parts')):
        if v > g[key]:
            print(f"WARN {label} {v:,} is over the phone rule of thumb {g[key]:,} (docs/107; measure on a phone, BD-085)")
    if bad:
        raise SystemExit('budget exceeded: ' + ', '.join(bad))
    print('world budget OK (offline estimate, not a phone measurement)')


if __name__ == '__main__':
    main()
