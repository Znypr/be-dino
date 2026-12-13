# 270 Mutation variant looks: per-region recolour + 3D FX (pilot on Compy V4)

**OWNER 2026-12-13** (with a short of one buffalo mesh in 8 colour variants, via the lead): "can we do this for mutations?" This page is the pilot answer: what the reference does, our tools, the Compy V4 result, and how to roll it out. The reference frames are third-party and stay local only (`be-dino-reference-shots/instagram-buffalo-variants/`); nothing of theirs is committed or copied, only the technique.

Related: gold bake [BD-1424](kanban/rows/BD-1424.md) (`tools/gold_bake.py`), the live mutation look `src/shared/MutationLook.luau` (BD-155) and runtime texture bake `src/shared/LowPolyTexture.luau` (BD-225/306/518), Compy V4 [docs/77](77-asset-registry.md) `lowpoly_dino_compy_v4`, FX verdicts in [docs/115](115-decisions-log.md) (particle auras "too 2D", plain Neon shells "really poor").

## 1. What the reference does
The same mesh and rig in every variant, and per variant:
1. **A full repaint that keeps the shading**: each part type gets its own colour role (fur, horns, bells), not one tint over everything; some variants use a gradient across the body.
2. **A material feel**: crystalline sparkle (Ice), warm bright metal (Gold).
3. **One small 3D effect**: a halo ring above the head, a light disc on the ground, smoke wisps, glints.

## 2. Our tools (pilot)
| Step | Tool | What it does |
|---|---|---|
| Position maps (once per model) | `tools/blender/compy_variants.py --bake-pos` | bakes every texel's model-space position (0..1) into `build/variant-bake/pos/<part>.npy`, so gradients and sparkle run in 3D across head, body and tail without breaking at UV seams |
| Variant textures | `python tools/variant_bake.py --bake` | sorts each texel into a **region**: `eye` (black eyes + white glints, never touched), `accent` (grey claws; horns/spikes/plates on other species), `belly` (cream), `body` (the rest). Each region gets the variant's colour or gradient from `tools/variant_palettes.json`; the texel keeps its **value** (luma relative to its region's mean), so shading and soft edges survive; optional 3D-hash sparkle specks. `--selftest` checks the rules |
| Lab lineup | `tools/blender/compy_variants.py --render` | one shot per variant at one framing (front three-quarter, low), with that variant's **3D** effect: halo = torus with a two-colour gradient emission + a faint glow shell; ground light = emissive radial-gradient disc + a coloured point light; glints = four-point star meshes turned to the camera; smoke = volumetric wisps (noise density), not flat cards |
| Sheets | `python tools/variant_bake.py --sheet [--ref <local frame>]` | the grid and a phone-size strip; `--ref` pastes the local reference beside it (that file is never committed) |
| Scale | `python tools/variant_bake.py --scale` | upload count for the full rollout |

Palettes (pilot): Base, Gold, the 7 event mutations (Dewdrop, Charged, Frost, Seismic, Ember, Aurora, Blood Moon), plus two **ideas** that are not game mutations today (Shadow, Void). Each has body / belly / accent roles, gradients on Gold, Dewdrop, Charged, Seismic, Ember, Aurora, Blood Moon and Void, sparkle on Gold, Dewdrop, Frost, Ember, Aurora and Void.

## 3. Pilot result (Compy V4)
Evidence: `docs/evidence/2026-12-13-mutation-variants/sheet.png` (11 variants) and `phone.png` (each shot at about phone size).

Own check:
- **Distinct at phone size:** yes, all 11. The closest pair is Gold vs Charged (both yellow); Charged is told apart by its halo and blue claws, and would need a more electric hue (or a different FX) if both ship.
- **Shading survives:** yes. The Compy's textures are flat colour and its facet shading comes from the mesh, so the value-keeping recolour changes nothing there; on a species with painted shading the value rule keeps it (`--selftest` checks it).
- **Weaker than the reference:** the Compy has only body, belly, eyes and claws. The buffalo's richness comes from separate accessory parts (bells, horns) with their own colour role. Species with horns, frills, spikes or plates get more out of the accent role. The Compy could get accessories later (owner call).
- **FX:** 3D in the render. In game they become MeshParts with a rendered gradient texture plus Lights, which is not built yet.

## 4. Scale: per-variant uploads or runtime recolour
- **Offline bake + uploads** (as Gold today): 31 species, 219 part textures; 8 shipping variants (Gold + 7 mutations) = **1,752 images** (2,190 with the two ideas), each through moderation, binding and a slot. Gold alone was 219.
- **Runtime recolour (recommended):** the game **already** does this. `LowPolyTexture` reads each species texture once with `CreateEditableImageAsync`, bakes a gene-coloured copy per dino into an EditableImage, and already bakes the event mutation in (`MutationLook.pull`, a gentle pull capped at 0.35). The budget is measured (BD-306, docs/105 s3): about 0.8 MiB per distinct dino inside an 80 MiB per-client budget, with a cache and a tint fallback. The region palettes of this pilot are the same kind of per-pixel pass (the body weights already exist in `LowPolyRecolor`, and the position map already exists for the 3D patterns), so they can be ported into that pass as a Luau table: **0 uploads**, every species at once, palettes tunable without re-uploading.
- Limits of the runtime route: the read needs the place to have permission on the texture (already true: it runs for gene colours); a full budget falls back to the plain tint (the mutation still shows by its FX); gradients need the position map (already built for patterns). SurfaceAppearance tinting alone cannot do per-region colours, so it is not enough.
- Open product call (owner/lead): today a mutation is a *gentle pull* that keeps the dino's gene colours readable (MaxAmount 0.35, docs/87 "calm"). The reference repaints the whole body. Full repaints would override gene colours while mutated.

## 5. Next steps (not done in the pilot)
1. Studio lab row: the Compy per variant with in-game FX (MeshPart halo with a gradient texture, a ground light as a disc plus a PointLight, sparse glints), using the runtime recolour (no upload needed).
2. Port the region palette pass into `LowPolyRecolor` / `LowPolyTexture` behind a flag, plus a verifier against `tools/variant_bake.py` (same maths).
3. Pick the palettes with the owner (Gold vs Charged, and whether Shadow and Void become mutations).
