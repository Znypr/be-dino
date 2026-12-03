# BD-1347 biome identity art (Blender, headless, CPU)

Made by `tools/blender_biome_art.py` (`blender -b -P tools/blender_biome_art.py -- --out build/biome-art`), sheet by
`tools/biome_art_contact_sheet.py`. Sheet: `contact-sheet.png` (vent from 3 angles + high view at 100 px, close-up at 400 px,
mirage over sand at 1x, raw alpha on a checker, mirage at 256x64). Final files in `final/`, first draft in `draft1/`.

## Assets
- steam_vent: Model asset 85299916084155 (FBX, 214 tris, about 6.1 x 2.9 x 6.4 studs, embedded palette texture, no vertex colours).
- mirage_shimmer: Decal asset 70385032589225 (PNG 512x128 RGBA, alpha 0..76 of 255). The image id must still be read in Studio
  (`tools/studio/decal_to_image.luau`), like BiomeSkies. The vent Model needs its MeshId/TextureID read once the same way.
- Ids are in `src/shared/BiomeArt.luau` (data only, not wired) and `docs/evidence/roblox-uploads.json`.

## Drafts and self-gate (art director)
- Draft 1: vent read fine but warm pink-brown against the violet-grey volcano ground; mirage peak alpha 0.42 looked like pale dune
  stripes on sand, too strong for a "subtle" haze.
- Draft 2 (final): cooler basalt palette, lighter crater lip; mirage peak alpha 0.30, wider softer band edges, second faint band set.
- Vent at 100 px: reads as a rocky mound with a dark opening in every angle (3 side + top). No plate, ring or disc: the base is
  an irregular flank that meets the ground, lumps sit on one side only. Verdict: pass. Caveat: at 100 px it also reads as a tiny
  volcano; the steam particle (BD-1344) is what makes it a vent.
- Mirage: faint wavy light bands, fully transparent edges, no hard line anywhere. Verdict: pass (subtle), best when emitted at
  low alpha and moving slowly.

## Not verified
- Not opened in Studio (owner rule). Real scale next to a dino, sink depth, lit look, MeshId/TextureID, the mirage image id,
  texture filtering of the 8x64 palette atlas, and the mirage over the real desert terrain are all unchecked.
- `tools/check_model_for_roblox.py` shows 0.06 studs for the FBX with a WARN: the FBX is written with global_scale 0.01 (the route
  of tools/blender_export_roblox.py, measured 2026-10-18), which Blender's importer shows 100x small; same as the Compy V3 FBX.
