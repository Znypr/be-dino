# BD-1321 slice 1: cluster placement (2026-12-03)

Offline top-down maps of the playtest island (World V3 + toon + vegetation v2), drawn by `python tools/placement_map.py --runner <luau.exe> --png <out>` from the real `BiomePlacement` (no Studio). Dark circles = tree crowns, light green = shrubs, grey = rocks, yellow = landmarks.

| | before | after |
|---|---|---|
| trees (incl. colossal) | 240 | 257 |
| Clark-Evans R (1 = random scatter) | 0.91 | 0.56 |
| trees in a group (neighbour within 14 studs) | 52 % | 81 % |
| lone trees | 114 | 49 |
| colossal trees | 10 | 12 (cap 10 x playtest density 1.25) |
| open ground share | 81 % | 80 % |

- `before-after.jpg`: side by side; `before.json` / `after.json`: the numbers.
- Rule: `VegetationV2.ClusterRule` -> `BiomePlacement.Cluster` (hero + satellites in odd groups per sub-biome, shrubs at the group edges, 3 tint variants 70/25/5 %).
- NOT verified: Studio pictures from the docs/241 cameras (no Studio connection this session); phone parts.
- Food (veg2 hosts map): satellites keep crowns just touching so fruit rings stay free; tools/food_hosts.py in --veg2 mode lets fruit walk 45 studs to a grove tree (8 per tree), keeps the 95th-percentile gap under 14 and never leaves a V3 amber without company. Berry 73 %, fruit 70 %; world fill logs and flower patches try a second spot beside a group at hosts.
