# BD-1321 slice 1: cluster placement (2026-12-03)

Offline top-down maps of the playtest island (World V3 + toon + vegetation v2), drawn by `python tools/placement_map.py --runner <luau.exe> --png <out>` from the real `BiomePlacement` (no Studio). Dark circles = tree crowns, light green = shrubs, grey = rocks, yellow = landmarks.

| | before | after |
|---|---|---|
| trees (incl. colossal) | 240 | 225 |
| Clark-Evans R (1 = random scatter) | 0.91 | 0.43 |
| trees in a group (neighbour within 14 studs) | 52 % | 88 % |
| lone trees | 114 | 26 |
| colossal trees | 10 | 12 (cap 10 x playtest density 1.25) |
| open ground share | 81 % | 81 % |

- `before-after.jpg`: side by side; `before.json` / `after.json`: the numbers.
- Rule: `VegetationV2.ClusterRule` -> `BiomePlacement.Cluster` (hero + satellites in odd groups per sub-biome, shrubs at the group edges, 3 tint variants 70/25/5 %).
- NOT verified: Studio pictures from the docs/241 cameras (no Studio connection this session); phone parts.
