# BD-1342 water per biome + BD-1354 HUD (test Studio, playtest profile, main 2026-12-03)

Own Studio captures of the generated playtest place (virtual monitor, never Place1). Biomes forced with the Studio-only BiomeTestOffset.

- `tundra-ice.jpg`: the lagoon turns to Ice (material Ice, colour 196,226,240) and reads as a frozen pond under the bridge. OK.
- `volcano-hot-spring.jpg`: the hot-spring tint reads as a pale blue puddle, not warm. Finding: tint too weak (follow-up, not a blocker).
- `hud-leap-chomp-kit.jpg`: LEAP (grey) and CHOMP (green) now use the kit faces and match the right-side buttons (BD-1354). OK.

Also seen: the lagoon arch keeps its warm orange/green look in every biome (same silhouette, docs/255 proposal 4).
Fix (same day): the visible lagoon surface is terrain water, which covers the disc, so each biome now also sets Terrain.WaterColor /
WaterTransparency (BiomeRules.Water sea / seaClear, gliding in the storm; meadow = IslandTerrain's 64,182,214 / .35). `volcano-hot-spring-after.jpg`:
milky aqua hot spring against the red ground. The sea takes the biome's water colour too.

NOT verified: jungle and desert water, phone, the storm glide.
