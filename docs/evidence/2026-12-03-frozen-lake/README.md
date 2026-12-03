# BD-1343 frozen tundra lake (test Studio, playtest profile, 2026-12-03)

Lead's own Studio check (virtual monitor, never Place1), after BD-1359 (real lagoon pond, fixed disc axes) was merged in. Tundra forced with
BiomeTestOffset; the dino walked with Humanoid:MoveTo.

- Lagoon disc (-241.7, -0.6, -121.0), Size (0.3, 96, 72). Ice slab `FrozenLakeFloor`: Size (6, 99, 75) on the same axes (99 along world X),
  top at -0.45 (water surface -0.6): flush, rim buried in the shore, CanCollide true while the lake is ice.
- Dino walked from the east shore to (-232.7, -121.0), near the pond centre: root Y 2.55, Humanoid Running (not Swimming), FloorMaterial Ice.
- `dino-on-the-ice.jpg`: the dino standing on the frozen lagoon beside an arch leg.
NOT verified: the slide feel (low friction) by hand, Calm-motion grip, a swimmer lifted when the ice appears, phone.
