# BD-1382 food glow only near, hungry hint (test Studio, playtest profile, 2026-12-04)

Owner: "i dont like the food glowing across the entire map, maybe a hint of close by food only when the player didint eat anything in a bit
like 30 seconds. and slight glow for near by food."

Lead's own Studio check (own test window BeDino-foodglow-test, never Place1). Counted the client's FoodOutlines Highlights and the server
special-food Highlights from the client.

- Fresh spawn: 0 outlines (no food within 28 studs of the clear spawn circle), 0 server glows on.
- After 32 s without eating: exactly 3 outlines (the hungry hint), farthest 36 studs; 0 server glows on anywhere (0 beyond 60 studs).
- Walked to the nearest food and ate it (GrowthScore 0 -> 0.1): the hint ended; 11 faint outlines on the food cluster, farthest 27 studs.
- `hungry-hint-no-far-glow.jpg`: the view during the hint: no outlines across the map.
Guard: `tools/verify_food_glow.py` (CI checks job).
NOT verified: the night look from the owner's picture (storm/night lighting), phone, how strong the faint outline reads on snow.
