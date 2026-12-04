# BD-1381 jungle-only density layer (2026-12-04)

Problem: the biome rotation could only HIDE shared placements, so after the map fill (BD-1373) and the organic map (BD-1371) the jungle was as open as the meadow (54.7 %, docs/251 s3 target 15-25 %).

## What changed
- `BiomePlacement.jungleLayer` (rule `VegetationV2.JungleRule`) runs LAST, after the centre beds, so every older placement keeps its exact position. It adds, with existing kit ids only (no new art):
  1. big canopy crowns (`world_tree_canopy_m/l`, `world_tree_cycad_m`, scale 1.9-2.6; the jungle kit swap shows them as the buttress canopy, twisty and flower-palm trees);
  2. big ferns, bushes and horsetails in the holes (the jungle kit shows ferns, elephant ears, monstera);
  3. hibiscus / grass clumps at the crown feet.
  A piece is placed only where it covers still-open 8 x 8 cells (the same cells as `tools/placement_map.py`), so parts go where the holes are. A noise field keeps glades open.
- Marked `jungle = true`. Arena tags the model and its trunk colliders `KitJungle` (only with vegetation v2 AND the biome rotation on).
- `VegetationV2.kitHidden(..., jungleOnly)`: hidden in every biome but the jungle (the reverse of the density rule).
  - `BiomeKits.client`: hides the slot in meadow, desert, tundra, volcano (also before the first biome change) and shows the jungle kit mesh in the jungle.
  - `WorldCulling.client`: outside the jungle these models are **parented out** (not transparency), so they cost no scene parts and none of the phone part budget; they come back with the biome change.
  - `BiomeService`: trunk colliders of jungle-only trees switch off outside the jungle (same route as the existing hide rule).
  - `FruitShakeService`: jungle-only trees are never shake trees; `BiomeKits` never counts them as fruit hosts; `tools/food_hosts.py` reads the default dump, which has no jungle-only piece, so they never host food.
- Food: Arena (and the offline dump) hand the real food map to `BiomePlacement.foodMap`; trunks keep 1.6 studs + collider reach from any food, ferns 0.7 of their radius. 0 of 3,600 foods are inside or within 1.5 studs of a jungle-only trunk. The committed food map is unchanged.
- No new flag: the layer exists only on the playtest island (WorldV3 + ToonWorld + VegetationV2 + BiomeRotation, all off in the default profile). Default build output: unchanged (`verify_release --profile default` passes, `Biome.JungleRule` stays nil).

## Open share per biome (tools/placement_map.py, buildable-land measure)
| biome | before | after | docs/251 s3 |
|---|---|---|---|
| meadow | 54.7 % | 54.7 % | 40-55 |
| **jungle** | **54.7 %** | **29.0 %** | 15-25 (this slice: 20-30) |
| tundra | 60.3 % | 60.3 % | 45-60 |
| desert | 74.6 % | 74.6 % | 65-80 |
| volcano | 76.5 % | 76.5 % | 65-80 |

Jungle: trees 848 -> 1,195 (+347), R 0.90 -> 0.96, 95 % of the trees grouped, bare share 41 -> 25 %. Pieces added: 347 trees, 48 ferns / bushes, 36 ground cover (431). The remaining open ground is the trail shoulders, the centre zone, the glades and the island fringe. The last 4 points to 25 % are not reachable without crowding the trails (trunks stay >= 6.9 studs from a trail edge; nothing within 3 studs of a trail edge is a trunk along all 474 lane samples).

Pictures: `jungle-before.png`, `jungle-after.png` (top view, jungle), `meadow-after.png`; numbers `all-biomes-before.json`, `all-biomes-after.json`, `jungle-*.json`.

## Budget (tools/verify_world_budget.py, offline estimate, NOT a phone)
| | before | after | cap now |
|---|---|---|---|
| playtest MeshPart props | 2,705 | 3,107 | 2,850 -> 3,150 |
| kit parts incl. colliders | 3,685 | 4,433 | 3,870 -> 4,500 |
| parts loaded at join | 7,885 | 8,633 (+9.5 %) | 8,300 -> 8,700 |
| phone props at spawn | 1,268 | 1,400 | 1,340 -> 1,410 |
| phone props, worst spot | 1,363 | 1,400 | 1,440 |
| phone scene parts, worst spot | 4,028 | 4,411 (+9.5 %) | 4,250 -> 4,600 |
| phone scene tris (est), worst spot | 1,349,158 | 1,484,422 (+10 %) | 1,420,000 -> 1,540,000 |
Caps raised on purpose (lead rule "targets first", same route as BD-1371 / BD-1373); the estimate is the JUNGLE worst case. Outside the jungle the pieces are parented out (client), so the other four biomes cost what they did before, except the invisible trunk collider boxes (about 350, CanCollide off, still parented; the phone collider cull handles them by distance). The phone prop budget (1,400) is already saturated at the worst spot: in the jungle nearer props win, so the extra layer can push far props out of the phone budget. Trees cost 2 parts (mesh + trunk box) and about 1,600 tris each; most of the added coverage per tri comes from the crowns.

## Studio (own test place BeDino-jungle-test, virtual monitor, closed after; never Place1)
Forced with `BiomeTestOffset`. Client counts: jungle: 439 jungle-only models in `WorldKit`, 0 colliders off; meadow: 0 jungle-only models parented (all parented out), 0 jungle-only colliders colliding.
- `studio-jungle-high.jpg`: high view, jungle: closed canopy, trails still visible as sand lines.
- `studio-jungle-trail.jpg`: trail view from 75 studs out along spoke 3: wide open lane, trunks and big crowns at both sides, foods readable, sight line along the trail.
- `studio-jungle-trail-high-camera.jpg`: a camera at 30 studs sits inside the crowns (too close); kept for the record.
- `studio-meadow-high.jpg`, `studio-meadow-trail.jpg`: the same views in the meadow: the extra layer is gone, the island looks as before.

## Guard
`tools/verify_jungle_density.py` (CI, `build-generated-place.yml`, `ci_shard_times.json`): layer exists; hidden in the other four biomes (placements, open-share bands, Luau answer of `kitHidden`); jungle open 20-30 %; trunks >= 6 studs from trails, nothing on a path or keep-out or the hill-top ambers, no trunk beside the trail edge; 0 foods blocked; source wiring (Arena, BiomeService, BiomeKits, WorldCulling, FruitShake, placement_map). `tools/world_colliders.dump(..., jungle=True)` switches the layer on; the layer verifiers keep judging the shared grammar.

## NOT verified
Phone frame time and memory (offline estimate only), the live biome swap during the storm in a real server (only forced offsets in Studio), another biome's pictures with the layer (desert, tundra, volcano not photographed; offline shares unchanged), how the 2.6x crowns read for a small dino at ground level beyond the one trail view, flash of the pieces for one frame before the client script hides them on a joining player.
