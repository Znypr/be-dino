# BD-1371 organic map: thinner trails, curving spokes, planted centre zone (2026-12-03)

Owner asks (2026-12-03): "thinner paths, and center zone, more organic map"; earlier "the map feels not dense not connected and hallow".
Playtest only: everything sits behind WorldV3Enabled (off in the default profile).

## What changed
- Trails: half width 4.25, varying 3.5-5 along the length (mouth flare at the plaza, widening at the landmark end), soft edges kept.
- Spokes are smooth curves (sin² envelope times two long waves, no zig-zag); every trail starts at the plaza and ends at its landmark.
- Ring road is an irregular loop: radius 188.9-221.9 around the base 205.
- Centre: paved plaza radius 30 inside a centre zone of radius 72. 12 planted beds (groves, shrubs, flowers) form a ring that the trail mouths break.
- Centrepiece: the existing hatchery egg mesh (published food_v3_egg_a id 117479980654305), at angle 244 and 46 studs out. No new art.
  A Blender centrepiece (BD-1281) can replace it: change one entry in WorldGeneratedMeshes and WorldV3.Centrepiece.
- Spawn: 25 studs around spawn stay clear (verify_organic_paths), and the spawn safe-zone rules are unchanged.
- Placement and food regenerated: FoodLayerDataV3, Hosts and HostsVeg2.
- Two steam vents moved off the new trails.

## Numbers
| | before (#719) | after |
|---|---|---|
| meadow open share (docs/251 target 40-55%) | 55.6% | 55.0% |
| desert / tundra / volcano open share | 72.7 / 60.0 / 74.8% | 74.7 / 60.7 / 76.8% |
| trees (meadow layout) | 762 | 846 |
| placements (meadow layout) | 3,400 | 3,770 |
| Clark-Evans R (meadow) | 0.855 | 0.903 |

Trail swings: 22.0, 18.1, 17.1, 20.5 and 11.3 studs (target 10-25).
Centre pieces: 17 trees, 27 shrubs and 64 ground cover.

Food host shares:

| | berry | fruit | egg | amber | gap |
|---|---|---|---|---|---|
| non-veg2 | 84% | 74% | 82% | 79% | 23.3 |
| veg2 | 89% | 96% | 96% | 82% | 24.1 |

Phone budget (tools/verify_world_budget.py, offline estimate):

| | before (#719) | after | new cap |
|---|---|---|---|
| playtest MeshPart props | 2,361 | 2,704 | 2,850 |
| kit parts incl. colliders | 3,247 | 3,683 | 3,870 |
| parts at join | 7,447 | 7,883 | 8,300 |
| phone props at spawn | 964 | 1,267 | 1,340 |
| phone props, worst spot | 1,096 | 1,362 | 1,440 |
| phone scene parts, worst spot | 3,667 | 4,026 | 4,250 |
| phone scene tris (est), worst spot | 1,124,780 | 1,347,528 | 1,420,000 |

The extra props come from two sources. The centre beds add about 108 pieces right at spawn. The narrower trail corridors (11 studs instead of 14-15) leave more shoulder ground to fill.
Caps were raised on purpose to the new value plus about 5% (LEAD decision, the same route as BD-1365). This still needs a phone check (BD-085).

## Pictures
- `before.png` / `after.png`: meadow placement map (tools/placement_map.py). before.png is the #719 after-map.
- `studio-high-centre.jpg`: high view over the centre in a Studio play test, BeDino-organic-test.
- `studio-spawn.jpg`: view from spawn toward the egg centrepiece.
- `studio-trail.jpg`: view along spoke 2 from 60 studs out.

## Gate: docs/251 s9
- No pots, plates, rings or discs at plant feet: the beds are plain kit plants on grass (studio-high-centre, studio-spawn). The egg's nest is part of the egg mesh.
- No even scatter: the beds are clumps (a hero tree, satellites, a shrub skirt and a spiral of cover). Meadow Clark-Evans R is 0.903, still clustered (below 1).

## NOT verified
- Phone performance: only the offline estimate exists, no phone run.
- No Studio "before" views on main. The main checkout was not touched; the before map PNG stands in.
- Walking every trail with the biggest dino in Studio. Only the offline corridor-vs-collider check in verify_organic_paths covers this.
- Owner look approval.
