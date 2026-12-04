# BD-1383 zone-locked pieces follow the biome (2026-12-04)

Finding (lead): charred stumps with lava-red cracks stood in the sunny meadow (docs/evidence/2026-12-04-jungle-density/studio-meadow-trail.jpg).

## Cause / inventory (offline, `tools/world_colliders.dump` with the placement zone, measured)
The meadow is "today's map": no kit swap, so its slots keep the generated look of their World V3 ZONE. The other four biomes swap every standing tree and boulder slot through `KITS` / the jungle kit; only logs were never swapped.
| piece | slots | shown in | wrong where |
|---|---|---|---|
| burnt tree (`tree_burnt`, dead trees: volcanic 79 + 2 colossal, conifer 60, fern 26) | 167 | meadow | meadow (jungle, desert, tundra, volcano already swap all trees) |
| burnt log (dead tree on its side, `tree_burnt`) | 13 | all five | meadow, jungle, desert, tundra |
| lava boulder (`rock_lava`, bare boulders of the volcanic zone) | 13 | meadow | meadow |
| crystal boulder (`rock_crystal`, volcanic / badlands bare boulders) | 3 | meadow | meadow |
Checked and fine: cacti and desert pieces appear only through the desert kit, snowy pieces only through the tundra kit, the soft pines are not snowy, palms are plain palms. The jungle-only layer (BD-1381) is hidden outside the jungle. Sandstone ledges / spires are not placed on the island today (0 slots).

## Fix (existing meshes only, placements, colliders and food untouched)
- `VegetationV2.meadowVisual`: dead trees show a meadow tree (oak, fruit, flower tree, fir, cypress); volcanic (all) and badlands (m, l) bare boulders show the mossy boulders.
- `VegetationV2.kitVisual(..., zone)`: a log shows the biome's tree lying down (meadow, jungle, desert, tundra); only the volcano keeps the burnt log.
- `BiomeKits.client`: re-skins these slots in the meadow too (before only after a biome change) and tracks logs; Arena stamps `KitZone` on every slot and the log attributes on the log model (vegetation v2 only).
- The swap is a local mesh on the same model (like every kit swap): placement, trunk colliders, food hosts and the open share do not change. Burnt dead trees are not food hosts (`food_hosts.py` families canopy / conifer / cycad), so no host check changes; log colliders stay as built.
- Volcano cone landmark: unchanged. Opinion only: its lava glow, vents and red scree are the island's landmark and read fine in every biome (see the trail pictures), keep it.
- No new flag: the code runs only on the playtest island (WorldV3 + ToonWorld + VegetationV2 + BiomeRotation). Default build output unchanged.

## Numbers (tools/placement_map.py --biome all, buildable-land open share)
Before = after, because nothing is hidden, only re-skinned: meadow 54.7 %, jungle 29.0 %, tundra 60.3 %, desert 74.6 %, volcano 76.5 % (`open-share-after.json`; BD-1381 `all-biomes-after.json` is the same). All inside docs/251 s3 (jungle stays at 29 %).
`tools/verify_world_budget.py`: identical to the BD-1381 numbers in every row (worst spot phone parts 4,411, tris 1,484,422, all under caps), as the server places the same pieces. Client note: a re-skinned slot adds one local mesh part next to its transparent original (same as every swapped slot in the other biomes): about +180 scene parts in the meadow (167 trees, 13 logs; offline count, not in the estimate).

## Guard
`tools/verify_vegetation_v2.py`: for every placed slot (with its zone), every biome and four rolls, what the slot SHOWS (kit visual, else its own visual / generated mesh) may not be `tree_burnt`, `rock_lava` or `rock_crystal` outside the volcano, and a `veg2_desert_` / `tundra_` / `volcano_` / `jungle_` piece shows only in its own biome. Negative test: breaking the meadow swap gives 835 failures. Also pins the Arena / BiomeKits wiring.

## Studio (own test place BeDino-zones-test, virtual monitor, closed after; never Place1)
Biomes forced with `BiomeTestOffset = floor(now / 2400) * 2400 + i * 480 + 240 - now` (i = 0 meadow ... 4 volcano). Same camera in all five: 125 studs out from the centre toward the cone, 7 studs over the ground (the 2026-12-04 trail camera was not in a README, this one looks at the same cone along the cone trail).
- `studio-meadow-trail.jpg`: oaks, fruit trees and pines, no charred stump. `studio-jungle-trail.jpg`, `studio-desert-trail.jpg`, `studio-tundra-trail.jpg`, `studio-volcano-trail.jpg`: each its own kit.
- `studio-meadow-log.jpg`: meadow near a former burnt log.
- Client counts (WorldKit models, all 180 burnt trees / logs): volcano: burnt trees shown 0 (167 swapped), logs shown burnt 13; meadow: burnt trees shown 0 (167 swapped), logs shown burnt 0 (13 swapped), lava / crystal boulders shown 0 (13 + 3 swapped).

## NOT verified
Phone; the swap during a real storm (forced offsets only); jungle / desert / tundra client counts (pinned by the offline guard, not counted in Studio); how the fallen-tree log reads at close range (the log picture does not show it clearly); the one frame before the client script re-skins on a joining player (burnt pieces can flash, as every kit swap does); the new view differs from the lead's original trail camera, so the exact stump spot was not re-photographed.
